import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';

import '../services/medias.dart';
import '../services/plateforme/stockage.dart';

import '../services/store.dart';
import '../theme/sv_theme.dart';

/// Icône selon le type de fichier.
IconData iconeFichier(Fichier f) {
  if (f.estPdf) return Icons.picture_as_pdf_outlined;
  if (f.estImage) return Icons.image_outlined;
  return Icons.description_outlined;
}

/// Ouvre le fichier avec une appli du téléphone (lecteur PDF…) : on le recopie
/// d'abord dans un fichier temporaire. Sur le web, rien à ouvrir pour l'instant.
Future<void> _ouvrir(BuildContext context, Fichier f) async {
  final octets = await Medias.lire(f.path);
  if (octets == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('« ${f.nom} » est introuvable.')));
    }
    return;
  }
  final chemin = await stockage.fichierTemporaire(f.nom, octets);
  if (chemin != null) await OpenFilex.open(chemin);
}

/// Petite carte d'un fichier joint, comme dans la zone de saisie de Claude :
/// icône, nom, type et taille. Un appui l'ouvre avec l'appli du téléphone.
class FichierCarte extends StatelessWidget {
  final Fichier fichier;
  final VoidCallback? onRemove; // affiche une croix si fourni
  final double largeur;
  const FichierCarte({super.key, required this.fichier, this.onRemove, this.largeur = 170});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final f = fichier;
    final type = f.estPdf ? 'PDF' : (f.estImage ? 'Image' : 'Texte');
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Stack(clipBehavior: Clip.none, children: [
        Material(
          color: sv.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: sv.line)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _ouvrir(context, f),
            child: SizedBox(
              width: largeur,
              height: 64,
              child: Row(children: [
                const SizedBox(width: 10),
                Icon(iconeFichier(f), color: sv.accent, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.nom, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.2, color: sv.ink)),
                    const SizedBox(height: 2),
                    Text([type, f.tailleLisible].where((x) => x.isNotEmpty).join(' · '),
                        style: TextStyle(fontSize: 11, color: sv.inkMuted)),
                  ]),
                ),
                const SizedBox(width: 8),
              ]),
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: -8,
            right: -8,
            child: GestureDetector(
              onTap: onRemove,
              child: const CircleAvatar(
                  radius: 11, backgroundColor: Colors.black87, child: Icon(Icons.close, size: 14, color: Colors.white)),
            ),
          ),
      ]),
    );
  }
}
