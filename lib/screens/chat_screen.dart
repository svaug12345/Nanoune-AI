import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/chat_controller.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/matrix.dart';
import '../widgets/photo_picker.dart';
import 'brevet_screen.dart';
import 'reviser_screen.dart';
import 'voice_screen.dart';

/// L'écran principal, sur le modèle de l'appli Claude.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ctrl = ChatController.instance;
  final input = TextEditingController();
  final scroll = ScrollController();
  final focus = FocusNode();
  final photos = <String>[];

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_changed);
    Settings.instance.addListener(_refresh);
    input.addListener(_refresh);
  }

  @override
  void dispose() {
    ctrl.removeListener(_changed);
    Settings.instance.removeListener(_refresh);
    input.dispose();
    focus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (ctrl.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ ${ctrl.error}')));
      ctrl.error = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = input.text;
    final ph = List.of(photos);
    if (text.trim().isEmpty && ph.isEmpty) return;
    input.clear();
    setState(photos.clear);
    await ctrl.envoyer(text, photos: ph);
  }

  Future<void> _photo() async {
    final p = await pickPhotos(context);
    if (p.isNotEmpty) setState(() => photos.addAll(p));
  }

  void _voice() => Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceScreen(cours: ctrl.cours),
      ));

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  void _choisirModele() {
    final sv = context.sv;
    showModalBottomSheet(
      context: context,
      backgroundColor: sv.surfaceRaised,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Text('Modèle', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final e in Settings.modeles.entries)
            ListTile(
              title: Text('Claude ${e.value.$1}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(e.value.$2),
              trailing: Settings.instance.model == e.key ? Icon(Icons.check, color: sv.accent) : null,
              onTap: () {
                Settings.instance.setModel(e.key);
                Navigator.of(context).pop();
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final msgs = ctrl.conv?.messages.where((m) => m.role != 'system').toList() ?? [];
    final vide = msgs.isEmpty && !ctrl.busy;
    final modele = Settings.modeles[Settings.instance.model]?.$1 ?? Settings.instance.model;

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (c) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(c).openDrawer()),
        ),
        centerTitle: true,
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: _choisirModele,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(vide ? 'Nanoune AI' : (ctrl.conv?.titre ?? 'Nanoune AI'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text(modele, style: GoogleFonts.jetBrainsMono(fontSize: 12, color: sv.accent)),
              Icon(Icons.expand_more, size: 18, color: sv.inkMuted),
            ]),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Nouvelle conversation',
            icon: const Icon(Icons.edit_square),
            onPressed: ctrl.busy ? null : () => ctrl.nouvelle(),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: vide
              ? _Accueil(prenom: Settings.instance.prenom, avecCours: ctrl.cours.isNotEmpty)
              : ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    for (var i = 0; i < msgs.length; i++)
                      msgs[i].role == 'user'
                          ? _MessageUser(text: msgs[i].displayText, images: msgs[i].images)
                          : _MessageIA(
                              text: msgs[i].displayText,
                              dernier: i == msgs.length - 1 && !ctrl.busy,
                              onRetry: ctrl.relancer,
                            ),
                    if (ctrl.busy) _MessageIA(text: ctrl.streaming, enCours: true),
                  ],
                ),
        ),
        if (vide)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _Suggestion('📸', 'Photo d\'un exercice', _photo),
                _Suggestion('🎓', 'Sujet de brevet', () => _push(const BrevetScreen())),
                _Suggestion('🎤', 'Oral du brevet', () => _push(const BrevetScreen(onglet: 1))),
                _Suggestion('🧠', 'Réviser un cours', () => _push(const ReviserScreen())),
                _Suggestion('💡', 'Explique-moi…', () {
                  input.text = 'Explique-moi ';
                  focus.requestFocus();
                }),
              ],
            ),
          ),
        _Composer(
          input: input,
          focus: focus,
          photos: photos,
          cours: ctrl.cours.map((c) => c.titre).toList(),
          busy: ctrl.busy,
          onPhoto: _photo,
          onRemovePhoto: (p) => setState(() => photos.remove(p)),
          onSend: _send,
          onVoice: _voice,
        ),
      ]),
    );
  }
}

