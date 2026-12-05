import 'package:flutter/services.dart';

/// Le programme officiel de 3e et le format du brevet, embarqués dans l'appli
/// (dossier assets/programme). Ils sont donnés à Claude en « mémoire »
/// dans chaque conversation.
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

  /// Tout le programme, balisé par fichier.
  static String get tout => [
        for (final e in fichiers.entries)
          if (get(e.key).isNotEmpty) '<document titre="${e.value}">\n${get(e.key)}\n</document>'
      ].join('\n\n');
}
