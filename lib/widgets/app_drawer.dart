import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/brevet_screen.dart';
import '../screens/langues_screen.dart';
import '../screens/projets_screen.dart';
import '../screens/cours_screen.dart';
import '../screens/historique_screen.dart';
import '../screens/reviser_screen.dart';
import '../screens/settings_screen.dart';
import '../services/chat_controller.dart';
import '../services/synchro.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';
import 'matrix.dart';

/// Menu latéral, comme dans l'appli Claude : nouvelle conversation,
/// rubriques, conversations récentes, profil en bas.
/// Le menu latéral, comme dans Claude.
/// - téléphone : un tiroir qui s'ouvre avec ☰ ;
/// - ordinateur (`permanent`) : une colonne toujours visible à gauche.
class AppDrawer extends StatelessWidget {
  final bool permanent;
  const AppDrawer({super.key, this.permanent = false});

  /// Ferme le tiroir (rien à fermer quand le menu est permanent).
  void _fermer(BuildContext context) {
    if (!permanent) Navigator.of(context).pop();
  }

  void _ouvrir(BuildContext context, Widget page) {
    _fermer(context);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final s = Settings.instance;
    final ctrl = ChatController.instance;
    final contenu = SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/logo.png', width: 30)),
              const SizedBox(width: 10),
              GlitchText('Nanoune AI',
                  style: GoogleFonts.jetBrainsMono(fontSize: 18, fontWeight: FontWeight.w800, color: sv.ink)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: sv.tealSoft, foregroundColor: sv.ink, alignment: Alignment.centerLeft),
              onPressed: () {
                ctrl.nouvelle();
                _fermer(context);
              },
              icon: const Icon(Icons.edit_square, size: 20),
              label: const Text('NOUVELLE CONVERSATION'),
            ),
          ),
          const SizedBox(height: 8),
          _Item(icon: Icons.folder_outlined, label: 'Projets', badge: 'NOUVEAU', onTap: () => _ouvrir(context, const ProjetsScreen())),
          _Item(icon: Icons.menu_book_outlined, label: 'Mes cours', onTap: () => _ouvrir(context, const CoursScreen())),
          _Item(icon: Icons.psychology_outlined, label: 'Réviser', onTap: () => _ouvrir(context, const ReviserScreen())),
          _Item(icon: Icons.school_outlined, label: 'Brevet', onTap: () => _ouvrir(context, const BrevetScreen())),
          _Item(icon: Icons.translate, label: 'Langues', onTap: () => _ouvrir(context, const LanguesScreen())),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('Récents', style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            // Se reconstruit quand la synchro apporte des nouveautés.
            child: ListenableBuilder(
              listenable: Synchro.instance,
              builder: (context, _) => FutureBuilder<List<Conversation>>(
              future: Store.listConversations(),
              builder: (context, snap) {
                final convs = snap.data ?? [];
                if (convs.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Tes conversations apparaîtront ici.', style: TextStyle(color: sv.inkMuted)),
                  );
                }
                return ListView(padding: EdgeInsets.zero, children: [
                  for (final c in convs.take(40))
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      selected: ctrl.conv?.id == c.id,
                      selectedTileColor: sv.tealSoft.withValues(alpha: 0.5),
                      selectedColor: sv.ink,
                      leading: c.vocal
                          ? Icon(Icons.graphic_eq, size: 18, color: sv.accent)
                          : (c.projetId != null ? Icon(Icons.folder_outlined, size: 18, color: sv.inkMuted) : null),
                      minLeadingWidth: 18,
                      title: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                      onTap: () async {
                        _fermer(context);
                        if (c.vocal) {
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => TranscriptScreen(conv: c)));
                        } else {
                          await ctrl.ouvrir(c);
                        }
                      },
                    ),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    title: Text('Tout l\'historique →', style: TextStyle(color: sv.accent, fontSize: 14)),
                    onTap: () => _ouvrir(context, const HistoriqueScreen()),
                  ),
                ]);
              },
            ),
            ),
          ),
          Divider(color: sv.line),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: sv.teal,
              foregroundColor: sv.onTeal,
              child: Text(s.prenom.isEmpty ? '?' : s.prenom[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            title: Text(s.prenom, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: s.profil.isEmpty ? null : Text(s.profil, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.settings_outlined),
            onTap: () => _ouvrir(context, const SettingsScreen()),
          ),
        ]),
    );
    if (permanent) {
      // Material : nécessaire aux ListTile (effet d'appui) hors d'un Drawer.
      return Material(
        color: sv.surfaceRaised,
        child: Container(
          width: 280,
          decoration: BoxDecoration(border: Border(right: BorderSide(color: sv.line))),
          child: contenu,
        ),
      );
    }
    return Drawer(backgroundColor: sv.surfaceRaised, shape: const RoundedRectangleBorder(), child: contenu);
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? badge;
  final VoidCallback onTap;
  const _Item({required this.icon, required this.label, required this.onTap, this.badge});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: sv.ink),
      minLeadingWidth: 24,
      title: Row(children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (badge != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: sv.accent.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
            child: Text(badge!, style: GoogleFonts.jetBrainsMono(fontSize: 10, fontWeight: FontWeight.w700, color: sv.accent)),
          ),
        ],
      ]),
      onTap: onTap,
    );
  }
}