String _salut() {
  final h = DateTime.now().hour;
  if (h < 5) return 'Encore debout';
  if (h < 12) return 'Bonjour';
  if (h < 18) return 'Bon après-midi';
  return 'Bonsoir';
}

class _Accueil extends StatelessWidget {
  final String prenom;
  final bool avecCours;
  const _Accueil({required this.prenom, required this.avecCours});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Stack(children: [
      const Positioned.fill(child: MatrixRain(opacity: 0.07, fontSize: 14, speed: 6)),
      Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/logo.png', width: 56)),
            const SizedBox(height: 20),
            GlitchText(
              '${_salut()}, $prenom',
              textAlign: TextAlign.center,
              duree: const Duration(milliseconds: 1100),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: sv.ink),
            ),
            const SizedBox(height: 10),
            Text(
              avecCours ? 'Pose-moi tes questions sur ce cours.' : 'Qu\'est-ce qu\'on révise aujourd\'hui ?',
              textAlign: TextAlign.center,
              style: TextStyle(color: sv.inkMuted, fontSize: 16),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Suggestion extends StatelessWidget {
  final String emoji, label;
  final VoidCallback onTap;
  const _Suggestion(this.emoji, this.label, this.onTap);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ActionChip(
          avatar: Text(emoji),
          label: Text(label),
          onPressed: onTap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      );
}

/// Zone de saisie arrondie, avec photo, micro et envoi.
class _Composer extends StatelessWidget {
  final TextEditingController input;
  final FocusNode focus;
  final List<String> photos;
  final List<String> cours;
  final bool busy;
  final VoidCallback onPhoto, onSend, onVoice;
  final void Function(String) onRemovePhoto;
  const _Composer({
    required this.input,
    required this.focus,
    required this.photos,
    required this.cours,
    required this.busy,
    required this.onPhoto,
    required this.onRemovePhoto,
    required this.onSend,
    required this.onVoice,
  });

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final aEnvoyer = input.text.trim().isNotEmpty || photos.isNotEmpty;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: sv.surfaceRaised,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: sv.line),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (cours.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final c in cours)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: sv.tealSoft, borderRadius: BorderRadius.circular(8)),
                    child: Text('📖 $c', style: const TextStyle(fontSize: 12.5)),
                  ),
              ]),
            ),
          if (photos.isNotEmpty)
            SizedBox(
              height: 76,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                children: [for (final p in photos) PhotoThumb(path: p, onRemove: () => onRemovePhoto(p))],
              ),
            ),
          TextField(
            controller: input,
            focusNode: focus,
            minLines: 1,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16),
            decoration: const InputDecoration(
              hintText: 'Écris à Nanoune AI…',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.fromLTRB(18, 14, 18, 4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(children: [
              IconButton.outlined(
                tooltip: 'Ajouter une photo',
                onPressed: onPhoto,
                icon: const Icon(Icons.add, size: 20),
                style: IconButton.styleFrom(side: BorderSide(color: sv.line)),
              ),
              const Spacer(),
              if (busy)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: sv.accent)),
                )
              else if (aEnvoyer)
                IconButton.filled(
                  tooltip: 'Envoyer',
                  onPressed: onSend,
                  icon: const Icon(Icons.arrow_upward_rounded),
                  style: IconButton.styleFrom(backgroundColor: sv.accent, foregroundColor: sv.onTeal),
                )
              else
                IconButton.filled(
                  tooltip: 'Parler',
                  onPressed: onVoice,
                  icon: const Icon(Icons.graphic_eq),
                  style: IconButton.styleFrom(backgroundColor: sv.teal, foregroundColor: sv.onTeal),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _MessageUser extends StatelessWidget {
  final String text;
  final List<String> images;
  const _MessageUser({required this.text, this.images = const []});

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
class _MessageIA extends StatelessWidget {
  final String text;
  final bool enCours;
  final bool dernier;
  final VoidCallback? onRetry;
  const _MessageIA({required this.text, this.enCours = false, this.dernier = false, this.onRetry});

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
