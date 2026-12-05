import 'package:flutter/material.dart';

import '../services/chat_controller.dart';
import '../services/mise_a_jour.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/matrix.dart';
import '../widgets/messages.dart';
import '../widgets/photo_picker.dart';
import 'brevet_screen.dart';
import 'langues_screen.dart';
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
    // Une fois par lancement : y a-t-il une nouvelle version sur GitHub ?
    if (!_majVerifiee) {
      _majVerifiee = true;
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) MiseAJour.verifierAuLancement(context);
      });
    }
  }

  static bool _majVerifiee = false;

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
    // On ne suit la réponse que si elle est déjà en bas : elle peut remonter
    // lire le début pendant que la suite s'écrit.
    final enBas = !scroll.hasClients || scroll.position.pixels >= scroll.position.maxScrollExtent - 140;
    if (enBas || _forcerBas) {
      _forcerBas = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    }
  }

  bool _forcerBas = false;

  Future<void> _send() async {
    final text = input.text;
    final ph = List.of(photos);
    if (text.trim().isEmpty && ph.isEmpty) return;
    input.clear();
    _forcerBas = true;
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

  @override
  Widget build(BuildContext context) {
    final msgs = ctrl.conv?.messages.where((m) => m.role != 'system').toList() ?? [];
    final vide = msgs.isEmpty && !ctrl.busy;

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (c) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(c).openDrawer()),
        ),
        centerTitle: true,
        title: Text(vide ? 'Nanoune AI' : (ctrl.conv?.titre ?? 'Nanoune AI'),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
                          ? MessageUser(text: msgs[i].displayText, images: msgs[i].images)
                          : MessageIA(
                              text: msgs[i].displayText,
                              dernier: i == msgs.length - 1 && !ctrl.busy,
                              onRetry: ctrl.relancer,
                            ),
                    if (ctrl.busy) MessageIA(text: ctrl.streaming, enCours: true),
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
                _Suggestion('🎙️', 'Parler au prof', _voice),
                _Suggestion('🎤', 'Oral du brevet', () => _push(const BrevetScreen(onglet: 1))),
                _Suggestion('🌍', 'Langues', () => _push(const LanguesScreen())),
                _Suggestion('🎓', 'Réviser le brevet', () => _push(const BrevetScreen())),
                _Suggestion('📸', 'Photo d\'un exercice', _photo),
                _Suggestion('🧠', 'Réviser un cours', () => _push(const ReviserScreen())),
                _Suggestion('🎨', 'Fais-moi un schéma', () {
                  input.text = 'Fais-moi un schéma pour comprendre ';
                  focus.requestFocus();
                }),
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
                FilledButton.icon(
                  onPressed: onVoice,
                  icon: const Icon(Icons.graphic_eq, size: 20),
                  label: const Text('PARLER'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    shape: const StadiumBorder(),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

