import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'medias.dart';
import 'plateforme/stockage.dart';
import 'synchro.dart';


String newId() {
  final now = DateTime.now();
  // 8 chiffres hexadécimaux au hasard, tirés en deux fois 4.
  // ⚠️ Ne pas écrire Random().nextInt(1 << 32) : sur le web, le calcul se fait en
  // JavaScript sur 32 bits, « 1 << 32 » y vaut 0 et nextInt(0) plante. C'est ce qui
  // empêchait le premier message d'une nouvelle conversation de partir (v1.7.3).
  final hasard = Random();
  final r = [for (var i = 0; i < 2; i++) hasard.nextInt(0x10000).toRadixString(16).padLeft(4, '0')].join();
  return '${now.toIso8601String().substring(0, 10)}_$r';
}

/// Un cours photographié puis retranscrit par Claude.
class Cours {
  final String id;
  final DateTime date;
  final String titre;
  final String matiere;
  final String transcription;
  final String resume;
  final List<String> photos; // références « m:… » (voir medias.dart)

  Cours({
    required this.id,
    required this.date,
    required this.titre,
    required this.matiere,
    required this.transcription,
    required this.resume,
    required this.photos,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'titre': titre,
        'matiere': matiere,
        'transcription': transcription,
        'resume': resume,
        'photos': photos,
      };

  factory Cours.fromJson(Map<String, dynamic> j) => Cours(
        id: j['id'],
        date: DateTime.parse(j['date']),
        titre: j['titre'] ?? '',
        matiere: j['matiere'] ?? '',
        transcription: j['transcription'] ?? '',
        resume: j['resume'] ?? '',
        photos: List<String>.from(j['photos'] ?? const []),
      );
}

/// Un fichier joint (PDF, texte, image), enregistré comme média (voir medias.dart).
class Fichier {
  final String path; // référence « m:… » (ou ancien chemin sur le téléphone)
  final String nom; // nom affiché (ex. « exposé.pdf »)
  final String mime; // type (application/pdf, text/plain, image/png…)
  final int taille; // en octets

  const Fichier({required this.path, required this.nom, required this.mime, this.taille = 0});

  String get _ext => nom.contains('.') ? nom.split('.').last.toLowerCase() : '';
  bool get estPdf => mime == 'application/pdf' || _ext == 'pdf';
  bool get estImage => mime.startsWith('image/') || ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(_ext);
  bool get estTexte =>
      !estPdf &&
      !estImage &&
      (mime.startsWith('text/') ||
          mime == 'application/json' ||
          ['txt', 'md', 'csv', 'json', 'html', 'xml', 'py', 'js', 'dart', 'tex', 'srt'].contains(_ext));

  /// Taille lisible : « 340 Ko », « 2,1 Mo ».
  String get tailleLisible {
    if (taille <= 0) return '';
    if (taille < 1024 * 1024) return '${(taille / 1024).ceil()} Ko';
    return '${(taille / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} Mo';
  }

  Map<String, dynamic> toJson() => {'path': path, 'nom': nom, 'mime': mime, 'taille': taille};

  factory Fichier.fromJson(Map<String, dynamic> j) =>
      Fichier(path: j['path'], nom: j['nom'] ?? 'fichier', mime: j['mime'] ?? '', taille: (j['taille'] as num?)?.toInt() ?? 0);
}

/// Un projet, comme dans l'appli Claude : un nom, des instructions que l'IA suit
/// dans toutes les conversations du projet, et des fichiers qu'elle a toujours sous les yeux.
class Projet {
  final String id;
  final DateTime date;
  String nom;
  String description;
  String instructions;
  final List<Fichier> fichiers;

  Projet({
    required this.id,
    required this.date,
    required this.nom,
    this.description = '',
    this.instructions = '',
    List<Fichier>? fichiers,
  }) : fichiers = fichiers ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'nom': nom,
        'description': description,
        'instructions': instructions,
        'fichiers': fichiers.map((f) => f.toJson()).toList(),
      };

