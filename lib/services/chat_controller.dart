import 'package:flutter/foundation.dart';

import 'claude.dart';
import 'prompts.dart';
import 'sheet_logger.dart';
import 'store.dart';

/// Gère la conversation écrite en cours (partagée entre les onglets).
class ChatController extends ChangeNotifier {
  static final ChatController instance = ChatController._();
  ChatController._();

  Conversation? conv;
  List<Cours> cours = [];
  bool busy = false;
  String streaming = ''; // réponse en cours d'écriture
  String? error;

  void nouvelle({List<Cours> avecCours = const []}) {
    conv = null;
    cours = List.of(avecCours);
    streaming = '';
    error = null;
    notifyListeners();
  }

  Future<void> ouvrir(Conversation c) async {
    final tous = await Store.listCours();
    conv = c;
    cours = tous.where((x) => c.coursIds.contains(x.id)).toList();
    streaming = '';
    error = null;
    notifyListeners();
  }

  Future<void> envoyer(String text, {List<String> photos = const []}) async {
    if (busy || (text.trim().isEmpty && photos.isEmpty)) return;
    final now = DateTime.now();
    conv ??= Conversation(
      id: newId(),
      date: now,
      maj: now,
      titre: text.trim().isEmpty ? '📷 Photo' : text.trim().replaceAll(RegExp(r'\s+'), ' '),
      coursIds: cours.map((c) => c.id).toList(),
      messages: [],
    );
    if (conv!.titre.length > 60) conv!.titre = '${conv!.titre.substring(0, 60)}…';
    final kept = <String>[];
    for (final p in photos) {
      kept.add(await Store.keepPhoto(p));
    }
    conv!.messages.add(Msg(role: 'user', text: text.trim(), images: kept));
    busy = true;
    streaming = '';
    error = null;
    notifyListeners();

    try {
      final reply = await Claude.stream(
        system: systemPrompt(cours),
        messages: conv!.messages,
        onText: (d) {
          streaming += d;
          notifyListeners();
        },
      );
      var content = reply.content;
      if (reply.stopReason == 'refusal') {
        content = [
          ...content,
          {'type': 'text', 'text': '\n\n_Je ne peux pas répondre à ça. Essaie de reformuler ta question._'}
        ];
      }
      conv!.messages.add(Msg(role: 'assistant', content: content));
      conv!.maj = DateTime.now();
      await Store.saveConversation(conv!);
      SheetLogger.log(
        type: 'écrit',
        conversation: conv!.titre,
        cours: cours.map((c) => c.titre).join(', '),
        question: text.trim() + (kept.isNotEmpty ? ' [+${kept.length} photo(s)]' : ''),
        reponse: reply.text,
        usage: reply.usage,
      );
    } catch (e) {
      // On retire la question restée sans réponse pour pouvoir la renvoyer.
      conv!.messages.removeLast();
      if (conv!.messages.isEmpty) conv = null;
      error = e.toString();
    } finally {
      busy = false;
      streaming = '';
      notifyListeners();
    }
  }
}
