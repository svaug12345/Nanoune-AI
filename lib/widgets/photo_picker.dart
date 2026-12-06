import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/medias.dart';
import 'media_image.dart';

final _picker = ImagePicker();

/// Demande « Appareil photo » ou « Galerie » et renvoie les références des photos
/// (« m:… », voir medias.dart), réduites à 2000 px en JPEG 85 % pour rester lisibles
/// sans être trop lourdes.
Future<List<String>> pickPhotos(BuildContext context) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera),
          title: const Text('Prendre une photo'),
          onTap: () => Navigator.pop(ctx, 'camera'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library),
          title: const Text('Choisir dans la galerie'),
          onTap: () => Navigator.pop(ctx, 'galerie'),
        ),
      ]),
    ),
  );
  if (source == null || !context.mounted) return [];
  return source == 'camera' ? prendrePhoto(context) : choisirPhotos(context);
}

/// Ouvre directement l'appareil photo (menu « + » de la conversation).
Future<List<String>> prendrePhoto(BuildContext context) async {
  try {
    // Sur le web, c'est le navigateur qui demande l'autorisation.
    if (!kIsWeb && !(await Permission.camera.request()).isGranted) return [];
    final x = await _picker.pickImage(source: ImageSource.camera, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    return x == null ? [] : [await _garder(x)];
  } catch (e) {
    _erreur(context, e);
    return [];
  }
}

/// Ouvre directement la galerie, plusieurs photos possibles.
Future<List<String>> choisirPhotos(BuildContext context) async {
  try {
    final xs = await _picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    return [for (final x in xs) await _garder(x)];
  } catch (e) {
    _erreur(context, e);
    return [];
  }
}

/// Enregistre la photo comme média (téléphone + serveur) et renvoie sa référence.
/// readAsBytes marche aussi sur le web, où il n'y a pas de vrai chemin de fichier.
Future<String> _garder(XFile x) async => Medias.ajouter(await x.readAsBytes(), mime: 'image/jpeg');

void _erreur(BuildContext context, Object e) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo impossible : $e')));
  }
}

class PhotoThumb extends StatelessWidget {
  final String path;
  final VoidCallback? onRemove;
  const PhotoThumb({super.key, required this.path, this.onRemove});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(4),
        child: Stack(clipBehavior: Clip.none, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: MediaImage(path, width: 64, height: 64),
          ),
          if (onRemove != null)
            Positioned(
              top: -8,
              right: -8,
              child: GestureDetector(
                onTap: onRemove,
                child: const CircleAvatar(radius: 11, backgroundColor: Colors.black87, child: Icon(Icons.close, size: 14, color: Colors.white)),
              ),
            ),
        ]),
      );
}
