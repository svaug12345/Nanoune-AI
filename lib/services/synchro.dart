import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'medias.dart';
import 'plateforme/stockage.dart';
import 'serveur.dart';

/// Synchronisation entre cet appareil et le serveur.
///
/// Principe (simple et robuste) :
/// - chaque document modifié ici est noté « à envoyer » (genre/id) puis envoyé ;
///   s'il n'y a pas de réseau, il reste dans la liste et repart à la synchro suivante ;
/// - le serveur numérote chaque modification (« rev ») : on lui demande ce qui a
///   changé depuis la dernière rev connue, et on l'écrit ici ;
/// - en cas de modification des deux côtés, la dernière envoyée gagne.
///
/// L'état est gardé dans « sync/etat.json ».
class Synchro extends ChangeNotifier {
  static final Synchro instance = Synchro._();
  Synchro._();

  static const genres = ['conversations', 'projets', 'cours'];
  static const _fichierEtat = 'sync/etat.json';

  int _rev = 0; // dernière révision du serveur déjà reçue
  final _aEnvoyer = <String>{}; // « genre/id » modifiés ici
  final _aSupprimer = <String>{}; // « genre/id » supprimés ici
  final _medias = <String, String>{}; // id → type, médias pas encore envoyés
  bool _initialise = false; // tout l'existant a-t-il été proposé au serveur ?
  bool _charge = false;

  /// Dernière erreur de synchro (affichée dans les réglages), null si tout va bien.
  String? erreur;
  DateTime? derniere;
  Future<void>? _enCours;
  Timer? _minuteur;

  Future<void> _chargerEtat() async {
    if (_charge) return;
    _charge = true;
    try {
      final t = await stockage.lireTexte(_fichierEtat);
      if (t == null) return;
      final j = jsonDecode(t);
      _rev = j['rev'] ?? 0;
      _aEnvoyer.addAll(List<String>.from(j['aEnvoyer'] ?? []));
      _aSupprimer.addAll(List<String>.from(j['aSupprimer'] ?? []));
      _medias.addAll(Map<String, String>.from(j['medias'] ?? {}));
      _initialise = j['initialise'] ?? false;
    } catch (_) {}
  }

  Future<void> _sauverEtat() => stockage.ecrireTexte(
    _fichierEtat,
    jsonEncode({
      'rev': _rev,
      'aEnvoyer': _aEnvoyer.toList(),
      'aSupprimer': _aSupprimer.toList(),
      'medias': _medias,
      'initialise': _initialise,
    }),
  );

  /// Lance une synchro au démarrage puis toutes les 2 minutes.
  Future<void> demarrer() async {
    await _chargerEtat();
    _minuteur?.cancel();
    _minuteur = Timer.periodic(const Duration(minutes: 2), (_) => synchroniser());
    await synchroniser();
  }

  /// Un document vient d'être enregistré ici.
  Future<void> modifie(String genre, String id) async {
    await _chargerEtat();
    _aEnvoyer.add('$genre/$id');
    _aSupprimer.remove('$genre/$id');
    await _sauverEtat();
    _envoyerBientot();
  }

  /// Un document vient d'être supprimé ici.
  Future<void> supprime(String genre, String id) async {
    await _chargerEtat();
    _aEnvoyer.remove('$genre/$id');
    _aSupprimer.add('$genre/$id');
    await _sauverEtat();
    _envoyerBientot();
  }

  /// Un média vient d'être ajouté ici.
  Future<void> mediaAEnvoyer(String id, String mime) async {
    await _chargerEtat(); // ne pas écraser l'état enregistré avant de l'avoir lu
    _medias[id] = mime;
    await _sauverEtat();
    _envoyerBientot();
  }

  Timer? _delai;
  // Regroupe les envois : plusieurs enregistrements rapprochés partent en une fois.
  void _envoyerBientot() {
    _delai?.cancel();
    _delai = Timer(const Duration(seconds: 2), () => synchroniser());
  }

  /// Changement de code d'accès (donc de personne) : on retire de CET appareil les
  /// conversations, projets, cours et médias de l'ancien compte (ils restent sur le
  /// serveur), puis on repart de zéro pour télécharger ceux du nouveau compte.
  Future<void> changerDeCompte() async {
    await _enCours; // laisse finir une synchro en cours
    _delai?.cancel();
    for (final dossier in [...genres, 'medias']) {
      for (final nom in await stockage.lister(dossier)) {
        await stockage.supprimer('$dossier/$nom');
      }
    }
    Medias.viderCache();
    _rev = 0;
    _aEnvoyer.clear();
    _aSupprimer.clear();
    _medias.clear();
    _initialise = true; // rien à proposer au serveur : l'appareil est vide
    _charge = true;
    erreur = null;
    derniere = null;
    await _sauverEtat();
    notifyListeners();
  }

