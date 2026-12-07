import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/brevet_screen.dart';
import '../screens/langues_screen.dart';
import '../screens/projets_screen.dart';
import '../screens/cours_screen.dart';
import '../screens/historique_screen.dart' show TranscriptScreen;
import '../screens/orientation_screen.dart';
import '../screens/programme_screen.dart';
import '../screens/reviser_screen.dart';
import '../screens/settings_screen.dart';
import '../services/chat_controller.dart';
import '../services/synchro.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';
import 'avec_menu.dart';
import 'conversation_menu.dart';
import 'matrix.dart';

/// Menu latéral, comme dans l'appli Claude. De haut en bas (1.8.2) :
/// - Nouvelle conversation ;
/// - FOCUS BREVET : Mes cours, Réviser, Brevet, Programme de 3e, Langues (lignes serrées) ;
/// - PROJETS : se déplie pour montrer les projets ;
/// - RÉCENTS : les conversations (épinglées en tête) ;
/// - le profil tout en bas.
/// Le menu latéral, comme dans Claude.
/// - téléphone : un tiroir qui s'ouvre avec ☰ ;
/// - ordinateur (`permanent`) : une colonne toujours visible à gauche.
class AppDrawer extends StatefulWidget {
  final bool permanent;
  const AppDrawer({super.key, this.permanent = false});

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  bool get permanent => widget.permanent;

  /// Nombre de conversations « Récents » affichées avant « Tout l'historique ».
  // 1.9.2 : seulement les 6 dernières discussions ; les autres sont sous « Tout l'historique ».
  static const _limite = 6;
  // « static » : l'historique reste déplié quand on referme et rouvre le menu.
  static bool _tout = false;
  static bool _archives = false;
  // Sections repliables (1.8.3) — par défaut : Focus brevet replié, Projets et Récents dépliés.
  static bool _focusOuvert = false;
  static bool _projetsOuverts = true;
  static bool _recentsOuverts = true;

  List<Conversation> _convs = [];
  List<Projet> _projets = [];

  @override
  void initState() {
    super.initState();
    // On recharge la liste quand une conversation change ici (Store.revision)
    // ou arrive d'un autre appareil (Synchro). Pas à chaque mot de la réponse.
    Store.revision.addListener(_charger);
    Synchro.instance.addListener(_charger);
    ChatController.instance.addListener(_selection);
    _ouverte = ChatController.instance.conv?.id;
    _charger();
  }

  @override
  void dispose() {
    Store.revision.removeListener(_charger);
    Synchro.instance.removeListener(_charger);
    ChatController.instance.removeListener(_selection);
    super.dispose();
  }

  Future<void> _charger() async {
    final l = await Store.listConversations();
    final p = await Store.listProjets();
    if (mounted) {
      setState(() {
        _convs = l;
        _projets = p;
      });
    }
  }

  /// La conversation ouverte a changé : on met à jour la ligne surlignée.
  String? _ouverte;
  void _selection() {
    final id = ChatController.instance.conv?.id;
    if (id != _ouverte && mounted) setState(() => _ouverte = id);
  }

  /// Ferme le tiroir (téléphone) ; sur ordinateur, revient à la page de discussion
  /// si une rubrique était ouverte à droite du menu (on ne les empile pas).
  void _fermer(BuildContext context) {
    final nav = Navigator.of(context);
    if (!permanent) nav.pop();
    nav.popUntil((r) => r.isFirst);
  }

