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

/// Un message tel qu'on le garde sur le téléphone.
/// - user      : text + images (chemins de fichiers)
/// - assistant : content = blocs renvoyés par l'API, rejoués tels quels
/// - system    : consigne ajoutée en cours de conversation
class Msg {
  final String role;
  final String text;
  final List<String> images;
  final List<dynamic>? content;

  Msg({required this.role, this.text = '', this.images = const [], this.content});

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
        if (content != null) 'content': content,
      };

  factory Msg.fromJson(Map<String, dynamic> j) => Msg(
        role: j['role'],
        text: j['text'] ?? '',
        images: List<String>.from(j['images'] ?? const []),
        content: j['content'] as List<dynamic>?,
      );
}

class Conversation {
  final String id;
  final DateTime date;
  DateTime maj;
  String titre;
  final List<String> coursIds;
  final bool vocal; // conversation faite avec l'agent vocal (lecture seule)
  final List<Msg> messages;

  Conversation({
    required this.id,
    required this.date,
    required this.maj,
    required this.titre,
    required this.coursIds,
    this.vocal = false,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'maj': maj.toIso8601String(),
        'titre': titre,
        'coursIds': coursIds,
        'vocal': vocal,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
        id: j['id'],
        date: DateTime.parse(j['date']),
        maj: DateTime.parse(j['maj'] ?? j['date']),
        titre: j['titre'] ?? '',
        coursIds: List<String>.from(j['coursIds'] ?? const []),
        vocal: j['vocal'] ?? false,
        messages: (j['messages'] as List).map((m) => Msg.fromJson(m)).toList(),
      );
}

/// Stockage local (dossier privé de l'appli).
class Store {
  static late Directory _root;

  static Future<void> init() async {
    _root = await getApplicationDocumentsDirectory();
    for (final d in ['cours', 'conversations', 'photos']) {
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

  /// Copie une photo prise dans le dossier de l'appli et renvoie son chemin.
  static Future<String> keepPhoto(String path) async {
    final dest = '$photosDir/${newId()}.jpg';
    await File(path).copy(dest);
    return dest;
  }
}
