import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Réglages de l'appli. Les clés sont stockées chiffrées sur le téléphone,
/// jamais dans le code ni dans le dépôt GitHub.
class Settings extends ChangeNotifier {
  static final Settings instance = Settings._();
  Settings._();

  static const _secure = FlutterSecureStorage();

  String claudeKey = '';
  String agentId = '';
  String sheetUrl = '';
  String prenom = 'Nanon';
  String profil = '';
  String model = 'claude-opus-5-5';

  bool get isReady => claudeKey.isNotEmpty;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    claudeKey = await _secure.read(key: 'claudeKey') ?? '';
    agentId = await _secure.read(key: 'agentId') ?? '';
    sheetUrl = await _secure.read(key: 'sheetUrl') ?? '';
    prenom = p.getString('prenom') ?? 'Nanon';
    profil = p.getString('profil') ?? '';
    model = p.getString('model') ?? 'claude-opus-5-5';
    notifyListeners();
  }

  Future<void> save({
    required String claudeKey,
    required String agentId,
    required String sheetUrl,
    required String prenom,
    required String profil,
    required String model,
  }) async {
    final p = await SharedPreferences.getInstance();
    this.claudeKey = claudeKey.trim();
    this.agentId = agentId.trim();
    this.sheetUrl = sheetUrl.trim();
    this.prenom = prenom.trim().isEmpty ? 'Nanon' : prenom.trim();
    this.profil = profil.trim();
    this.model = model;
    await _secure.write(key: 'claudeKey', value: this.claudeKey);
    await _secure.write(key: 'agentId', value: this.agentId);
    await _secure.write(key: 'sheetUrl', value: this.sheetUrl);
    await p.setString('prenom', this.prenom);
    await p.setString('profil', this.profil);
    await p.setString('model', this.model);
    notifyListeners();
  }

  /// Change seulement le modèle (sélecteur en haut de la discussion).
  Future<void> setModel(String m) async {
    model = m;
    final p = await SharedPreferences.getInstance();
    await p.setString('model', m);
    notifyListeners();
  }

  static const modeles = {
    'claude-opus-5-5': ('Opus 5.5', 'Le plus fort, pour bien comprendre'),
    'claude-sonnet-5-5': ('Sonnet 5.5', 'Rapide et 2× moins cher'),
  };
}
