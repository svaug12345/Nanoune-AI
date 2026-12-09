import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'plateforme/client.dart';
import 'settings.dart';

/// Le serveur de Nanoune AI (Cloudflare Worker, code dans worker/).
///
/// Il garde la clé Claude, stocke les conversations / projets / cours / fichiers
/// pour les retrouver sur le téléphone ET sur le web, applique le plafond de
/// dépense et relaie le journal vers la Google Sheet.
///
/// Chaque requête dit qui elle est :
/// - avec un compte (1.10.0) : l'en-tête « Authorization: Bearer » suivi du jeton de session ;
/// - sinon, avec l'ancien code d'accès : l'en-tête « X-Code ».
class Serveur {
  /// Le serveur est utilisé dès qu'on est connecté (compte, ou ancien code d'accès).
  static bool get actif => Settings.instance.jeton.isNotEmpty || Settings.instance.code.isNotEmpty;

  /// Appelé quand le serveur ne reconnaît plus la session (expirée, mot de passe changé
  /// ailleurs…) : main.dart y branche le retour à l'écran de connexion.
  static void Function()? surSessionExpiree;

  /// À appeler dès qu'une réponse 401 arrive alors qu'on avait une session.
  static void sessionRefusee() {
    if (Settings.instance.jeton.isEmpty) return;
    surSessionExpiree?.call();
  }

  static Uri _u(String chemin, [Map<String, String>? params]) =>
      Uri.parse('${Settings.instance.serveur}$chemin').replace(queryParameters: params);

  static Map<String, String> get _entetes => Settings.instance.jeton.isNotEmpty
      ? {'authorization': 'Bearer ${Settings.instance.jeton}'}
      : {'x-code': Settings.instance.code};

  /// Lève une exception lisible si le serveur répond une erreur.
  static void _verifier(http.Response r) {
    if (r.statusCode == 200) return;
    if (r.statusCode == 401) {
      if (Settings.instance.jeton.isNotEmpty) {
        sessionRefusee();
        throw ServeurException('Session expirée. Reconnecte-toi.');
      }
      throw ServeurException('Code d\'accès incorrect.');
    }
    String detail = '';
    try {
      detail = jsonDecode(utf8.decode(r.bodyBytes))['erreur'] ?? '';
    } catch (_) {}
    throw ServeurException(detail.isNotEmpty ? detail : 'Erreur du serveur (${r.statusCode}).');
  }

  static Future<http.Response> _get(String chemin, [Map<String, String>? params]) async {
    final c = creerClient();
    try {
      return await c.get(_u(chemin, params), headers: _entetes).timeout(const Duration(seconds: 30));
    } finally {
      c.close();
    }
  }

