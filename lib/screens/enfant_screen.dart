import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/serveur.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';
import '../widgets/avec_menu.dart';
import '../widgets/colonne.dart';
import '../widgets/messages.dart';
import 'cours_screen.dart' show dateFr;

/// 1.11.0 — L'espace d'un enfant, vu par son parent, EN LECTURE SEULE.
///
/// Le parent retrouve tout ce que son enfant a dans l'appli (discussions, cours,
/// projets), sans pouvoir écrire ni lancer de conversation à sa place : il n'y a
/// aucun champ de saisie ici, et de toute façon le serveur refuse toute écriture
/// faite « au nom de l'enfant » (voir worker/src/index.js, en-tête X-Enfant).
///
/// Rien n'est copié sur l'appareil du parent : les données sont lues sur le
/// serveur à l'ouverture de l'écran, puis oubliées quand on le quitte. Et rien,
/// dans l'appli de l'enfant, ne signale ces visites.
///
/// L'onglet « Contexte » est le seul endroit où le parent écrit : la classe de
/// l'enfant et des indications pour le prof, que l'enfant ne voit jamais.
class EnfantScreen extends StatefulWidget {
  final String email;
  final String prenom;
  const EnfantScreen({super.key, required this.email, required this.prenom});

  @override
  State<EnfantScreen> createState() => _EnfantScreenState();
}

class _EnfantScreenState extends State<EnfantScreen> {
  bool _charge = true;
  String? _erreur;
  List<Conversation> _convs = [];
  List<Cours> _cours = [];
  List<Projet> _projets = [];

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _charge = true;
      _erreur = null;
    });
    try {
      final docs = await Serveur.documentsEnfant(widget.email);
      final convs = <Conversation>[];
      final cours = <Cours>[];
      final projets = <Projet>[];
      for (final d in docs) {
        // Un document abîmé ne doit pas empêcher de voir les autres.
        try {
          final j = Map<String, dynamic>.from(d['doc']);
          switch (d['genre']) {
            case 'conversations':
              convs.add(Conversation.fromJson(j));
            case 'cours':
              cours.add(Cours.fromJson(j));
            case 'projets':
              projets.add(Projet.fromJson(j));
          }
        } catch (_) {}
      }
      convs.sort((a, b) => b.maj.compareTo(a.maj));
      cours.sort((a, b) => b.date.compareTo(a.date));
      projets.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _convs = convs;
        _cours = cours;
        _projets = projets;
        _charge = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = e.toString();
          _charge = false;
        });
      }
    }
  }

  void _ouvrirConv(Conversation c) => pousser(context, _LectureConversation(conv: c, enfant: widget.email, prenom: widget.prenom));

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Espace de ${widget.prenom}', style: const TextStyle(fontWeight: FontWeight.w700)),
          actions: [IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: _charge ? null : _charger)],
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: 'Discussions${_charge ? '' : ' (${_convs.length})'}'),
            Tab(text: 'Cours${_charge ? '' : ' (${_cours.length})'}'),
            Tab(text: 'Projets${_charge ? '' : ' (${_projets.length})'}'),
            const Tab(text: 'Contexte'),
          ]),
        ),
        body: Column(children: [
          const _BandeauLectureSeule(),
          Expanded(
            child: TabBarView(children: [
              _onglet(_convs.isEmpty, 'Pas encore de discussion.', () => [
                    for (final c in _convs) _ligneConv(c),
                  ]),
              _onglet(_cours.isEmpty, 'Pas encore de cours.', () => [
                    for (final c in _cours)
                      Card(
                        color: sv.surfaceRaised,
                        child: ListTile(
                          leading: const Text('📘', style: TextStyle(fontSize: 22)),
                          title: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${c.matiere} · ${dateFr(c.date)} — ${c.resume}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          onTap: () => pousser(context, _LectureCours(cours: c, enfant: widget.email)),
                        ),
                      ),
                  ]),
              _onglet(_projets.isEmpty, 'Pas encore de projet.', () => [
                    for (final p in _projets)
                      Card(
                        color: sv.surfaceRaised,
                        child: ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(p.nom, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${_convs.where((c) => c.projetId == p.id).length} discussion(s)'
                              '${p.fichiers.isEmpty ? '' : ' · ${p.fichiers.length} fichier(s)'}'),
                          onTap: () => pousser(
                              context,
                              _LectureProjet(
                                projet: p,
                                convs: _convs.where((c) => c.projetId == p.id).toList(),
                                enfant: widget.email,
                                prenom: widget.prenom,
                              )),
                        ),
                      ),
                  ]),
              _OngletContexte(email: widget.email, prenom: widget.prenom),
            ]),
          ),
        ]),
      ),
    );
  }

  /// Un onglet : roue d'attente, message d'erreur, « rien encore », ou la liste.
  Widget _onglet(bool vide, String siVide, List<Widget> Function() lignes) {
    final sv = context.sv;
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_erreur != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('⚠️ $_erreur', textAlign: TextAlign.center, style: TextStyle(color: sv.inkMuted)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _charger, child: const Text('Réessayer')),
          ]),
        ),
      );
    }
    if (vide) return Center(child: Text(siVide, style: TextStyle(color: sv.inkMuted)));
    return Colonne(
      child: ListView(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + MediaQuery.of(context).viewPadding.bottom),
        children: lignes(),
      ),
    );
  }

  Widget _ligneConv(Conversation c) => _LigneConversation(conv: c, onTap: () => _ouvrirConv(c));
}

