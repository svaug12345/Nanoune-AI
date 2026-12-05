import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

final _picker = ImagePicker();

/// Demande « Appareil photo » ou « Galerie » et renvoie les chemins des photos
/// (réduites à 2000 px, JPEG 85 %, pour rester lisibles sans être trop lourdes).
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
  if (source == null) return [];
  try {
    if (source == 'camera') {
      if (!(await Permission.camera.request()).isGranted) return [];
      final x = await _picker.pickImage(source: ImageSource.camera, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
      return x == null ? [] : [x.path];
    }
    final xs = await _picker.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    return xs.map((x) => x.path).toList();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Photo impossible : $e')));
    }
    return [];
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
            child: Image.file(File(path), width: 64, height: 64, fit: BoxFit.cover),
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