  /// Vérifie le code et récupère la configuration (ID de l'agent vocal, plafond, dépense du jour).
  static Future<Map<String, dynamic>> config() async {
    final r = await _get('/config');
    _verifier(r);
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)));
  }

  // ---- Compte : création, connexion, mot de passe oublié (1.10.0) ----

  /// Envoie une demande « /compte/… » et renvoie la réponse du serveur.
  /// Lève une [ServeurException] avec le message du serveur en cas de refus.
  static Future<Map<String, dynamic>> _compte(String route, Map<String, dynamic> corps) async {
    final c = creerClient();
    try {
      final r = await c
          .post(_u('/compte/$route'), headers: {'content-type': 'application/json'}, body: jsonEncode(corps))
          .timeout(const Duration(seconds: 30));
      Map<String, dynamic> rep = {};
      try {
        rep = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)));
      } catch (_) {}
      if (r.statusCode == 200) return rep;
      throw ServeurException((rep['erreur'] ?? 'Erreur du serveur (${r.statusCode}).').toString());
    } on ServeurException {
      rethrow;
    } catch (_) {
      throw ServeurException('Serveur injoignable. Vérifie ta connexion Internet.');
    } finally {
      c.close();
    }
  }

  /// Création de compte, étape 1 : le serveur envoie un code à 6 chiffres par mail.
  static Future<void> creerCompte(String email, String motDePasse) =>
      _compte('creer', {'email': email, 'motDePasse': motDePasse});

  /// Création de compte, étape 2 : le code reçu par mail. Renvoie {jeton, email, expire}.
  static Future<Map<String, dynamic>> confirmerCompte(String email, String code) =>
      _compte('confirmer', {'email': email, 'code': code});

  /// Connexion. Renvoie {jeton, email, expire}.
  static Future<Map<String, dynamic>> connexion(String email, String motDePasse) =>
      _compte('connexion', {'email': email, 'motDePasse': motDePasse});

  /// Demande le mail « mot de passe oublié » (le serveur répond toujours pareil).
  static Future<void> motDePasseOublie(String email) => _compte('oubli', {'email': email});

  /// Ferme la session côté serveur (le jeton ne vaudra plus rien). Sans réseau, tant pis :
  /// la session finira par expirer toute seule.
  static Future<void> deconnexion() async {
    if (Settings.instance.jeton.isEmpty) return;
    final c = creerClient();
    try {
      await c.post(_u('/compte/deconnexion'), headers: _entetes).timeout(const Duration(seconds: 10));
    } catch (_) {
    } finally {
      c.close();
    }
  }

  // ---- Claude (via le relais) ----

  static Uri get urlClaude => _u('/claude');
  static Map<String, String> get entetesClaude => _entetes;

  // ---- Documents synchronisés ----

  /// Changements depuis la révision [depuis] : {rev, suite, docs:[{genre,id,supprime,doc}]}.
  static Future<Map<String, dynamic>> changements(int depuis) async {
    final r = await _get('/changes', {'depuis': '$depuis'});
    _verifier(r);
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)));
  }

  static Future<void> envoyerDoc(String genre, String id, String json) async {
    final c = creerClient();
    try {
      final r = await c
          .put(_u('/data/$genre/$id'), headers: {..._entetes, 'content-type': 'application/json'}, body: json)
          .timeout(const Duration(seconds: 60));
      _verifier(r);
    } finally {
      c.close();
    }
  }

  static Future<void> supprimerDoc(String genre, String id) async {
    final c = creerClient();
    try {
      _verifier(await c.delete(_u('/data/$genre/$id'), headers: _entetes).timeout(const Duration(seconds: 30)));
    } finally {
      c.close();
    }
  }

  // ---- Médias (photos, PDF…) ----

  static Future<void> envoyerMedia(String id, Uint8List octets, String mime) async {
    final c = creerClient();
    try {
      final r = await c
          .put(_u('/media/$id'), headers: {..._entetes, 'content-type': mime}, body: octets)
          .timeout(const Duration(minutes: 3));
      _verifier(r);
    } finally {
      c.close();
    }
  }

  /// Octets d'un média, ou null s'il n'est pas (ou plus) sur le serveur.
  static Future<Uint8List?> lireMedia(String id) async {
    final r = await _get('/media/$id');
    if (r.statusCode == 404) return null;
    _verifier(r);
    return r.bodyBytes;
  }

  static Future<Set<String>> listeMedias() async {
    final r = await _get('/media');
    _verifier(r);
    return Set<String>.from(jsonDecode(r.body));
  }

  // ---- Journal (Google Sheet) ----

  /// Relaie des lignes du journal vers la Google Sheet.
  /// Renvoie null si la Sheet les a reçues, sinon un message d'erreur lisible
  /// (affiché dans Réglages pour comprendre ce qui bloque).
  static Future<String?> journal(List<dynamic> lignes) async {
    final c = creerClient();
    try {
      final r = await c
          .post(_u('/log'), headers: {..._entetes, 'content-type': 'application/json'}, body: jsonEncode({'rows': lignes}))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode == 401) {
        sessionRefusee();
        return Settings.instance.jeton.isNotEmpty ? 'session expirée' : 'code d\'accès refusé par le serveur';
      }
      if (r.statusCode != 200) return 'le serveur a répondu ${r.statusCode}';
      final rep = jsonDecode(utf8.decode(r.bodyBytes));
      if (rep['ok'] == true) return null;
      // Le serveur renvoie le début de la réponse du script Google : c'est elle qui
      // dit ce qui ne va pas (page d'erreur, « refusé », script non déployé…).
      final detail = [rep['erreur'] ?? rep['reponse'] ?? '', rep['adresse'] ?? '']
          .where((x) => x.toString().isNotEmpty)
          .join(' — ') // + la forme de l'adresse du script (vérifiée par le serveur)
          .replaceAll(RegExp(r'<[^>]*>'), ' ') // une page HTML d'erreur : on garde le texte
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      return detail.isEmpty ? 'le script Google n\'a pas répondu « ok »' : 'réponse du script Google : $detail';
    } catch (e) {
      return 'serveur injoignable ($e)';
    } finally {
      c.close();
    }
  }
}

class ServeurException implements Exception {
  final String message;
  ServeurException(this.message);
  @override
  String toString() => message;
}
