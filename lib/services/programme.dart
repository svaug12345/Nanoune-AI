import 'package:flutter/services.dart';

/// Le programme officiel de 3e et le format du brevet, embarqués dans l'appli
/// (dossier assets/programme). Ils ne sont PLUS envoyés dans chaque conversation
/// (trop coûteux) : seulement là où ils servent (épreuves du brevet, oral, mode vocal).
class Programme {
  static const fichiers = {
    'brevet': 'Le brevet (DNB) : modalités et épreuves',
    'oral-brevet': 'L\'oral du brevet',
    'francais': 'Programme de français',
    'maths': 'Programme de mathématiques',
    'histoire-geo-emc': 'Programme d\'histoire, géographie et EMC',
    'sciences': 'Programme de sciences (physique-chimie, SVT, technologie)',
    'autres-matieres': 'Langues, arts, EPS et socle commun',
  };

  static final _textes = <String, String>{};

  static Future<void> charger() async {
    for (final f in fichiers.keys) {
      try {
        _textes[f] = await rootBundle.loadString('assets/programme/$f.md');
      } catch (_) {
        _textes[f] = '';
      }
    }
  }

  static String get(String f) => _textes[f] ?? '';

  /// Les documents demandés, balisés par fichier (chaîne vide si aucun).
  static String documents(List<String> cles) => [
        for (final k in cles)
          if (get(k).isNotEmpty) '<document titre="${fichiers[k] ?? k}">\n${get(k)}\n</document>'
      ].join('\n\n');
}
