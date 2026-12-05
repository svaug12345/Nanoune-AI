import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/sv_theme.dart';
import 'matrix.dart';

/// Les messages de conversation, partagés entre l'écrit et l'oral.
class MessageUser extends StatelessWidget {
  final String text;
  final List<String> images;
  const MessageUser({super.key, required this.text, this.images = const []});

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
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final p in images)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(p), height: 150, fit: BoxFit.cover)),
            ),
          if (text.isNotEmpty) SelectableText(text, style: TextStyle(color: sv.ink, fontSize: 16, height: 1.4)),
        ]),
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

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final mono = GoogleFonts.jetBrainsMono(fontSize: 13.5, color: sv.ink);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (enCours && text.isEmpty)
          Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.asset('assets/logo.png', width: 22)),
            const SizedBox(width: 10),
            GlitchText('Réflexion…', style: GoogleFonts.jetBrainsMono(fontSize: 14, color: sv.accent)),
          ])
        else
          MarkdownBody(
            data: text,
            selectable: true,
            styleSheet: MarkdownStyleSheet(
              p: TextStyle(fontSize: 16, height: 1.55, color: sv.ink),
              listBullet: TextStyle(fontSize: 16, color: sv.ink),
              h1: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: sv.ink),
              h2: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: sv.ink),
              h3: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: sv.ink),
              strong: TextStyle(fontWeight: FontWeight.w800, color: sv.ink),
              code: mono.copyWith(backgroundColor: sv.surfaceRaised),
              codeblockDecoration: BoxDecoration(color: sv.surfaceRaised, borderRadius: BorderRadius.circular(10), border: Border.all(color: sv.line)),
              blockquoteDecoration: BoxDecoration(border: Border(left: BorderSide(color: sv.accent, width: 3))),
              blockquotePadding: const EdgeInsets.only(left: 12),
              tableBorder: TableBorder.all(color: sv.line),
              tableHead: TextStyle(fontWeight: FontWeight.w700, color: sv.ink),
              tableBody: TextStyle(color: sv.ink),
              horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: sv.line))),
              a: TextStyle(color: sv.accent),
            ),
          ),
        if (enCours && text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: BlinkCursor(color: sv.accent, height: 14)),
        if (!enCours)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(children: [
              _Action(Icons.copy_rounded, 'Copier', () {
                Clipboard.setData(ClipboardData(text: text));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copié'), duration: Duration(seconds: 1)));
              }),
              if (dernier && onRetry != null) _Action(Icons.refresh_rounded, 'Réessayer', onRetry!),
              if (dernier) ...[
                const Spacer(),
                Opacity(opacity: 0.8, child: ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.asset('assets/logo.png', width: 20))),
              ],
            ]),
          ),
      ]),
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
