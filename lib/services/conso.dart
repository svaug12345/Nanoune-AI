import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';

/// Suivi de la dépense API Claude sur le téléphone, avec un plafond par jour.
///
/// Pourquoi : l'espace de travail « Nanon-IA » de la Console Claude a une limite
/// mensuelle ; si elle est dépassée, l'API se bloque pour tout le mois. Le plafond
/// quotidien évite qu'une seule journée (ou un bug) mange tout le budget.
///
/// Le coût est une ESTIMATION calculée à partir des jetons renvoyés par l'API
/// (champ `usage`), au tarif public de Claude Opus 5.5. La facture réelle reste
/// celle de la Console (Usage / Cost).
class Conso {
  // Tarifs Claude Opus 5.5, en dollars par million de jetons.
  static const _entree = 4.0; // jetons lus sans cache
  static const _sortie = 20.0; // jetons écrits par Claude (réflexion comprise)
  static const _cacheEcrit5m = _entree * 1.25; // écriture en cache 5 min
  static const _cacheEcrit1h = _entree * 2; // écriture en cache 1 h
  static const _cacheLu = _entree * 0.1; // relecture du cache : 10 fois moins cher

  static int _n(dynamic v) => (v as num?)?.toInt() ?? 0;

  /// Jetons écrits en cache (5 min + 1 h).
  static int cacheEcrit(Map<String, dynamic>? u) => _n(u?['cache_creation_input_tokens']);

  /// Jetons relus depuis le cache.
  static int cacheLu(Map<String, dynamic>? u) => _n(u?['cache_read_input_tokens']);

  /// Coût estimé d'un appel, en dollars.
  static double cout(Map<String, dynamic>? u) {
    if (u == null) return 0;
    // Détail 5 min / 1 h s'il est fourni, sinon tout est compté au tarif 5 min.
    final detail = u['cache_creation'];
    double ecriture;
    if (detail is Map) {
      ecriture = _n(detail['ephemeral_5m_input_tokens']) * _cacheEcrit5m + _n(detail['ephemeral_1h_input_tokens']) * _cacheEcrit1h;
    } else {
      ecriture = cacheEcrit(u) * _cacheEcrit5m;
    }
    return (_n(u['input_tokens']) * _entree + ecriture + cacheLu(u) * _cacheLu + _n(u['output_tokens']) * _sortie) / 1e6;
  }

  static String _cle() {
    final d = DateTime.now();
    return 'conso_${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Dépense estimée aujourd'hui, en dollars.
  static Future<double> aujourdhui() async => (await SharedPreferences.getInstance()).getDouble(_cle()) ?? 0;

  /// Ajoute le coût d'un appel au total du jour et le renvoie.
  static Future<double> ajouter(Map<String, dynamic>? usage) async {
    final c = cout(usage);
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_cle(), (p.getDouble(_cle()) ?? 0) + c);
    return c;
  }

  /// Message d'erreur si le plafond du jour est atteint, sinon null.
  static Future<String?> bloque() async {
    final plafond = Settings.instance.plafondJour;
    if (plafond <= 0) return null; // 0 = pas de plafond
    final deja = await aujourdhui();
    if (deja < plafond) return null;
    return 'Limite du jour atteinte (${deja.toStringAsFixed(2)} \$ sur ${plafond.toStringAsFixed(2)} \$). '
        'On reprend demain ! En attendant, le mode vocal 🎙️ marche toujours.';
  }
}
