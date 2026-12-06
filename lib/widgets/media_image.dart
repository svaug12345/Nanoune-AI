import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/medias.dart';

/// Affiche une photo enregistrée comme média (« m:… ») ou un ancien chemin.
/// Les octets viennent du téléphone, ou du serveur s'ils n'y sont pas encore.
class MediaImage extends StatefulWidget {
  final String reference;
  final double? width, height;
  final BoxFit fit;
  const MediaImage(this.reference, {super.key, this.width, this.height, this.fit = BoxFit.cover});

  @override
  State<MediaImage> createState() => _MediaImageState();
}

class _MediaImageState extends State<MediaImage> {
  late Future<Uint8List?> _octets = Medias.lire(widget.reference);

  @override
  void didUpdateWidget(MediaImage old) {
    super.didUpdateWidget(old);
    if (old.reference != widget.reference) _octets = Medias.lire(widget.reference);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _octets,
        builder: (context, snap) {
          final o = snap.data;
          if (o != null) return Image.memory(o, width: widget.width, height: widget.height, fit: widget.fit, gaplessPlayback: true);
          // En cours de chargement, ou introuvable : un cadre gris de la même taille.
          return Container(
            width: widget.width,
            height: widget.height ?? 120,
            color: Colors.white10,
            alignment: Alignment.center,
            child: snap.connectionState == ConnectionState.done
                ? const Icon(Icons.broken_image_outlined, color: Colors.white38)
                : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        },
      );
}
