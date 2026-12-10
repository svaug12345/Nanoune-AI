import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'conso.dart';
import 'fichiers.dart';
import 'medias.dart';
import 'plateforme/client.dart';
import 'serveur.dart';
import 'settings.dart';
import 'store.dart';

class ClaudeException implements Exception {
  final String message;
  ClaudeException(this.message);
  @override
  String toString() => message;
}

/// Réponse complète d'un appel en streaming.
class ClaudeReply {
  final List<Map<String, dynamic>> content; // blocs à rejouer dans l'historique
  final String text;
  final String stopReason;
  final Map<String, dynamic> usage;
  final String model; // modèle qui a vraiment répondu (peut changer en cas de repli)
  ClaudeReply(this.content, this.text, this.stopReason, this.usage, this.model);
}

/// Appels à l'API Claude en HTTP (il n'existe pas de SDK officiel en Dart).
class Claude {
  static const _url = 'https://api.anthropic.com/v1/messages';
  // Filet de sécurité : si le modèle refuse une demande, l'API relance sur un autre modèle.
  static const _beta = 'server-side-fallback-2026-07-01';

  /// Avec un code d'accès, on passe par le serveur (qui ajoute la clé API) ;
  /// sinon, appel direct avec la clé saisie dans les réglages (ancien mode).
  static Uri get _adresse => Serveur.actif ? Serveur.urlClaude : Uri.parse(_url);

  static Map<String, String> _headers() => {
        'content-type': 'application/json',
        if (Serveur.actif) ...Serveur.entetesClaude else 'x-api-key': Settings.instance.claudeKey,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': _beta,
      };

  /// Le plafond est vérifié par le serveur quand on passe par lui (commun téléphone + web).
  static Future<void> _verifierPlafond() async {
    if (Serveur.actif) return;
    final stop = await Conso.bloque();
    if (stop != null) throw ClaudeException(stop);
  }

  static String _errorMessage(int status, String body) {
    // Session refusée par le serveur : l'appli revient à l'écran de connexion.
    if (status == 401 && Serveur.actif) Serveur.sessionRefusee();
    String detail = '';
    try {
      final j = jsonDecode(body);
      // Message du serveur (plafond atteint, code faux…) ou de l'API Claude.
      if (j['erreur'] != null) return j['erreur'].toString();
      detail = (j['error']?['message'] ?? '').toString();
    } catch (_) {}
    switch (status) {
      case 401:
        return Serveur.actif
            ? (Settings.instance.jeton.isNotEmpty
                ? 'Session expirée. Reconnecte-toi.'
                : 'Code d\'accès incorrect. Vérifie-le dans les réglages ⚙️.')
            : 'Clé API Claude invalide. Vérifie-la dans les réglages ⚙️.';
      case 402:
      case 403:
        return 'Accès refusé par Claude (crédit épuisé ?). $detail';
      case 429:
        return 'Trop de demandes d\'un coup, réessaie dans une minute.';
      case 529:
      case 503:
        return 'Claude est surchargé, réessaie dans un instant.';
      default:
        return 'Erreur Claude ($status). $detail';
    }
  }

