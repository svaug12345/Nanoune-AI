import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'conso.dart';
import 'plateforme/stockage.dart';
import 'serveur.dart';
import 'settings.dart';

/// Envoie chaque échange vers une Google Sheet (via un script Apps Script).
/// Si l'envoi échoue (pas de réseau…), l'échange est gardé dans une file
/// et renvoyé plus tard. Quand on est connecté, l'envoi passe par le serveur
/// (l'adresse du script reste alors secrète, même pour la version web).
///
/// 1.10.0 : chaque ligne est rattachée au compte. C'est le serveur qui écrit
/// l'adresse mail du compte dans la colonne « Compte » (d'après la session) ;
/// l'appli indique seulement d'où vient la ligne (« android » ou « web »).
class SheetLogger {
  static const _file = 'logs_en_attente.jsonl';

  // ---- État du journal, affiché dans Réglages (1.9.4) ----
  /// Résultat du dernier envoi : true = reçu, false = échec, null = rien tenté
  /// depuis l'ouverture de l'appli.
  static bool? dernierEnvoiOk;
  /// Pourquoi le dernier envoi a échoué (vide s'il a réussi).
  static String derniereErreur = '';

  /// Nombre de lignes gardées sur l'appareil en attendant de pouvoir partir.
  static Future<int> enAttente() async {
    final t = await stockage.lireTexte(_file);
    if (t == null) return 0;
    return t.split('\n').where((l) => l.trim().isNotEmpty).length;
  }

  /// D'où part la ligne : colonne « Appareil » du journal.
  static const _appareil = kIsWeb ? 'web' : 'android';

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
      'appareil': _appareil,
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

  /// Envoie une ligne de test. Renvoie null si la Sheet l'a reçue, sinon la raison
  /// de l'échec. Si ça marche, renvoie aussi dans la foulée les lignes en attente.
  static Future<String?> test() async {
    final ok = await _send([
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
        'appareil': _appareil,
      }
    ]);
    if (!ok) return derniereErreur.isEmpty ? 'échec de l\'envoi' : derniereErreur;
    await flush();
    return null;
  }

  /// Envoie des lignes et note le résultat (pour l'affichage dans Réglages).
  static Future<bool> _send(List<dynamic> rows) async {
    final erreur = await _envoyer(rows);
    dernierEnvoiOk = erreur == null;
    derniereErreur = erreur ?? '';
    return erreur == null;
  }

  /// Renvoie null si l'envoi a marché, sinon la raison de l'échec.
  static Future<String?> _envoyer(List<dynamic> rows) async {
    if (Serveur.actif) return Serveur.journal(rows);
    try {
      // Apps Script répond par une redirection (302) une fois la ligne écrite.
      final res = await http
          .post(Uri.parse(Settings.instance.sheetUrl),
              headers: {'content-type': 'text/plain;charset=utf-8'}, body: jsonEncode({'rows': rows}))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200 || res.statusCode == 302) return null;
      return 'le script Google a répondu ${res.statusCode}';
    } catch (e) {
      return 'script injoignable ($e)';
    }
  }
}