  factory Projet.fromJson(Map<String, dynamic> j) => Projet(
        id: j['id'],
        date: DateTime.parse(j['date']),
        nom: j['nom'] ?? 'Projet',
        description: j['description'] ?? '',
        instructions: j['instructions'] ?? '',
        fichiers: ((j['fichiers'] as List?) ?? []).map((f) => Fichier.fromJson(Map<String, dynamic>.from(f))).toList(),
      );
}

/// Un message tel qu'on le garde sur le téléphone.
/// - user      : text + images (chemins de fichiers)
/// - assistant : content = blocs renvoyés par l'API, rejoués tels quels
/// - system    : consigne ajoutée en cours de conversation
class Msg {
  final String role;
  final String text;
  final List<String> images;
  final List<Fichier> fichiers; // PDF, textes… joints par l'utilisatrice
  final List<dynamic>? content;
  /// Réponses de l'IA : temps passé avant la réponse complète (en secondes), pour
  /// afficher « Réflexion · 12 s » sous forme repliée, comme Claude.
  final int? secondes;

  Msg({required this.role, this.text = '', this.images = const [], this.fichiers = const [], this.content, this.secondes});

  /// Le texte de réflexion (« thinking ») de la réponse, s'il y en a un.
  /// Il n'est jamais renvoyé à l'API (voir Claude.toApi), seulement affiché.
  String get reflexion {
    if (role != 'assistant' || content == null) return '';
    return content!
        .where((b) => b is Map && b['type'] == 'thinking')
        .map((b) => (b['thinking'] ?? '') as String)
        .join('\n\n')
        .trim();
  }

  String get displayText {
    if (role != 'assistant' || content == null) return text;
    return content!
        .where((b) => b is Map && b['type'] == 'text')
        .map((b) => b['text'] as String)
        .join();
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        if (text.isNotEmpty) 'text': text,
        if (images.isNotEmpty) 'images': images,
        if (fichiers.isNotEmpty) 'fichiers': fichiers.map((f) => f.toJson()).toList(),
        if (content != null) 'content': content,
        if (secondes != null) 'secondes': secondes,
      };

  factory Msg.fromJson(Map<String, dynamic> j) => Msg(
        role: j['role'],
        text: j['text'] ?? '',
        images: List<String>.from(j['images'] ?? const []),
        fichiers: ((j['fichiers'] as List?) ?? []).map((f) => Fichier.fromJson(Map<String, dynamic>.from(f))).toList(),
        content: j['content'] as List<dynamic>?,
        secondes: (j['secondes'] as num?)?.toInt(),
      );
}

class Conversation {
  final String id;
  final DateTime date;
  DateTime maj;
  String titre;
  final List<String> coursIds;
  String? projetId; // projet auquel appartient la conversation (facultatif)
  final List<String> docs; // documents du programme joints (ex. 'brevet', 'maths'), souvent aucun
  final bool vocal; // conversation faite avec l'agent vocal (lecture seule)
  bool epingle; // 1.8.0 : épinglée en haut du menu (comme dans Claude)
  bool archive; // 1.8.0 : archivée = rangée hors des « Récents », sans être supprimée
  final List<Msg> messages;

  Conversation({
    required this.id,
    required this.date,
    required this.maj,
    required this.titre,
    required this.coursIds,
    this.projetId,
    this.docs = const [],
    this.vocal = false,
    this.epingle = false,
    this.archive = false,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'maj': maj.toIso8601String(),
        'titre': titre,
        'coursIds': coursIds,
        if (projetId != null) 'projetId': projetId,
        if (docs.isNotEmpty) 'docs': docs,
        'vocal': vocal,
        if (epingle) 'epingle': true,
        if (archive) 'archive': true,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'],
        date: DateTime.parse(j['date']),
        maj: DateTime.parse(j['maj'] ?? j['date']),
        titre: j['titre'] ?? '',
        coursIds: List<String>.from(j['coursIds'] ?? const []),
        projetId: j['projetId'],
        docs: List<String>.from(j['docs'] ?? const []),
        vocal: j['vocal'] ?? false,
        epingle: j['epingle'] ?? false,
        archive: j['archive'] ?? false,
        messages: (j['messages'] as List).map((m) => Msg.fromJson(m)).toList(),
      );
}

/// Stockage local (dossier privé de l'appli).
class Store {
  // Les documents sont rangés par genre : « conversations/<id>.json », « projets/… », « cours/… ».
  // Chaque enregistrement est aussi signalé à la synchronisation (envoi au serveur).