  /// Convertit un message local en message API (les photos sont lues depuis le disque).
  static Future<Map<String, dynamic>> toApi(Msg m) async {
    if (m.role == 'assistant') {
      // On ne renvoie PAS les blocs de réflexion (« thinking ») des réponses passées :
      // l'API les signe pour UNE conversation et UN prompt système précis. Dès que le
      // prompt change (cours ajouté, projet, synchro depuis l'autre appareil…), elle les
      // refuse (erreur 400 « Invalid signature in thinking block »). Ils ne servent
      // d'ailleurs à rien pour les tours précédents : seul le texte compte.
      final blocs = [
        for (final b in m.content ?? const [])
          if (b is Map && b['type'] != 'thinking' && b['type'] != 'redacted_thinking') b,
      ];
      // Réponse faite uniquement de réflexion (rare) : on garde au moins son texte.
      if (blocs.isEmpty) blocs.add({'type': 'text', 'text': m.text.isEmpty ? '…' : m.text});
      return {'role': 'assistant', 'content': blocs};
    }
    if (m.role == 'system') return {'role': 'system', 'content': m.text};
    final blocks = <Map<String, dynamic>>[];
    for (final p in m.images) {
      final o = await Medias.lire(p); // photo du téléphone, ou téléchargée depuis le serveur
      if (o == null) continue;
      blocks.add({
        'type': 'image',
        'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': base64Encode(o)},
      });
    }
    // Fichiers joints (PDF, textes, images) : avant le texte, comme le conseille la doc de Claude.
    for (final f in m.fichiers) {
      final b = await Fichiers.bloc(f);
      if (b != null) blocks.add(b);
    }
    if (m.text.trim().isNotEmpty) blocks.add({'type': 'text', 'text': m.text.trim()});
    // L'API refuse un message vide (ex. fichier supprimé du téléphone entre-temps).
    if (blocks.isEmpty) blocks.add({'type': 'text', 'text': '(fichier indisponible)'});
    return {'role': 'user', 'content': blocks};
  }

  /// Envoie la conversation et renvoie la réponse en streaming (onText reçoit chaque morceau).
  ///
  /// 1.8.0 — pour montrer que l'appli n'est pas plantée pendant une longue réflexion :
  /// - [onEtape] reçoit où en est la réponse : 'recu' (Claude a reçu la question),
  ///   'reflexion' (il réfléchit), 'outil' (il utilise un outil), 'ecriture' (il écrit) ;
  /// - [onReflexion] reçoit le texte de réflexion au fil de l'eau, quand l'API l'envoie.
  static Future<ClaudeReply> stream({
    required List<Map<String, dynamic>> system,
    required List<Msg> messages,
    required void Function(String delta) onText,
    void Function(String etape)? onEtape,
    void Function(String delta)? onReflexion,
    String effort = 'medium',
    List<Fichier> joints = const [],
    String jointsTitre = '',
  }) async {
    // Plafond de dépense du jour : on n'appelle pas l'API s'il est atteint.
    await _verifierPlafond();

    final apiMessages = <Map<String, dynamic>>[];
    for (final m in messages) {
      apiMessages.add(await toApi(m));
    }
    // Fichiers du projet : glissés au tout début du premier message de Nanon.
    // Ils restent au même endroit à chaque tour, donc l'API les garde en cache
    // (on ne les repaie pas plein pot à chaque question).
    if (joints.isNotEmpty) {
      final blocs = <Map<String, dynamic>>[];
      for (final f in joints) {
        final b = await Fichiers.bloc(f);
        if (b != null) blocs.add(b);
      }
      final premier = apiMessages.indexWhere((m) => m['role'] == 'user' && m['content'] is List);
      if (blocs.isNotEmpty && premier >= 0) {
        (apiMessages[premier]['content'] as List).insertAll(0, [
          {'type': 'text', 'text': jointsTitre},
          ...blocs,
        ]);
      }
    }
    final body = {
      'model': Settings.instance.model,
      'max_tokens': 64000,
      'stream': true,
      'fallbacks': 'default',
      // Cache de 5 min (écriture à 1,25× le prix, relecture à 0,1×) : suffit pour enchaîner
      // les questions d'une conversation. Le cache 1 h coûtait 2× à l'écriture et ne resservait presque jamais.
      'cache_control': {'type': 'ephemeral'},
      'output_config': {'effort': effort},
      'system': system,
      'messages': apiMessages,
    };

    final client = creerClient(); // sur le web : client « fetch » qui reçoit le texte au fil de l'eau
    try {
      final req = http.Request('POST', _adresse)
        ..headers.addAll(_headers())
        ..body = jsonEncode(body);
      final res = await client.send(req).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) {
        throw ClaudeException(_errorMessage(res.statusCode, await res.stream.bytesToString()));
      }

      // Reconstitue les blocs de la réponse à partir des événements SSE.
      final blocks = <int, Map<String, dynamic>>{};
      final text = StringBuffer();
      var stopReason = '';
      var model = Settings.instance.model;
      final usage = <String, dynamic>{};

      final lines = res.stream.transform(utf8.decoder).transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trim();
        if (data.isEmpty) continue;
        final ev = jsonDecode(data) as Map<String, dynamic>;
        switch (ev['type']) {
          case 'message_start':
            usage.addAll(Map<String, dynamic>.from(ev['message']?['usage'] ?? {}));
            model = ev['message']?['model'] ?? model;
            onEtape?.call('recu');
            break;
          case 'content_block_start':
            final bloc = Map<String, dynamic>.from(ev['content_block']);
            blocks[ev['index']] = bloc;
            // Le type du bloc qui commence dit ce que fait Claude en ce moment.
            switch (bloc['type']) {
              case 'thinking':
              case 'redacted_thinking':
                onEtape?.call('reflexion');
              case 'text':
                onEtape?.call('ecriture');
              case 'tool_use':
              case 'server_tool_use':
                onEtape?.call('outil');
            }
            break;
          case 'content_block_delta':
            final b = blocks[ev['index']];
            final d = ev['delta'] as Map<String, dynamic>;
            if (b == null) break;
            switch (d['type']) {
              case 'text_delta':
                b['text'] = (b['text'] ?? '') + d['text'];
                text.write(d['text']);
                onText(d['text']);
                break;
              case 'thinking_delta':
                b['thinking'] = (b['thinking'] ?? '') + d['thinking'];
                onReflexion?.call(d['thinking']);
                break;
              case 'signature_delta':
                b['signature'] = d['signature'];
                break;
            }
            break;
          case 'message_delta':
            stopReason = ev['delta']?['stop_reason'] ?? stopReason;
            usage.addAll(Map<String, dynamic>.from(ev['usage'] ?? {}));
            break;
          case 'error':
            throw ClaudeException('Erreur Claude : ${ev['error']?['message'] ?? 'inconnue'}');
        }
      }
      final keys = blocks.keys.toList()..sort();
      final content = [for (final k in keys) blocks[k]!];
      await Conso.ajouter(usage);
      return ClaudeReply(content, text.toString(), stopReason, usage, model);
    } on http.ClientException {
      throw ClaudeException('Pas de connexion internet (ou serveur injoignable).');
    } on TimeoutException {
      throw ClaudeException('Claude met trop de temps à répondre, réessaie.');
    } finally {
      client.close();
    }
  }

  static const _coursSchema = {
    'type': 'object',
    'properties': {
      'titre': {'type': 'string', 'description': 'Titre court du cours'},
      'matiere': {'type': 'string', 'description': 'Matière (Maths, Français, Histoire-Géo, SVT, Anglais...)'},
      'transcription': {
        'type': 'string',
        'description': 'Transcription fidèle et complète du cours en Markdown, dans l\'ordre des photos. Schémas décrits entre crochets.'
      },
      'resume': {'type': 'string', 'description': 'Résumé en 2-3 phrases de ce qu\'il faut retenir'},
    },
    'required': ['titre', 'matiere', 'transcription', 'resume'],
    'additionalProperties': false,
  };

  /// Lit les photos d'un cours et renvoie {titre, matiere, transcription, resume}.
  static Future<Map<String, dynamic>> analyseCours(List<String> photos, String precision) async {
    await _verifierPlafond();
    final content = <Map<String, dynamic>>[];
    for (final p in photos) {
      final o = await Medias.lire(p);
      if (o == null) continue;
      content.add({
        'type': 'image',
        'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': base64Encode(o)},
      });
    }
    final prenom = Settings.instance.prenom;
    content.add({
      'type': 'text',
      'text': 'Ces photos sont des pages de cours de $prenom (manuscrites ou imprimées). '
          'Recopie fidèlement tout le contenu, sans rien inventer ; si un passage est illisible, écris [illisible].'
          '${precision.trim().isNotEmpty ? '\nPrécision de $prenom : ${precision.trim()}' : ''}',
    });

    final http.Response res;
    final client = creerClient();
    try {
      res = await client
          .post(_adresse,
              headers: _headers(),
              body: jsonEncode({
                'model': Settings.instance.model,
                'max_tokens': 16000,
                'fallbacks': 'default',
                'output_config': {
                  'effort': 'medium',
                  'format': {'type': 'json_schema', 'schema': _coursSchema},
                },
                'messages': [
                  {'role': 'user', 'content': content}
                ],
              }))
          .timeout(const Duration(minutes: 5));
    } on http.ClientException {
      throw ClaudeException('Pas de connexion internet (ou serveur injoignable).');
    } on TimeoutException {
      throw ClaudeException('L\'analyse a pris trop de temps, réessaie avec moins de photos.');
    } finally {
      client.close();
    }
    final bodyText = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) throw ClaudeException(_errorMessage(res.statusCode, bodyText));
    final j = jsonDecode(bodyText);
    if (j['stop_reason'] == 'refusal') throw ClaudeException('Claude n\'a pas pu lire ces photos.');
    final txt = (j['content'] as List).firstWhere((b) => b['type'] == 'text')['text'] as String;
    final usage = Map<String, dynamic>.from(j['usage'] ?? {});
    await Conso.ajouter(usage);
    return {...jsonDecode(txt) as Map<String, dynamic>, 'usage': usage, 'modele': j['model'] ?? Settings.instance.model};
  }
}
