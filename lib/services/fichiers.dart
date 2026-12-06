import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'medias.dart';
import 'store.dart';

/// Choix de fichiers et conversion en « blocs » pour l'API Claude.
///
/// Claude sait lire directement :
/// - les PDF (texte ET images des pages : schémas, tableaux, cartes) ;
/// - les images (JPEG, PNG, GIF, WebP) ;
/// - le texte brut (.txt, .md, .csv…).
/// Les autres formats (Word, PowerPoint…) ne passent pas : il faut les exporter en PDF.
class Fichiers {
  // Limites de l'API (avec un peu de marge).
  static const _maxPdf = 30 * 1024 * 1024; // 32 Mo par requête
  static const _maxImage = 5 * 1024 * 1024; // 5 Mo par image
  static const _maxTexte = 2 * 1024 * 1024;

  /// Type d'un fichier d'après son extension.
  static String typeDe(String nom) {
    final ext = nom.contains('.') ? nom.split('.').last.toLowerCase() : '';
    return switch (ext) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'json' => 'application/json',
      'txt' || 'md' || 'csv' || 'html' || 'xml' || 'py' || 'js' || 'dart' || 'tex' || 'srt' => 'text/plain',
      _ => 'application/octet-stream',
    };
  }

  /// Ouvre le sélecteur de fichiers (téléphone ou navigateur, paquet file_picker).
  /// Les fichiers que Claude sait lire sont enregistrés comme médias et renvoyés ;
  /// pour les autres, [onSouci] reçoit un message à afficher.
  static Future<List<Fichier>> choisir({void Function(String)? onSouci}) async {
    // file_picker 12 : renvoie directement la liste (vide si annulé), plusieurs fichiers possibles.
    final res = await FilePicker.pickFiles();
    final ok = <Fichier>[];
    for (final pf in res) {
      final Uint8List octets;
      try {
        octets = await pf.readAsBytes();
      } catch (_) {
        onSouci?.call('Impossible de lire « ${pf.name} ».');
        continue;
      }
      // Fichier provisoire (sans référence) juste pour vérifier type et taille.
      final essai = Fichier(path: '', nom: pf.name, mime: typeDe(pf.name), taille: octets.length);
      final souci = probleme(essai);
      if (souci != null) {
        onSouci?.call(souci);
        continue;
      }
      final ref = await Medias.ajouter(octets, mime: essai.mime);
      ok.add(Fichier(path: ref, nom: pf.name, mime: essai.mime, taille: octets.length));
    }
    return ok;
  }

  /// Une photo (référence « m:… ») vue comme un fichier, pour les projets.
  static Future<Fichier> depuisPhoto(String ref, int numero) async =>
      Fichier(path: ref, nom: 'Photo $numero.jpg', mime: 'image/jpeg', taille: (await Medias.lire(ref))?.length ?? 0);

  /// Pourquoi ce fichier ne peut pas être envoyé (null s'il est accepté).
  static String? probleme(Fichier f) {
    if (f.estPdf) return f.taille > _maxPdf ? '« ${f.nom} » est trop gros (30 Mo maximum).' : null;
    if (f.estImage) {
      if (!_typeImage(f).startsWith('image/')) return 'Je ne sais pas lire ce format d\'image.';
      return f.taille > _maxImage ? '« ${f.nom} » est trop lourde : ajoute-la plutôt avec « Photos ».' : null;
    }
    if (f.estTexte) return f.taille > _maxTexte ? '« ${f.nom} » est trop long.' : null;
    return 'Je ne sais pas lire « ${f.nom} ». Envoie un PDF, une image ou un texte '
        '(pour un Word ou un PowerPoint, enregistre-le d\'abord en PDF).';
  }

  /// Type d'image accepté par l'API, déduit du type ou de l'extension.
  static String _typeImage(Fichier f) {
    const ok = ['image/jpeg', 'image/png', 'image/gif', 'image/webp'];
    if (ok.contains(f.mime)) return f.mime;
    final ext = f.nom.split('.').last.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => '',
    };
  }

  /// Le bloc à envoyer à Claude pour ce fichier (null si illisible ou disparu).
  static Future<Map<String, dynamic>?> bloc(Fichier f) async {
    final octets = await Medias.lire(f.path);
    if (octets == null) return null;
    if (f.estPdf) {
      return {
        'type': 'document',
        'source': {'type': 'base64', 'media_type': 'application/pdf', 'data': base64Encode(octets)},
        'title': f.nom,
      };
    }
    if (f.estImage) {
      final type = _typeImage(f);
      if (type.isEmpty) return null;
      return {
        'type': 'image',
        'source': {'type': 'base64', 'media_type': type, 'data': base64Encode(octets)},
      };
    }
    if (f.estTexte) {
      // allowMalformed : un fichier mal encodé passe quand même (avec quelques �).
      final texte = utf8.decode(octets, allowMalformed: true);
      if (texte.trim().isEmpty) return null;
      return {
        'type': 'document',
        'source': {'type': 'text', 'media_type': 'text/plain', 'data': texte},
        'title': f.nom,
      };
    }
    return null;
  }
}