  /// Ouvre une rubrique. Sur ordinateur, elle remplace la précédente à droite du
  /// menu, qui reste visible (voir avec_menu.dart).
  void _ouvrir(BuildContext context, Widget page) {
    final nav = Navigator.of(context);
    final large = ecranLarge(context);
    _fermer(context);
    nav.push(large
        ? PageRouteBuilder(
            pageBuilder: (_, _, _) => AvecMenu(child: page),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          )
        : MaterialPageRoute(builder: (_) => page));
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
          const SizedBox(height: 4),
          // Tout le reste défile ensemble : focus brevet, projets, récents.
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              _titreRepliable(context, 'Focus brevet', _focusOuvert, () => setState(() => _focusOuvert = !_focusOuvert)),
              if (_focusOuvert) ...[
                _Item(icon: Icons.menu_book_outlined, label: 'Mes cours', onTap: () => _ouvrir(context, const CoursScreen())),
                _Item(icon: Icons.psychology_outlined, label: 'Réviser', onTap: () => _ouvrir(context, const ReviserScreen())),
                _Item(icon: Icons.school_outlined, label: 'Brevet', onTap: () => _ouvrir(context, const BrevetScreen())),
                _Item(icon: Icons.map_outlined, label: 'Programme de 3e', onTap: () => _ouvrir(context, const ProgrammeScreen())),
                _Item(icon: Icons.translate, label: 'Langues', onTap: () => _ouvrir(context, const LanguesScreen())),
              ],
              // 1.9.0 : Orientation, hors de « Focus brevet » pour rester visible même section repliée.
              _Item(icon: Icons.explore_outlined, label: 'Orientation', badge: 'NOUVEAU', onTap: () => _ouvrir(context, const OrientationScreen())),
              ..._sectionProjets(context),
              ..._listeConversations(context),
            ]),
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

  /// Les conversations : épinglées, récentes, puis (une fois l'historique déplié)
  /// toutes les autres et les archivées. « Tout l'historique » déplie la liste
  /// sur place, sans ouvrir de nouvelle page.
  List<Widget> _listeConversations(BuildContext context) {
    final sv = context.sv;
    final actives = _convs.where((c) => !c.archive).toList();
    final epinglees = actives.where((c) => c.epingle).toList();
    final recents = actives.where((c) => !c.epingle).toList();
    final archivees = _convs.where((c) => c.archive).toList();
    final visibles = _tout ? recents : recents.take(_limite).toList();
    final aDeplier = recents.length > _limite || archivees.isNotEmpty;

    Widget titre(String t) => _titre(context, t);
    Widget lien(String t, VoidCallback onTap) => ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text(t, style: TextStyle(color: sv.accent, fontSize: 13)),
          onTap: onTap,
        );

    if (_convs.isEmpty) {
      return [
        titre('Récents'),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text('Tes conversations apparaîtront ici.', style: TextStyle(color: sv.inkMuted)),
        ),
      ];
    }
    return [
      if (epinglees.isNotEmpty) ...[
        titre('Épinglées'),
        for (final c in epinglees) _LigneConv(key: ValueKey(c.id), conv: c, ouverte: c.id == _ouverte, onOuvrir: () => _ouvrirConv(c)),
      ],
      _titreRepliable(context, 'Récents', _recentsOuverts, () => setState(() => _recentsOuverts = !_recentsOuverts)),
      if (_recentsOuverts)
      for (final c in visibles) _LigneConv(key: ValueKey(c.id), conv: c, ouverte: c.id == _ouverte, onOuvrir: () => _ouvrirConv(c)),
      if (_recentsOuverts && aDeplier)
        lien(_tout ? 'Réduire ↑' : 'Tout l\'historique (${recents.length + archivees.length}) ↓',
            () => setState(() => _tout = !_tout)),
      if (_recentsOuverts && _tout && archivees.isNotEmpty) ...[
        lien('${_archives ? '▾' : '▸'} Archivées (${archivees.length})', () => setState(() => _archives = !_archives)),
        if (_archives)
          for (final c in archivees)
            _LigneConv(key: ValueKey(c.id), conv: c, ouverte: c.id == _ouverte, onOuvrir: () => _ouvrirConv(c), discrete: true),
      ],
      const SizedBox(height: 8),
    ];
  }

  /// Titre de section (petites lettres grises), ex. « Focus brevet », « Récents ».
  Widget _titre(BuildContext context, String t, {Widget? fin}) => Padding(
        // 1.9.0 : titres de section plus gros, en gras et en couleur pleine, pour
        // bien les distinguer du contenu (qui, lui, est un peu plus petit).
        padding: const EdgeInsets.fromLTRB(20, 22, 12, 4),
        child: Row(children: [
          Expanded(
              child: Text(t,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.sv.ink, letterSpacing: 0.2))),
          if (fin != null) fin,
        ]),
      );

  /// Titre de section qu'on touche pour replier / déplier (chevron à droite).
  Widget _titreRepliable(BuildContext context, String t, bool ouvert, VoidCallback onTap) => Semantics(
        button: true,
        label: t,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: _titre(context, t,
              fin: Icon(ouvert ? Icons.expand_less : Icons.expand_more, size: 20, color: context.sv.inkMuted)),
        ),
      );

  /// Section « Projets » : un titre qui se déplie (▸ / ▾) pour montrer les projets.
  /// Toucher un projet l'ouvre ; « Tous les projets » mène à la page de gestion.
  List<Widget> _sectionProjets(BuildContext context) {
    final sv = context.sv;
    return [
      _titreRepliable(context, 'Projets${_projets.isEmpty ? '' : ' (${_projets.length})'}', _projetsOuverts,
          () => setState(() => _projetsOuverts = !_projetsOuverts)),
      if (_projetsOuverts) ...[
        for (final p in _projets)
          _Item(
            icon: Icons.folder_outlined,
            label: p.nom,
            leger: true,
            onTap: () => _ouvrir(context, ProjetScreen(projet: p)),
          ),
        _Item(
          icon: _projets.isEmpty ? Icons.create_new_folder_outlined : Icons.folder_copy_outlined,
          label: _projets.isEmpty ? 'Créer un projet' : 'Tous les projets',
          leger: true,
          couleur: sv.accent,
          onTap: () => _ouvrir(context, const ProjetsScreen()),
        ),
      ],
    ];
  }

  Future<void> _ouvrirConv(Conversation c) async {
    final nav = Navigator.of(context);
    _fermer(context);
    if (c.vocal) {
      nav.push(MaterialPageRoute(builder: (_) => TranscriptScreen(conv: c)));
    } else {
      await ChatController.instance.ouvrir(c);
    }
  }
}

