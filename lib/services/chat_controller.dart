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
  Projet? projet; // projet de la conversation en cours (comme dans Claude)
  /// Documents du programme à joindre (ex. ['brevet', 'maths']).
  /// Vide par défaut : Claude connaît déjà le programme de 3e, et chaque document
  /// envoyé se paie à chaque conversation. On ne les joint que là où ils servent
  /// vraiment (sujets blancs, épreuves du brevet, oral).
  List<String> docs = [];
  bool busy = false;
  String streaming = ''; // réponse en cours d'écriture
  String? error;

  // ---- Pendant que l'IA prépare sa réponse (1.8.0) ----
  /// Heure d'envoi de la question : sert au petit chrono « Je réfléchis · 12 s ».
  DateTime? debut;
  /// Où en est la réponse : 'envoi', 'recu', 'reflexion', 'outil' ou 'ecriture'.
  String etape = '';
  /// Texte de réflexion reçu jusqu'ici (affiché en petit, replié).
  String reflexion = '';

  /// Texte à mettre dans la zone de saisie (sans l'envoyer), par ex. depuis
  /// l'écran « Programme » (« Ma question sur ce chapitre »). L'écran de discussion
  /// le récupère puis le remet à null.
  String? brouillon;

  /// Prévient les écrans qu'une conversation a changé (renommée, épinglée…).
  void actualiser() => notifyListeners();

  void nouvelle({List<Cours> avecCours = const [], Projet? dansProjet, List<String> avecDocs = const []}) {
    conv = null;
    docs = List.of(avecDocs);
    cours = List.of(avecCours);
    projet = dansProjet;
    streaming = '';
    error = null;
    notifyListeners();
  }

  Future<void> ouvrir(Conversation c) async {
    final tous = await Store.listCours();
    conv = c;
    cours = tous.where((x) => c.coursIds.contains(x.id)).toList();
    projet = c.projetId == null ? null : await Store.getProjet(c.projetId!);
    docs = List.of(c.docs);
    streaming = '';
    error = null;
    notifyListeners();
  }

  /// Range la conversation (en cours ou à venir) dans un projet, ou l'en sort (null).
  Future<void> choisirProjet(Projet? p) async {
    projet = p;
    if (conv != null) {
      conv!.projetId = p?.id;
      await Store.saveConversation(conv!);
    }
    notifyListeners();
  }

  /// Change les cours joints à la conversation.
  Future<void> choisirCours(List<Cours> l) async {
    cours = List.of(l);
    if (conv != null) {
      conv!.coursIds
        ..clear()
        ..addAll(l.map((c) => c.id));
      await Store.saveConversation(conv!);
    }
    notifyListeners();
  }

  /// Recharge le projet (après une modification de ses instructions ou fichiers).
  Future<void> rafraichirProjet() async {
    if (projet == null) return;
    projet = await Store.getProjet(projet!.id);
    notifyListeners();
  }

  /// Met [texte] dans la zone de saisie de la discussion, sans l'envoyer.
  void preparer(String texte) {
    brouillon = texte;
    notifyListeners();
  }

  /// Envoie un message. [titre] : titre de la conversation si elle est nouvelle
  /// (sinon c'est le début du message).
  Future<void> envoyer(String text, {List<String> photos = const [], List<Fichier> fichiers = const [], String? titre}) async {
    if (busy || (text.trim().isEmpty && photos.isEmpty && fichiers.isEmpty)) return;
    final now = DateTime.now();
    titre ??= text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (titre.isEmpty) titre = fichiers.isNotEmpty ? '📎 ${fichiers.first.nom}' : '📷 Photo';
    conv ??= Conversation(
      id: newId(),
      date: now,
      maj: now,
      titre: titre,
      coursIds: cours.map((c) => c.id).toList(),
      projetId: projet?.id,
      docs: List.of(docs),
      messages: [],
    );
    if (conv!.titre.length > 60) conv!.titre = '${conv!.titre.substring(0, 60)}…';
    final kept = <String>[];
    for (final p in photos) {
      kept.add(await Store.keepPhoto(p));
    }
    final gardes = <Fichier>[];
    for (final f in fichiers) {
      gardes.add(await Store.keepFichier(f));
    }
    conv!.messages.add(Msg(role: 'user', text: text.trim(), images: kept, fichiers: gardes));
    await _repondre(text.trim() +
        (kept.isNotEmpty ? ' [+${kept.length} photo(s)]' : '') +
        (gardes.isNotEmpty ? ' [+ ${gardes.map((f) => f.nom).join(', ')}]' : ''));
  }

  /// Refait la dernière réponse (bouton « Réessayer »).
  Future<void> relancer() async {
    final m = conv?.messages;
    if (busy || m == null || m.isEmpty || m.last.role != 'assistant') return;
    m.removeLast();
    final q = m.lastWhere((x) => x.role == 'user', orElse: () => Msg(role: 'user', text: ''));
    await _repondre(q.text, retry: true);
  }

  Future<void> _repondre(String question, {bool retry = false}) async {
    busy = true;
    streaming = '';
    error = null;
    debut = DateTime.now();
    etape = 'envoi';
    reflexion = '';
    notifyListeners();

    try {
      final reply = await Claude.stream(
        system: systemPrompt(cours, projet: projet, docs: docs),
        messages: conv!.messages,
        joints: projet?.fichiers ?? const [],
        jointsTitre: 'Fichiers du projet « ${projet?.nom ?? ''} » :',
        onText: (d) {
          streaming += d;
          notifyListeners();
        },
        onEtape: (e) {
          etape = e;
          notifyListeners();
        },
        onReflexion: (d) {
          reflexion += d;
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
      conv!.messages.add(Msg(
        role: 'assistant',
        content: content,
        secondes: DateTime.now().difference(debut ?? DateTime.now()).inSeconds,
      ));
      conv!.maj = DateTime.now();
      await Store.saveConversation(conv!);
      SheetLogger.log(
        type: 'écrit',
        conversation: conv!.titre,
        cours: cours.map((c) => c.titre).join(', '),
        question: question,
        reponse: reply.text,
        usage: reply.usage,
        modele: reply.model,
        // Ce qui alourdit la requête : utile pour comprendre ce qui coûte.
        contexte: [
          if (projet != null) 'projet « ${projet!.nom} » (${projet!.fichiers.length} fichier(s))',
          if (docs.isNotEmpty) 'docs : ${docs.join(', ')}',
          if (cours.isNotEmpty) '${cours.length} cours',
          '${conv!.messages.length} messages',
        ].join(' · '),
        pieces: conv!.messages.lastWhere((m) => m.role == 'user', orElse: () => Msg(role: 'user')).images.length +
            conv!.messages.lastWhere((m) => m.role == 'user', orElse: () => Msg(role: 'user')).fichiers.length,
      );
    } catch (e) {
      // On retire la question restée sans réponse pour pouvoir la renvoyer.
      if (!retry) conv!.messages.removeLast();
      if (conv!.messages.isEmpty) conv = null;
      error = e.toString();
    } finally {
      busy = false;
      streaming = '';
      etape = '';
      reflexion = '';
      debut = null;
      notifyListeners();
    }
  }
}
