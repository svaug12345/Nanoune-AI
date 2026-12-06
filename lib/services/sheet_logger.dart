import 'dart:convert';

import 'package:http/http.dart' as http;

import 'conso.dart';
import 'plateforme/stockage.dart';
import 'serveur.dart';
import 'settings.dart';

/// Envoie chaque échange vers une Google Sheet (via un script Apps Script).
/// Si l'envoi échoue (pas de réseau…), l'échange est gardé dans une file
/// et renvoyé plus tard. Avec un code d'accès, l'envoi passe par le serveur
/// (l'adresse du script reste alors secrète, même pour la version web).
class SheetLogger {
  static const _file = 'logs_en_attente.jsonl';

  static bool get _actif => Serveur.actif || Settings.instance.sheetUrl.isNotEmpty;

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
    await stockage.ajouterTexte('journal.jsonl', '${jsonEncode(row)}\n');
    if (!_actif) return;
    if (!await _send([row])) {
      await stockage.ajouterTexte(_file, '${jsonEncode(row)}\n');
    }
  }

  /// Renvoie les échanges en attente (appelé au démarrage).
  static Future<void> flush() async {
    final t = await stockage.lireTexte(_file);
    if (!_actif || t == null) return;
    final rows = t.split('\n').where((l) => l.trim().isNotEmpty).map(jsonDecode).toList();
    if (rows.isEmpty) return;
    if (await _send(rows)) await stockage.supprimer(_file);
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
    if (Serveur.actif) return Serveur.journal(rows);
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