/// Rappel permanent : on regarde, on ne peut rien déclencher.
class _BandeauLectureSeule extends StatelessWidget {
  const _BandeauLectureSeule();

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Container(
      width: double.infinity,
      color: sv.tealSoft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Icon(Icons.visibility_outlined, size: 18, color: sv.ink),
        const SizedBox(width: 8),
        Expanded(child: Text('Lecture seule : tu regardes, sans pouvoir écrire à sa place.', style: TextStyle(color: sv.ink, fontSize: 13))),
      ]),
    );
  }
}

String _heure(DateTime d) => '${dateFr(d)} ${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';

class _LigneConversation extends StatelessWidget {
  final Conversation conv;
  final VoidCallback onTap;
  const _LigneConversation({required this.conv, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = conv;
    return Card(
      color: context.sv.surfaceRaised,
      child: ListTile(
        leading: Text(c.vocal ? '🎙️' : '💬', style: const TextStyle(fontSize: 22)),
        title: Text(c.titre.isEmpty ? 'Sans titre' : c.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${_heure(c.maj)} · ${c.messages.where((m) => m.role == 'user').length} message(s)'
            '${c.archive ? ' · archivée' : ''}'),
        onTap: onTap,
      ),
    );
  }
}

/// Une discussion de l'enfant, telle qu'il la voit, mais sans zone de saisie.
class _LectureConversation extends StatelessWidget {
  final Conversation conv;
  final String enfant;
  final String prenom;
  const _LectureConversation({required this.conv, required this.enfant, required this.prenom});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    // Les consignes ajoutées en cours de route (rôle « system ») ne sont pas des messages.
    final msgs = conv.messages.where((m) => m.role == 'user' || m.role == 'assistant').toList();
    return Scaffold(
      appBar: AppBar(title: Text(conv.titre.isEmpty ? 'Discussion de $prenom' : conv.titre)),
      body: Column(children: [
        const _BandeauLectureSeule(),
        Expanded(
          child: Colonne(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                for (final m in msgs)
                  if (m.role == 'user') ...[
                    if (m.displayText.isNotEmpty) MessageUser(text: m.displayText),
                    if (m.images.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final ref in m.images) _PhotoEnfant(enfant: enfant, reference: ref),
                        ]),
                      ),
                    for (final f in m.fichiers)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('📎 ${f.nom}', style: TextStyle(color: sv.inkMuted, fontSize: 13)),
                        ),
                      ),
                  ] else
                    MessageIA(text: m.displayText, reflexion: m.reflexion, secondes: m.secondes),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// Un cours de l'enfant : ses photos et le texte que l'IA en a tiré.
class _LectureCours extends StatelessWidget {
  final Cours cours;
  final String enfant;
  const _LectureCours({required this.cours, required this.enfant});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Scaffold(
      appBar: AppBar(title: Text(cours.titre)),
      body: Column(children: [
        const _BandeauLectureSeule(),
        Expanded(
          child: Colonne(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                Text('${cours.matiere} · ${dateFr(cours.date)}', style: TextStyle(color: sv.inkMuted)),
                if (cours.resume.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(cours.resume, style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
                if (cours.photos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final ref in cours.photos) _PhotoEnfant(enfant: enfant, reference: ref),
                  ]),
                ],
                const SizedBox(height: 12),
                SelectableText(cours.transcription, style: const TextStyle(height: 1.45)),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// Un projet de l'enfant : ses instructions, ses fichiers et ses discussions.
class _LectureProjet extends StatelessWidget {
  final Projet projet;
  final List<Conversation> convs;
  final String enfant;
  final String prenom;
  const _LectureProjet({required this.projet, required this.convs, required this.enfant, required this.prenom});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final p = projet;
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 15);
    return Scaffold(
      appBar: AppBar(title: Text(p.nom)),
      body: Column(children: [
        const _BandeauLectureSeule(),
        Expanded(
          child: Colonne(
            child: ListView(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 16 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                if (p.description.trim().isNotEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text(p.description.trim())),
                if (p.instructions.trim().isNotEmpty) ...[
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('Instructions données à l\'IA', style: titre)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: SelectableText(p.instructions.trim(), style: TextStyle(color: sv.inkMuted, height: 1.4)),
                  ),
                ],
                if (p.fichiers.isNotEmpty) ...[
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('Fichiers', style: titre)),
                  for (final f in p.fichiers)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text('📎 ${f.nom}', style: TextStyle(color: sv.inkMuted)),
                    ),
                  const SizedBox(height: 12),
                ],
                const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('Discussions', style: titre)),
                if (convs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text('Aucune discussion dans ce projet.', style: TextStyle(color: sv.inkMuted)),
                  ),
                for (final c in convs)
                  _LigneConversation(
                    conv: c,
                    onTap: () => pousser(context, _LectureConversation(conv: c, enfant: enfant, prenom: prenom)),
                  ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

/// Une photo de l'enfant, lue sur le serveur (elle n'est pas gardée sur l'appareil
/// du parent). Un appui l'affiche en grand.
class _PhotoEnfant extends StatefulWidget {
  final String enfant;
  final String reference; // « m:<id> »
  const _PhotoEnfant({required this.enfant, required this.reference});

  @override
  State<_PhotoEnfant> createState() => _PhotoEnfantState();
}

class _PhotoEnfantState extends State<_PhotoEnfant> {
  late final Future<Uint8List?> _octets = _lire();

  Future<Uint8List?> _lire() async {
    final ref = widget.reference;
    // Les très anciennes photos (chemin sur le téléphone de l'enfant) ne sont pas sur le serveur.
    if (!ref.startsWith('m:')) return null;
    try {
      return await Serveur.lireMediaEnfant(widget.enfant, ref.substring(2));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _octets,
        builder: (context, snap) {
          final o = snap.data;
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: o != null
                ? GestureDetector(
                    onTap: () => showDialog(
                      context: context,
                      builder: (c) => Dialog(
                        child: InteractiveViewer(child: Image.memory(o, fit: BoxFit.contain)),
                      ),
                    ),
                    child: Image.memory(o, width: 140, height: 140, fit: BoxFit.cover, gaplessPlayback: true),
                  )
                : Container(
                    width: 140,
                    height: 140,
                    color: Colors.white10,
                    alignment: Alignment.center,
                    child: snap.connectionState == ConnectionState.done
                        ? const Icon(Icons.broken_image_outlined, color: Colors.white38)
                        : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
          );
        },
      );
}

/// Onglet « Contexte » : ce que le prof sait de l'enfant.
/// - la classe (réglée par le parent) ;
/// - les indications du parent : l'enfant ne les voit jamais, et l'IA a pour consigne
///   de s'en servir sans les citer ;
/// - ce que l'enfant a écrit sur lui-même (le parent le lit, sans le modifier).
class _OngletContexte extends StatefulWidget {
  final String email;
  final String prenom;
  const _OngletContexte({required this.email, required this.prenom});

  @override
  State<_OngletContexte> createState() => _OngletContexteState();
}

class _OngletContexteState extends State<_OngletContexte> with AutomaticKeepAliveClientMixin {
  final _texte = TextEditingController();
  String _classe = '';
  String _deLEnfant = '';
  bool _charge = true;
  bool _envoi = false;
  String? _erreur;

  @override
  bool get wantKeepAlive => true; // on ne perd pas ce qu'on tape en changeant d'onglet

  @override
  void initState() {
    super.initState();
    _lire();
  }

  @override
  void dispose() {
    _texte.dispose();
    super.dispose();
  }

  Future<void> _lire() async {
    try {
      final c = await Serveur.contexte(enfant: widget.email);
      if (!mounted) return;
      setState(() {
        _texte.text = (c['parent'] ?? '').toString();
        _classe = (c['classe'] ?? '').toString();
        _deLEnfant = (c['enfant'] ?? '').toString();
        _charge = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = e.toString();
          _charge = false;
        });
      }
    }
  }

  Future<void> _enregistrer() async {
    setState(() => _envoi = true);
    try {
      await Serveur.ecrireContexte(_texte.text.trim(), enfant: widget.email, classe: _classe);
      // La classe apparaît aussi dans le menu « Mes enfants » : on la met à jour.
      for (final e in Settings.instance.enfants) {
        if (e['email'] == widget.email) e['classe'] = _classe;
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Enregistré.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ $e')));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final sv = context.sv;
    if (_charge) return const Center(child: CircularProgressIndicator());
    if (_erreur != null) return Center(child: Text('⚠️ $_erreur', style: TextStyle(color: sv.inkMuted)));
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Colonne(
      largeur: 640,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          const Text('Sa classe', style: titre),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: classesConnues.contains(_classe) ? _classe : '',
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [for (final c in classesConnues) DropdownMenuItem(value: c, child: Text(c.isEmpty ? 'Non précisée' : c))],
            onChanged: (v) => setState(() => _classe = v ?? ''),
          ),
          const SizedBox(height: 6),
          Text('Le prof s\'adapte à la classe. Le brevet et le programme de 3e ne sont proposés qu\'aux élèves de 3e.',
              style: TextStyle(color: sv.inkMuted, fontSize: 13)),
          const SizedBox(height: 20),
          const Text('Tes indications pour le prof', style: titre),
          const SizedBox(height: 4),
          Text('${widget.prenom} ne voit pas ce texte. Le prof en tient compte sans le citer.',
              style: TextStyle(color: sv.inkMuted, fontSize: 13)),
          const SizedBox(height: 8),
          TextField(
            controller: _texte,
            minLines: 4,
            maxLines: 12,
            maxLength: 4000,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'ex. se décourage vite en maths : avancer par petites étapes et valoriser chaque progrès',
            ),
          ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: _envoi ? null : _enregistrer,
            style: FilledButton.styleFrom(backgroundColor: sv.teal, padding: const EdgeInsets.all(14)),
            child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer'),
          ),
          const SizedBox(height: 24),
          Text('« À propos de moi », écrit par ${widget.prenom}', style: titre),
          const SizedBox(height: 8),
          Text(
            _deLEnfant.isEmpty ? 'Rien pour l\'instant.' : _deLEnfant,
            style: TextStyle(color: _deLEnfant.isEmpty ? sv.inkMuted : sv.ink, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Les classes proposées (les mêmes que côté serveur, worker/src/comptes.js).
const classesConnues = ['', 'CP', 'CE1', 'CE2', 'CM1', 'CM2', '6e', '5e', '4e', '3e', '2de', '1re', 'Terminale', 'Adulte'];
