import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

String newId() {
  final now = DateTime.now();
  final r = Random().nextInt(1 << 32).toRadixString(16).padLeft(8, '0');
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
  final List<String> photos; // chemins locaux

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

/// Un fichier joint (PDF, texte, image), copié dans le dossier de l'appli.
class Fichier {
  final String path; // chemin local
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

  Msg({required this.role, this.text = '', this.images = const [], this.fichiers = const [], this.content});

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
      };

  factory Msg.fromJson(Map<String, dynamic> j) => Msg(
        role: j['role'],
        text: j['text'] ?? '',
        images: List<String>.from(j['images'] ?? const []),
        fichiers: ((j['fichiers'] as List?) ?? []).map((f) => Fichier.fromJson(Map<String, dynamic>.from(f))).toList(),
        content: j['content'] as List<dynamic>?,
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
        messages: (j['messages'] as List).map((m) => Msg.fromJson(m)).toList(),
      );
}

/// Stockage local (dossier privé de l'appli).
class Store {
  static late Directory _root;

  static Future<void> init() async {
    _root = await getApplicationDocumentsDirectory();
    for (final d in ['cours', 'conversations', 'photos', 'projets', 'fichiers']) {
      await Directory('${_root.path}/$d').create(recursive: true);
    }
  }

  static String get photosDir => '${_root.path}/photos';
  static String get rootDir => _root.path;

  static Future<List<Cours>> listCours() async {
    final files = Directory('${_root.path}/cours').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
    final list = <Cours>[];
    for (final f in files) {
      try {
        list.add(Cours.fromJson(jsonDecode(await f.readAsString())));
      } catch (_) {}
    }
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  static Future<void> saveCours(Cours c) =>
      File('${_root.path}/cours/${c.id}.json').writeAsString(jsonEncode(c.toJson()));

  static Future<void> deleteCours(Cours c) async {
    await File('${_root.path}/cours/${c.id}.json').delete();
    for (final p in c.photos) {
      final f = File(p);
      if (await f.exists()) await f.delete();
    }
  }

  static Future<List<Conversation>> listConversations() async {
    final files = Directory('${_root.path}/conversations').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
    final list = <Conversation>[];
    for (final f in files) {
      try {
        list.add(Conversation.fromJson(jsonDecode(await f.readAsString())));
      } catch (_) {}
    }
    list.sort((a, b) => b.maj.compareTo(a.maj));
    return list;
  }

  static Future<void> saveConversation(Conversation c) =>
      File('${_root.path}/conversations/${c.id}.json').writeAsString(jsonEncode(c.toJson()));

  static Future<void> deleteConversation(Conversation c) async {
    final f = File('${_root.path}/conversations/${c.id}.json');
    if (await f.exists()) await f.delete();
  }

  // ---- Projets ----

  static Future<List<Projet>> listProjets() async {
    final files = Directory('${_root.path}/projets').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
    final list = <Projet>[];
    for (final f in files) {
      try {
        list.add(Projet.fromJson(jsonDecode(await f.readAsString())));
      } catch (_) {}
    }
    list.sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
    return list;
  }

  static Future<Projet?> getProjet(String id) async {
    final f = File('${_root.path}/projets/$id.json');
    if (!await f.exists()) return null;
    try {
      return Projet.fromJson(jsonDecode(await f.readAsString()));
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveProjet(Projet p) =>
      File('${_root.path}/projets/${p.id}.json').writeAsString(jsonEncode(p.toJson()));

  /// Supprime le projet et ses fichiers. Ses conversations sont gardées
  /// (elles redeviennent des conversations normales).
  static Future<void> deleteProjet(Projet p) async {
    final f = File('${_root.path}/projets/${p.id}.json');
    if (await f.exists()) await f.delete();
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

  // ---- Fichiers joints ----

  /// Copie un fichier choisi (dans le cache) vers le dossier de l'appli, pour le garder.
  static Future<Fichier> keepFichier(Fichier f) async {
    if (f.path.startsWith('${_root.path}/fichiers/')) return f; // déjà rangé
    final propre = f.nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final dest = '${_root.path}/fichiers/${newId()}_$propre';
    await File(f.path).copy(dest);
    return Fichier(path: dest, nom: f.nom, mime: f.mime, taille: await File(dest).length());
  }

  static Future<void> supprimerFichier(Fichier f) async {
    final x = File(f.path);
    if (await x.exists()) await x.delete();
  }

  /// Copie une photo prise dans le dossier de l'appli et renvoie son chemin.
  static Future<String> keepPhoto(String path) async {
    final dest = '$photosDir/${newId()}.jpg';
    await File(path).copy(dest);
    return dest;
  }
}