/// Une conversation dans le menu. Le bouton « ⋯ » (épingler, renommer, projet,
/// archiver, supprimer) apparaît au survol de la souris ou sur la conversation
/// ouverte ; sur téléphone, un appui long ouvre le même menu.
class _LigneConv extends StatefulWidget {
  final Conversation conv;
  final bool ouverte;
  final bool discrete; // conversation archivée : affichée en plus pâle
  final VoidCallback onOuvrir;
  const _LigneConv({super.key, required this.conv, required this.ouverte, required this.onOuvrir, this.discrete = false});

  @override
  State<_LigneConv> createState() => _LigneConvState();
}

class _LigneConvState extends State<_LigneConv> {
  bool _survol = false;
  // 1.8.1 — CORRECTIF : quand le menu « ⋯ » s'ouvre, la souris quitte la ligne
  // (elle passe sur le menu). Avant, le bouton « ⋯ » disparaissait alors… et un
  // bouton qui n'existe plus ne reçoit pas le choix fait dans le menu : les actions
  // ne faisaient rien. On garde donc le bouton tant que son menu est ouvert.
  bool _menuOuvert = false;

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final c = widget.conv;
    // 1.9.2 — lignes ALIGNÉES et SERRÉES (demande de Sébastien) :
    // - plus d'icône ni d'emoji DEVANT le titre (ils décalaient le texte d'une ligne à l'autre) ;
    // - un petit pictogramme discret À DROITE pour une conversation vocale ou rangée dans un projet ;
    // - ligne dessinée à la main (InkWell + Padding) au lieu d'un ListTile, pour régler la hauteur.
    final montrerMenu = _survol || widget.ouverte || _menuOuvert;
    final repere = c.vocal
        ? Icons.graphic_eq
        : (c.projetId != null ? Icons.folder_outlined : null);
    return MouseRegion(
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: Material(
        color: widget.ouverte ? sv.tealSoft.withValues(alpha: 0.5) : Colors.transparent,
        child: InkWell(
          onTap: widget.onOuvrir,
          onLongPress: () => menuConvEnFeuille(context, c),
          child: Padding(
            padding: EdgeInsets.only(left: 20, right: montrerMenu ? 4 : 16),
            child: Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(sansEmojiDevant(c.titre),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          color: widget.discrete ? sv.inkMuted : sv.ink.withValues(alpha: widget.ouverte ? 1 : 0.82))),
                ),
              ),
              if (montrerMenu)
                SizedBox(
                  width: 32,
                  height: 30,
                  child: PopupMenuButton<ActionConv>(
                    tooltip: 'Options',
                    icon: Icon(Icons.more_horiz, size: 18, color: sv.inkMuted),
                    padding: EdgeInsets.zero,
                    color: sv.surfaceRaised,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: sv.line)),
                    itemBuilder: (m) => entreesMenuConv(m, c),
                    onOpened: () => setState(() => _menuOuvert = true),
                    onCanceled: () => setState(() => _menuOuvert = false),
                    onSelected: (a) {
                      setState(() => _menuOuvert = false);
                      faireActionConv(context, c, a);
                    },
                  ),
                )
              else if (repere != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(repere, size: 14, color: sv.inkMuted.withValues(alpha: 0.7)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Retire les emojis et symboles placés au début d'un titre (« 🧭 Penser à la suite »
/// → « Penser à la suite ») pour que tous les titres commencent au même endroit.
/// \p{L} = une lettre, \p{N} = un chiffre (dans n'importe quelle langue) ;
/// on garde aussi les guillemets et parenthèses d'ouverture.
String sansEmojiDevant(String t) {
  final r = t.replaceFirst(RegExp(r'^[^\p{L}\p{N}«"(¿¡]+', unicode: true), '');
  return r.isEmpty ? t : r; // un titre fait seulement d'emojis reste tel quel
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? badge;
  final VoidCallback onTap;
  final bool leger; // texte normal (projets) plutôt que gras (rubriques)
  final Color? couleur;
  const _Item({required this.icon, required this.label, required this.onTap, this.badge, this.leger = false, this.couleur});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    // 1.8.2 : lignes plus serrées (dense + compact, icône et texte un peu plus petits).
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -3),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, color: couleur ?? sv.ink, size: leger ? 18 : 20),
      minLeadingWidth: 20,
      horizontalTitleGap: 12,
      title: Row(children: [
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: leger ? 13 : 14, fontWeight: leger ? FontWeight.w400 : FontWeight.w600, color: couleur ?? (leger ? sv.ink.withValues(alpha: 0.82) : null))),
        ),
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
