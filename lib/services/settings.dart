import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Réglages de l'appli. Les clés sont stockées chiffrées sur l'appareil,
/// jamais dans le code ni dans le dépôt GitHub.
/// Valeurs par défaut intégrées à la compilation (fichier config/defaults.json,
/// exclu de Git) : Nanon n'a rien à régler.
const sheetUrlDefaut = String.fromEnvironment('SHEET_URL');
const agentIdDefaut = String.fromEnvironment('AGENT_ID');

/// Adresse du serveur de Nanoune AI (Cloudflare Worker, dossier worker/ du dépôt).
const serveurDefaut = String.fromEnvironment('SERVEUR', defaultValue: 'https://nanoune-ai.sebastien-vaug.workers.dev');

class Settings extends ChangeNotifier {
  static final Settings instance = Settings._();
  Settings._();

  static const _secure = FlutterSecureStorage();

  String claudeKey = '';
  /// Jeton de session (1.10.0) : reçu du serveur quand on se connecte avec son adresse
  /// mail et son mot de passe. Il est gardé chiffré sur l'appareil et accompagne chaque
  /// requête ; le mot de passe, lui, n'est jamais enregistré.
  String jeton = '';
  /// Adresse mail du compte connecté (vide si on utilise encore l'ancien code d'accès).
  String email = '';
  /// Nom du « coffre » sur le serveur (là où sont rangées les conversations). Il sert à
  /// savoir, quand on se connecte, si on retrouve les mêmes données ou celles d'un autre.
  String coffre = '';
  /// Ancien code d'accès : il continue de marcher pendant la transition vers les comptes.
  String code = '';
  String serveur = serveurDefaut;
  String agentId = '';
  String sheetUrl = '';
  String prenom = 'Nanon';
  String profil = '';
  /// Famille (1.11.0), d'après le serveur : 'parent', 'enfant', ou '' avec l'ancien code d'accès.
  String role = '';
  /// Vrai pour le compte qui gère la famille (écran « Famille »).
  bool admin = false;
  /// Classe de la personne (« 5e », « 3e »… ou '' si elle n'est pas précisée).
  String classe = '';
  /// Pour un parent : ses enfants, [{email, prenom, classe}] (menu « Mes enfants »).
  List<Map<String, dynamic>> enfants = [];

  /// Le brevet et le programme de 3e ne concernent que les élèves de 3e. Tant que la
  /// classe n'est pas précisée, on garde l'appli comme avant (elle a été faite pour une 3e).
  bool get enTroisieme => classe.isEmpty || classe == '3e';
  /// Dépense maximale par jour, en dollars (0 = pas de limite). Voir conso.dart.
  double plafondJour = 1.5;
  /// Toujours Claude Opus 5.5 : pas de choix à faire dans l'appli.
  final String model = 'claude-opus-5-5';

  bool get isReady => jeton.isNotEmpty || code.isNotEmpty || claudeKey.isNotEmpty;

  /// Enregistre la session ouverte par le serveur (connexion ou création de compte).
  /// L'ancien code d'accès est retiré de l'appareil : le compte le remplace.
  Future<void> ouvrirSession(String jeton, String email) async {
    this.jeton = jeton;
    this.email = email;
    code = '';
    await _secure.write(key: 'jeton', value: jeton);
    await _secure.write(key: 'email', value: email);
    await _secure.write(key: 'code', value: '');
    notifyListeners();
  }

  /// Oublie la session sur cet appareil (déconnexion, ou session expirée).
  Future<void> fermerSession() async {
    jeton = '';
    await _secure.write(key: 'jeton', value: '');
    // Le rôle, la classe et « À propos de moi » appartiennent au compte : on les oublie avec lui.
    await definirFamille(const {});
    await definirProfil('');
  }

  /// Retient ce que le serveur dit du compte : rôle, classe, enfants (1.11.0).
  Future<void> definirFamille(Map<String, dynamic> c) async {
    role = (c['role'] ?? '').toString();
    admin = c['admin'] == true;
    classe = (c['classe'] ?? '').toString();
    enfants = [for (final e in (c['enfants'] as List? ?? const [])) Map<String, dynamic>.from(e)];
    final p = await SharedPreferences.getInstance();
    await p.setString('role', role);
    await p.setBool('admin', admin);
    await p.setString('classe', classe);
    notifyListeners();
  }

  /// Retient « À propos de moi » (le texte lui-même est gardé par le serveur).
  Future<void> definirProfil(String texte) async {
    if (texte == profil) return;
    profil = texte;
    await (await SharedPreferences.getInstance()).setString('profil', texte);
    notifyListeners();
  }

  /// Retient le coffre annoncé par le serveur.
  Future<void> definirCoffre(String nom) async {
    if (nom == coffre) return;
    coffre = nom;
    await (await SharedPreferences.getInstance()).setString('coffre', nom);
  }

  /// Prénom donné par le serveur d'après le compte : « nanon » → « Nanon », « seb » → « Seb ».
  Future<void> definirPrenomDuCompte(String profil) async {
    if (profil.isEmpty) return;
    final p = profil[0].toUpperCase() + profil.substring(1);
    if (p == prenom) return;
    prenom = p;
    await (await SharedPreferences.getInstance()).setString('prenom', prenom);
    notifyListeners();
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    claudeKey = await _secure.read(key: 'claudeKey') ?? '';
    code = await _secure.read(key: 'code') ?? '';
    jeton = await _secure.read(key: 'jeton') ?? '';
    email = await _secure.read(key: 'email') ?? '';
    coffre = p.getString('coffre') ?? '';
    agentId = await _secure.read(key: 'agentId') ?? '';
    if (agentId.isEmpty) agentId = agentIdDefaut;
    sheetUrl = await _secure.read(key: 'sheetUrl') ?? '';
    if (sheetUrl.isEmpty) sheetUrl = sheetUrlDefaut;
    prenom = p.getString('prenom') ?? 'Nanon';
    profil = p.getString('profil') ?? '';
    role = p.getString('role') ?? '';
    admin = p.getBool('admin') ?? false;
    classe = p.getString('classe') ?? '';
    plafondJour = p.getDouble('plafondJour') ?? 1.5;
    notifyListeners();
  }

  Future<void> save({
    required String claudeKey,
    String? code,
    required String agentId,
    required String sheetUrl,
    required String prenom,
    required String profil,
    double? plafondJour,
  }) async {
    final p = await SharedPreferences.getInstance();
    this.claudeKey = claudeKey.trim();
    this.agentId = agentId.trim();
    this.sheetUrl = sheetUrl.trim();
    this.prenom = prenom.trim().isEmpty ? 'Nanon' : prenom.trim();
    this.profil = profil.trim();
    await _secure.write(key: 'claudeKey', value: this.claudeKey);
    if (code != null) {
      this.code = code.trim();
      await _secure.write(key: 'code', value: this.code);
    }
    await _secure.write(key: 'agentId', value: this.agentId);
    await _secure.write(key: 'sheetUrl', value: this.sheetUrl);
    await p.setString('prenom', this.prenom);
    await p.setString('profil', this.profil);
    if (plafondJour != null && plafondJour >= 0) {
      this.plafondJour = plafondJour;
      await p.setDouble('plafondJour', plafondJour);
    }
    notifyListeners();
  }
}
