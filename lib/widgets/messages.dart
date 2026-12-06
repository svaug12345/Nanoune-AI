
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/store.dart';
import '../theme/sv_theme.dart';
import 'fichier_carte.dart';
import 'media_image.dart';
import 'matrix.dart';

/// Les messages de conversation, partagés entre l'écrit et l'oral.
class MessageUser extends StatelessWidget {
  final String text;
  final List<String> images;
  final List<Fichier> fichiers;
  const MessageUser({super.key, required this.text, this.images = const [], this.fichiers = const []});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        margin: const EdgeInsets.only(top: 14, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(color: sv.tealSoft, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final p in images)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: MediaImage(p, height: 150),
                ),
              ),
            for (final f in fichiers) FichierCarte(fichier: f, largeur: 220),
            // Texte simple : la sélection / copie est gérée par la SelectionArea de la conversation.
            if (text.isNotEmpty) Text(text, style: TextStyle(color: sv.ink, fontSize: 16, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

/// Réponse de l'IA : pleine largeur, sans bulle, comme dans Claude.
class MessageIA extends StatelessWidget {
  final String text;
  final bool enCours;
  final bool dernier;
  final VoidCallback? onRetry;
  const MessageIA({super.key, required this.text, this.enCours = false, this.dernier = false, this.onRetry});

  Widget _markdown(BuildContext context, String texte) {
    final sv = context.sv;
    final mono = GoogleFonts.jetBrainsMono(fontSize: 13.5, color: sv.ink);
    return MarkdownBody(
      data: texte,
      selectable: true,
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(fontSize: 16, height: 1.55, color: sv.ink),
        listBullet: TextStyle(fontSize: 16, color: sv.ink),
        h1: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: sv.ink),
        h2: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: sv.ink),
        h3: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: sv.ink),
        strong: TextStyle(fontWeight: FontWeight.w800, color: sv.ink),
        code: mono.copyWith(backgroundColor: sv.surfaceRaised),
        codeblockDecoration: BoxDecoration(
          color: sv.surfaceRaised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sv.line),
        ),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: sv.accent, width: 3)),
        ),
        blockquotePadding: const EdgeInsets.only(left: 12),
        tableBorder: TableBorder.all(color: sv.line),
        tableHead: TextStyle(fontWeight: FontWeight.w700, color: sv.ink),
        tableBody: TextStyle(color: sv.ink),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: sv.line)),
        ),
        a: TextStyle(color: sv.accent),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (enCours && text.isEmpty)
            Row(
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/logo.png', width: 22)),
                const SizedBox(width: 10),
                GlitchText('Réflexion…', style: GoogleFonts.jetBrainsMono(fontSize: 14, color: sv.accent)),
              ],
            )
          else
            for (final m in _morceaux(text, enCours))
              m.svg != null
                  ? Dessin(svg: m.svg!)
                  : m.enCours
                  ? const _DessinEnCours()
                  : _markdown(context, m.texte!),
          if (enCours && text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: BlinkCursor(color: sv.accent, height: 14),
            ),
          if (!enCours)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  _Action(Icons.copy_rounded, 'Copier', () {
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('Copié'), duration: Duration(seconds: 1)));
                  }),
                  if (dernier && onRetry != null) _Action(Icons.refresh_rounded, 'Réessayer', onRetry!),
                  if (dernier) ...[
                    const Spacer(),
                    Opacity(
                      opacity: 0.8,
                      child: ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.asset('assets/logo.png', width: 20)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _Action(this.icon, this.tip, this.onTap);
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tip,
    visualDensity: VisualDensity.compact,
    iconSize: 18,
    color: context.sv.inkMuted,
    onPressed: onTap,
    icon: Icon(icon),
  );
}

/// Un morceau de réponse : du texte, un dessin SVG, ou un dessin pas encore fini d'écrire.
class _Morceau {
  final String? texte, svg;
  final bool enCours;
  const _Morceau({this.texte, this.svg, this.enCours = false});
}

final _blocSvg = RegExp(r'```[a-zA-Z]*[ \t]*\r?\n?\s*(<svg[\s\S]*?</svg>)\s*```');

List<_Morceau> _morceaux(String text, bool enCours) {
  final out = <_Morceau>[];
  var debut = 0;
  for (final m in _blocSvg.allMatches(text)) {
    final avant = text.substring(debut, m.start);
    if (avant.trim().isNotEmpty) out.add(_Morceau(texte: avant));
    out.add(_Morceau(svg: m.group(1)));
    debut = m.end;
  }
  var reste = text.substring(debut);
  // Pendant l'écriture : un dessin commencé mais pas fini.
  final ouvert = reste.indexOf(RegExp(r'```[a-zA-Z]*[ \t]*\r?\n?\s*<svg'));
  if (enCours && ouvert >= 0) {
    if (reste.substring(0, ouvert).trim().isNotEmpty) out.add(_Morceau(texte: reste.substring(0, ouvert)));
    out.add(const _Morceau(enCours: true));
    reste = '';
  }
  if (reste.trim().isNotEmpty || out.isEmpty) out.add(_Morceau(texte: reste));
  return out;
}

class _DessinEnCours extends StatelessWidget {
  const _DessinEnCours();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(Icons.brush_outlined, color: context.sv.accent, size: 20),
        const SizedBox(width: 8),
        GlitchText('Je dessine…', style: GoogleFonts.jetBrainsMono(fontSize: 14, color: context.sv.accent)),
      ],
    ),
  );
}

/// Un schéma dessiné par Claude ; touche-le pour l'agrandir.
class Dessin extends StatelessWidget {
  final String svg;
  const Dessin({super.key, required this.svg});

  Widget _image({double? largeur}) => SvgPicture.string(
    svg,
    width: largeur,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => const Padding(
      padding: EdgeInsets.all(16),
      child: Text(
        'Ce dessin n\'a pas pu s\'afficher. Demande-moi de le refaire plus simplement.',
        style: TextStyle(color: Colors.black87),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(title: const Text('Schéma')),
            body: InteractiveViewer(
              maxScale: 6,
              child: Center(
                child: Padding(padding: const EdgeInsets.all(8), child: _image()),
              ),
            ),
          ),
        ),
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Stack(
          children: [
            _image(),
            const Positioned(right: 0, bottom: 0, child: Icon(Icons.zoom_out_map, size: 18, color: Colors.black38)),
          ],
        ),
      ),
    ),
  );
}
