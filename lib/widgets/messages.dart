
import 'dart:async';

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
  // Réflexion (1.8.0) :
  final String reflexion; // texte de réflexion (pendant ou après la réponse)
  final int? secondes; // durée totale, pour une réponse terminée
  final String etape; // pendant la réponse : 'envoi', 'recu', 'reflexion', 'outil', 'ecriture'
  final DateTime? debut; // pendant la réponse : heure d'envoi de la question
  const MessageIA({
    super.key,
    required this.text,
    this.enCours = false,
    this.dernier = false,
    this.onRetry,
    this.reflexion = '',
    this.secondes,
    this.etape = '',
    this.debut,
  });

  Widget _markdown(BuildContext context, String texte) {
    final sv = context.sv;
    final mono = GoogleFonts.jetBrainsMono(fontSize: 13.5, color: sv.ink);
    return MarkdownBody(
      data: texte,
      // 1.8.3 : PAS sélectionnable bloc par bloc. C'est la SelectionArea de la
      // conversation qui gère la sélection : on peut ainsi sélectionner et copier
      // plusieurs paragraphes d'un coup (avant, une seule ligne à la fois).
      selectable: false,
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
          // Pas encore de texte : on montre ce qui se passe (étape, chrono, réflexion).
          if (enCours && text.isEmpty)
            EnReflexion(etape: etape, debut: debut, reflexion: reflexion)
          else ...[
            // La réflexion, repliée au-dessus de la réponse (comme « Thought for 12s » dans Claude).
            if (reflexion.isNotEmpty || (secondes != null && secondes! >= 5))
              _ReflexionRepliee(texte: reflexion, secondes: enCours ? null : secondes),
            for (final m in _morceaux(text, enCours))
              m.svg != null
                  ? Dessin(svg: m.svg!)
                  : m.enCours
                      ? const _DessinEnCours()
                      : _markdown(context, m.texte!),
          ],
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


/// Ce qu'on voit pendant que l'IA prépare sa réponse, avant le premier mot.
/// Objectif : montrer discrètement que ça avance, pour qu'on ne croie pas l'appli plantée.
/// - l'étape en cours (question envoyée, reçue, réflexion, recherche…) ;
/// - un petit chrono qui tourne ;
/// - la dernière phrase de la réflexion, si l'API l'envoie (touche pour tout lire) ;
/// - un mot rassurant si ça dure.
class EnReflexion extends StatefulWidget {
  final String etape;
  final DateTime? debut;
  final String reflexion;
  const EnReflexion({super.key, required this.etape, this.debut, this.reflexion = ''});

  @override
  State<EnReflexion> createState() => _EnReflexionState();
}

class _EnReflexionState extends State<EnReflexion> {
  Timer? _tic;
  bool _ouvert = false;

  @override
  void initState() {
    super.initState();
    // Le chrono se met à jour toutes les secondes (rien d'autre n'est recalculé).
    _tic = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tic?.cancel();
    super.dispose();
  }

  String get _libelle => switch (widget.etape) {
        'envoi' => 'J\'envoie ta question…',
        'recu' => 'Question reçue, je m\'y mets…',
        'reflexion' => 'Je réfléchis…',
        'outil' => 'Je cherche…',
        'ecriture' => 'J\'écris…',
        _ => 'Réflexion…',
      };

  /// La fin de la réflexion : la dernière phrase (ou les ~160 derniers caractères).
  String get _apercu {
    final t = widget.reflexion.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.length <= 160) return t;
    final fin = t.substring(t.length - 160);
    final point = fin.indexOf(RegExp(r'[.!?…] '));
    return '…${point >= 0 && point < 120 ? fin.substring(point + 2) : fin}';
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final s = widget.debut == null ? 0 : DateTime.now().difference(widget.debut!).inSeconds;
    final petit = TextStyle(fontSize: 13, color: sv.inkMuted, height: 1.35);
    // Mot rassurant si ça dure (seulement tant qu'aucun texte n'est arrivé).
    final String? rassure = s >= 90
        ? 'Toujours en route : la réponse arrive, ne quitte pas 🙂'
        : s >= 25
            ? 'Question costaude : je prends le temps de bien faire 🧠'
            : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/logo.png', width: 22)),
        const SizedBox(width: 10),
        GlitchText(_libelle, style: GoogleFonts.jetBrainsMono(fontSize: 14, color: sv.accent)),
        // Le chrono n'apparaît qu'au bout de 3 s (avant, c'est juste « rapide »).
        if (s >= 3) Text('  ·  $s s', style: GoogleFonts.jetBrainsMono(fontSize: 12.5, color: sv.inkMuted)),
      ]),
      if (widget.reflexion.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 32, top: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _ouvert = !_ouvert),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: _ouvert
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: SingleChildScrollView(
                        reverse: true, // on reste sur la fin, qui s'écrit
                        child: Text(widget.reflexion.trim(), style: petit.copyWith(fontStyle: FontStyle.italic)),
                      ),
                    )
                  : Text(_apercu, maxLines: 2, overflow: TextOverflow.ellipsis, style: petit.copyWith(fontStyle: FontStyle.italic)),
            ),
          ),
        ),
      if (rassure != null)
        Padding(padding: const EdgeInsets.only(left: 32, top: 6), child: Text(rassure, style: petit)),
    ]);
  }
}

/// Réflexion repliée au-dessus d'une réponse : « 💭 Réflexion · 12 s ▸ ».
/// Touche pour la déplier (s'il y a un texte de réflexion à montrer).
class _ReflexionRepliee extends StatefulWidget {
  final String texte;
  final int? secondes;
  const _ReflexionRepliee({required this.texte, this.secondes});

  @override
  State<_ReflexionRepliee> createState() => _ReflexionReplieeState();
}

class _ReflexionReplieeState extends State<_ReflexionRepliee> {
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final aTexte = widget.texte.trim().isNotEmpty;
    final style = TextStyle(fontSize: 13, color: sv.inkMuted);
    final duree = (widget.secondes ?? 0) < 1 ? '' : ' · ${widget.secondes} s';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: aTexte ? () => setState(() => _ouvert = !_ouvert) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.psychology_outlined, size: 16, color: sv.inkMuted),
              const SizedBox(width: 6),
              Text('Réflexion$duree', style: style),
              if (aTexte) Icon(_ouvert ? Icons.expand_less : Icons.chevron_right, size: 18, color: sv.inkMuted),
            ]),
          ),
        ),
        if (_ouvert)
          Container(
            margin: const EdgeInsets.only(top: 2, bottom: 6),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: sv.line, width: 2))),
            child: Text(widget.texte.trim(), style: style.copyWith(fontStyle: FontStyle.italic, height: 1.4)),
          ),
      ]),
    );
  }
}