  static Future<void> init() => stockage.init();

  /// Augmente à chaque conversation (ou projet, 1.8.2) enregistré ou supprimé sur CET appareil :
  /// le menu latéral l'écoute pour se remettre à jour tout de suite (renommage,
  /// épingle, archive…). Les changements venus d'un autre appareil passent, eux,
  /// par Synchro.
  static final revision = ValueNotifier<int>(0);

  static Future<List<Map<String, dynamic>>> _tous(String genre) async {
    final res = <Map<String, dynamic>>[];
    for (final nom in await stockage.lister(genre)) {
      if (!nom.endsWith('.json')) continue;
      try {
        res.add(Map<String, dynamic>.from(jsonDecode(await stockage.lireTexte('$genre/$nom') ?? '')));
      } catch (_) {} // fichier abîmé : ignoré
    }
    return res;
  }

  static Future<Map<String, dynamic>?> _un(String genre, String id) async {
    final t = await stockage.lireTexte('$genre/$id.json');
    if (t == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(t));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _ecrire(String genre, String id, Map<String, dynamic> json) async {
    await stockage.ecrireTexte('$genre/$id.json', jsonEncode(json));
    if (genre == 'conversations' || genre == 'projets') revision.value++;
    await Synchro.instance.modifie(genre, id);
  }

  static Future<void> _effacer(String genre, String id) async {
    await stockage.supprimer('$genre/$id.json');
    if (genre == 'conversations' || genre == 'projets') revision.value++;
    await Synchro.instance.supprime(genre, id);
  }

  // ---- Cours ----

  static Future<List<Cours>> listCours() async {
    final list = (await _tous('cours')).map(Cours.fromJson).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  static Future<void> saveCours(Cours c) => _ecrire('cours', c.id, c.toJson());

  static Future<void> deleteCours(Cours c) async {
    await _effacer('cours', c.id);
    for (final p in c.photos) {
      await Medias.supprimer(p);
    }
  }

  // ---- Conversations ----

  static Future<List<Conversation>> listConversations() async {
    final list = (await _tous('conversations')).map(Conversation.fromJson).toList();
    list.sort((a, b) => b.maj.compareTo(a.maj));
    return list;
  }

  static Future<void> saveConversation(Conversation c) => _ecrire('conversations', c.id, c.toJson());

  static Future<void> deleteConversation(Conversation c) => _effacer('conversations', c.id);

  // ---- Projets ----

  static Future<List<Projet>> listProjets() async {
    final list = (await _tous('projets')).map(Projet.fromJson).toList();
    list.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
    return list;
  }

  static Future<Projet?> getProjet(String id) async {
    final j = await _un('projets', id);
    return j == null ? null : Projet.fromJson(j);
  }

  static Future<void> saveProjet(Projet p) => _ecrire('projets', p.id, p.toJson());

  /// Supprime le projet et ses fichiers. Ses conversations sont gardées
  /// (elles redeviennent des conversations normales).
  static Future<void> deleteProjet(Projet p) async {
    await _effacer('projets', p.id);
    for (final x in p.fichiers) {
      await supprimerFichier(x);
    }
    for (final c in await listConversations()) {
      if (c.projetId == p.id) {
        c.projetId = null;
        await saveConversation(c);
      }
    }
  }

  // ---- Fichiers et photos ----
  // Depuis la 1.7.0, photos et fichiers sont déjà enregistrés comme médias (« m:… »)
  // au moment où on les choisit : ces fonctions ne font plus que convertir un éventuel
  // ancien chemin.

  static Future<Fichier> keepFichier(Fichier f) async {
    if (Medias.estRef(f.path)) return f;
    final ref = await Medias.convertir(f.path, mime: f.mime);
    return Fichier(path: ref ?? f.path, nom: f.nom, mime: f.mime, taille: f.taille);
  }

  static Future<void> supprimerFichier(Fichier f) => Medias.supprimer(f.path);

  static Future<String> keepPhoto(String path) async => await Medias.convertir(path) ?? path;
}
