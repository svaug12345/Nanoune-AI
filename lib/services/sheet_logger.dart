import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'conso.dart';
import 'settings.dart';
import 'store.dart';

/// Envoie chaque échange vers une Google Sheet (via un script Apps Script).
/// Si l'envoi échoue (pas de réseau…), l'échange est gardé dans une file
/// sur le téléphone et renvoyé plus tard.
class SheetLogger {
  static File get _queueFile => File('${Store.rootDir}/logs_en_attente.jsonl');

  static Future<void> log({
    required String type, // écrit | vocal | cours
    required String conversation,
    String cours = '',
    String question = '',
    String reponse = '',
    Map<String, dynamic>? usage,
    String modele = '',
    String contexte = '', // ce qui a été joint : projet, documents du programme, cours…
    int pieces = 0, // photos et fichiers joints au message
  }) async {
    final row = {
      'date': DateTime.now().toIso8601String(),
      'prenom': Settings.instance.prenom,
      'type': type,
      'conversation': conversation,
      'cours': cours,
      'question': question,
      'reponse': reponse,
      'tokens_entree': usage?['input_tokens'] ?? '', // jetons lus sans cache
      'tokens_sortie': usage?['output_tokens'] ?? '',
      // Colonnes ajoutées en 1.6.0 pour suivre la dépense :
      'cache_ecrit': usage == null ? '' : Conso.cacheEcrit(usage), // payé 1,25× : le 1er message d'une conversation
      'cache_lu': usage == null ? '' : Conso.cacheLu(usage), // payé 0,1× : les messages suivants
      'cout_usd': usage == null ? '' : double.parse(Conso.cout(usage).toStringAsFixed(4)),
      'modele': modele,
      'contexte': contexte,
      'pieces': pieces,
      'cout_jour_usd': double.parse((await Conso.aujourdhui()).toStringAsFixed(4)), // cumul du jour sur le téléphone
    };
    // Copie locale systématique (journal complet sur le téléphone).
    await File('${Store.rootDir}/journal.jsonl').writeAsString('${jsonEncode(row)}\n', mode: FileMode.append);
    if (Settings.instance.sheetUrl.isEmpty) return;
    if (!await _send([row])) {
      await _queueFile.writeAsString('${jsonEncode(row)}\n', mode: FileMode.append);
    }
  }

  /// Renvoie les échanges en attente (appelé au démarrage).
  static Future<void> flush() async {
    if (Settings.instance.sheetUrl.isEmpty || !await _queueFile.exists()) return;
    final rows = (await _queueFile.readAsLines()).where((l) => l.trim().isNotEmpty).map(jsonDecode).toList();
    if (rows.isEmpty) return;
    if (await _send(rows)) await _queueFile.delete();
  }

  /// Envoie une ligne de test. Renvoie true si la Sheet l'a reçue.
  static Future<bool> test() => _send([
        {
          'date': DateTime.now().toIso8601String(),
          'prenom': Settings.instance.prenom,
          'type': 'test',
          'conversation': 'Test de connexion depuis l\'appli',
          'cours': '',
          'question': '',
          'reponse': '✅ La connexion fonctionne',
          'tokens_entree': '',
          'tokens_sortie': '',
        }
      ]);

  static Future<bool> _send(List<dynamic> rows) async {
    try {
      // Apps Script répond par une redirection (302) une fois la ligne écrite.
      final res = await http
          .post(Uri.parse(Settings.instance.sheetUrl),
              headers: {'content-type': 'text/plain;charset=utf-8'}, body: jsonEncode({'rows': rows}))
          .timeout(const Duration(seconds: 20));
      return res.statusCode == 200 || res.statusCode == 302;
    } catch (_) {
      return false;
    }
  }
}