  /// Envoie ce qui a changé ici, puis récupère ce qui a changé ailleurs.
  /// Une seule synchro à la fois : un deuxième appel attend la première.
  Future<void> synchroniser() {
    if (!Serveur.actif) return Future.value();
    return _enCours ??= _faire().whenComplete(() => _enCours = null);
  }

  Future<void> _faire() async {
    await _chargerEtat();
    var change = false;
    try {
      // 1. Première synchro de cet appareil : on propose tout l'existant au serveur
      //    (après avoir converti les anciens chemins de photos en références).
      if (!_initialise) {
        await _migrer();
        for (final g in genres) {
          for (final nom in await stockage.lister(g)) {
            if (nom.endsWith('.json')) _aEnvoyer.add('$g/${nom.substring(0, nom.length - 5)}');
          }
        }
        _initialise = true;
        await _sauverEtat();
      }

      // 2. Médias en attente (avant les documents qui les citent).
      for (final e in Map.of(_medias).entries) {
        final o = await Medias.octetsLocaux(e.key);
        if (o != null) await Serveur.envoyerMedia(e.key, o, e.value);
        _medias.remove(e.key);
        await _sauverEtat();
      }

      // 3. Documents modifiés ou supprimés ici.
      for (final cle in List.of(_aEnvoyer)) {
        final texte = await stockage.lireTexte('$cle.json');
        final i = cle.indexOf('/');
        if (texte != null) await Serveur.envoyerDoc(cle.substring(0, i), cle.substring(i + 1), texte);
        _aEnvoyer.remove(cle);
        await _sauverEtat();
      }
      for (final cle in List.of(_aSupprimer)) {
        final i = cle.indexOf('/');
        await Serveur.supprimerDoc(cle.substring(0, i), cle.substring(i + 1));
        _aSupprimer.remove(cle);
        await _sauverEtat();
      }

      // 4. Ce qui a changé ailleurs (par paquets de 500).
      for (;;) {
        final r = await Serveur.changements(_rev);
        for (final d in (r['docs'] as List)) {
          final cle = '${d['genre']}/${d['id']}';
          if (_aEnvoyer.contains(cle)) continue; // modifié ici entre-temps : notre version partira
          if (d['supprime'] == true) {
            await stockage.supprimer('$cle.json');
          } else {
            await stockage.ecrireTexte('$cle.json', jsonEncode(d['doc']));
          }
          change = true;
        }
        _rev = r['rev'] ?? _rev;
        await _sauverEtat();
        if (r['suite'] != true) break;
      }
      erreur = null;
      derniere = DateTime.now();
    } catch (e) {
      erreur = e.toString(); // pas de réseau, code faux… on réessaiera plus tard
    }
    if (change) notifyListeners(); // les écrans rechargent leurs listes
  }

  /// Avant la 1.7.0, photos et fichiers étaient désignés par leur chemin sur le
  /// téléphone : on les copie en médias pour qu'ils existent aussi sur le serveur.
  Future<void> _migrer() async {
    for (final g in genres) {
      for (final nom in await stockage.lister(g)) {
        if (!nom.endsWith('.json')) continue;
        final texte = await stockage.lireTexte('$g/$nom');
        if (texte == null || !texte.contains('"/')) continue; // aucun chemin à convertir
        try {
          final j = jsonDecode(texte) as Map<String, dynamic>;
          if (await _convertirChemins(j)) await stockage.ecrireTexte('$g/$nom', jsonEncode(j));
        } catch (_) {}
      }
    }
  }

  /// Remplace les chemins de photos/fichiers d'un document par des références « m: ».
  Future<bool> _convertirChemins(Map<String, dynamic> j) async {
    var modifie = false;
    Future<List<String>> photos(List l) async {
      final res = <String>[];
      for (final p in l.cast<String>()) {
        final r = await Medias.convertir(p);
        if (r != null) res.add(r);
        if (r != p) modifie = true;
      }
      return res;
    }

    Future<List> fichiers(List l) async {
      final res = [];
      for (final f in l) {
        final m = Map<String, dynamic>.from(f);
        final r = await Medias.convertir(m['path'] ?? '', mime: m['mime'] ?? 'application/octet-stream');
        if (r == null) {
          modifie = true;
          continue;
        }
        if (r != m['path']) modifie = true;
        res.add({...m, 'path': r});
      }
      return res;
    }

    if (j['photos'] is List) j['photos'] = await photos(j['photos']); // cours
    if (j['fichiers'] is List) j['fichiers'] = await fichiers(j['fichiers']); // projets
    if (j['messages'] is List) {
      for (final m in (j['messages'] as List).cast<Map<String, dynamic>>()) {
        if (m['images'] is List) m['images'] = await photos(m['images']);
        if (m['fichiers'] is List) m['fichiers'] = await fichiers(m['fichiers']);
      }
    }
    return modifie;
  }
}
