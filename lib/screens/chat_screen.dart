import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/chat_controller.dart';
import '../services/fichiers.dart';
import '../services/mise_a_jour.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../services/synchro.dart';
import '../theme/sv_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/fichier_carte.dart';
import '../widgets/matrix.dart';
import '../widgets/messages.dart';
import '../widgets/photo_picker.dart';
import 'brevet_screen.dart';
import 'langues_screen.dart';
import 'projets_screen.dart';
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
  final fichiers = <Fichier>[]; // PDF, textes… en attente d'envoi

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_changed);
    Settings.instance.addListener(_refresh);
    input.addListener(_refresh);
    // Une fois par lancement : y a-t-il une nouvelle version sur GitHub ?
    // (Pas sur le web : la page est toujours à jour.)
    if (!_majVerifiee && !kIsWeb) {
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
    final fi = List.of(fichiers);
    if (text.trim().isEmpty && ph.isEmpty && fi.isEmpty) return;
    input.clear();
    _forcerBas = true;
    setState(() {
      photos.clear();
      fichiers.clear();
    });
    await ctrl.envoyer(text, photos: ph, fichiers: fi);
  }

  void _message(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  /// Menu « + » (comme dans Claude) : appareil photo, photos, fichiers, projet, cours.
  Future<void> _menuPlus(String choix) async {
    switch (choix) {
      case 'camera':
        final prise = await prendrePhoto(context);
        if (prise.isNotEmpty) setState(() => photos.addAll(prise));
      case 'photos':
        final galerie = await choisirPhotos(context);
        if (galerie.isNotEmpty) setState(() => photos.addAll(galerie));
      case 'fichiers':
        await _fichiers();
      case 'projet':
        await choisirProjetPourConversation(context);
      case 'cours':
        await _choisirCours();
    }
  }

  /// Sélecteur de fichiers : seuls ceux que Claude sait lire sont gardés
  /// (les autres affichent un message expliquant pourquoi).
  Future<void> _fichiers() async {
    try {
      final choisis = await Fichiers.choisir(onSouci: _message);
      setState(() => fichiers.addAll(choisis));
    } catch (e) {
      _message('Impossible d\'ouvrir le fichier : $e');
    }
  }

  /// Choisir les cours (de « Mes cours ») sur lesquels porte la conversation.
  Future<void> _choisirCours() async {
    final tous = await Store.listCours();
    if (!mounted) return;
    if (tous.isEmpty) {
      _message('Ajoute d\'abord un cours dans « Mes cours » 📸');
      return;
    }
    final choisis = ctrl.cours.map((c) => c.id).toSet();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Text('Sur quels cours on travaille ?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final x in tous)
                    CheckboxListTile(
                      value: choisis.contains(x.id),
                      title: Text(x.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(x.matiere),
                      onChanged: (v) => setSheet(() => v == true ? choisis.add(x.id) : choisis.remove(x.id)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: const Text('VALIDER'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok == true) await ctrl.choisirCours(tous.where((x) => choisis.contains(x.id)).toList());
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
      // Ouvrir le menu relance une synchro : les conversations faites ailleurs apparaissent.
      onDrawerChanged: (ouvert) {
        if (ouvert) Synchro.instance.synchroniser();
      },
      appBar: AppBar(
        leading: Builder(
          builder: (c) => IconButton(icon: const Icon(Icons.menu_rounded), onPressed: () => Scaffold.of(c).openDrawer()),
        ),
        centerTitle: true,
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(vide ? 'Nanoune AI' : (ctrl.conv?.titre ?? 'Nanoune AI'),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (ctrl.projet != null)
            Text(ctrl.projet!.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.sv.inkMuted, fontWeight: FontWeight.w500)),
        ]),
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
              ? _Accueil(prenom: Settings.instance.prenom, avecCours: ctrl.cours.isNotEmpty, projet: ctrl.projet?.nom)
              : ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    for (var i = 0; i < msgs.length; i++)
                      msgs[i].role == 'user'
                          ? MessageUser(text: msgs[i].displayText, images: msgs[i].images, fichiers: msgs[i].fichiers)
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
          fichiers: fichiers,
          cours: ctrl.cours,
          projet: ctrl.projet,
          busy: ctrl.busy,
          onPlus: _menuPlus,
          onRemovePhoto: (p) => setState(() => photos.remove(p)),
          onRemoveFichier: (f) => setState(() => fichiers.remove(f)),
          onRemoveCours: (c) => ctrl.choisirCours(ctrl.cours.where((x) => x.id != c.id).toList()),
          onProjet: () => choisirProjetPourConversation(context),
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
  final String? projet;
  const _Accueil({required this.prenom, required this.avecCours, this.projet});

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
              projet != null
                  ? 'Projet « $projet » : on s\'y remet ?'
                  : (avecCours ? 'Pose-moi tes questions sur ce cours.' : 'Qu\'est-ce qu\'on révise aujourd\'hui ?'),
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

/// Zone de saisie, sur le modèle de l'appli Claude (sans le choix du modèle) :
/// pièces jointes en haut, texte, puis une ligne [+] … [micro] [envoyer].
class _Composer extends StatelessWidget {
  final TextEditingController input;
  final FocusNode focus;
  final List<String> photos;
  final List<Fichier> fichiers;
  final List<Cours> cours;
  final Projet? projet;
  final bool busy;
  final void Function(String) onPlus;
  final void Function(String) onRemovePhoto;
  final void Function(Fichier) onRemoveFichier;
  final void Function(Cours) onRemoveCours;
  final VoidCallback onProjet, onSend, onVoice;
  const _Composer({
    required this.input,
    required this.focus,
    required this.photos,
    required this.fichiers,
    required this.cours,
    required this.projet,
    required this.busy,
    required this.onPlus,
    required this.onRemovePhoto,
    required this.onRemoveFichier,
    required this.onRemoveCours,
    required this.onProjet,
    required this.onSend,
    required this.onVoice,
  });

  /// Une ligne du menu « + » : icône puis libellé.
  PopupMenuItem<String> _item(BuildContext context, String valeur, IconData icone, String texte) => PopupMenuItem(
        value: valeur,
        height: 52,
        child: Row(children: [
          Icon(icone, size: 22, color: context.sv.ink),
          const SizedBox(width: 16),
          Text(texte, style: const TextStyle(fontSize: 16)),
        ]),
      );

  /// Rond de 44 px, comme les boutons de Claude.
  Widget _rond({required Widget child, required Color fond, Color? bord}) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: fond,
          shape: BoxShape.circle,
          border: bord == null ? null : Border.all(color: bord),
        ),
        child: Center(child: child),
      );

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final aEnvoyer = input.text.trim().isNotEmpty || photos.isNotEmpty || fichiers.isNotEmpty;
    final pieces = photos.isNotEmpty || fichiers.isNotEmpty;
    final contexte = projet != null || cours.isNotEmpty;

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: sv.surfaceRaised,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: sv.line),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Projet et cours de la conversation : petites étiquettes.
          if (contexte)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                if (projet != null)
                  _Etiquette(icone: Icons.folder_outlined, texte: projet!.nom, onTap: onProjet),
                for (final c in cours)
                  _Etiquette(icone: Icons.menu_book_outlined, texte: c.titre, onRemove: () => onRemoveCours(c)),
              ]),
            ),
          // Photos et fichiers en attente d'envoi.
          if (pieces)
            SizedBox(
              height: 84,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 0),
                children: [
                  for (final p in photos) PhotoThumb(path: p, onRemove: () => onRemovePhoto(p)),
                  for (final f in fichiers) FichierCarte(fichier: f, onRemove: () => onRemoveFichier(f)),
                ],
              ),
            ),
          TextField(
            controller: input,
            focusNode: focus,
            minLines: 1,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17),
            decoration: const InputDecoration(
              hintText: 'Écris à Nanoune AI…',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.fromLTRB(20, 16, 20, 6),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
            child: Row(children: [
              // [+] : le menu d'ajout, qui s'ouvre au-dessus du bouton.
              PopupMenuButton<String>(
                tooltip: 'Ajouter',
                onSelected: onPlus,
                color: sv.surfaceRaised,
                elevation: 6,
                position: PopupMenuPosition.over,
                offset: const Offset(0, -8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: sv.line)),
                itemBuilder: (c) => [
                  _item(c, 'camera', Icons.photo_camera_outlined, 'Appareil photo'),
                  _item(c, 'photos', Icons.photo_outlined, 'Photos'),
                  _item(c, 'fichiers', Icons.upload_file_outlined, 'Fichiers'),
                  _item(c, 'projet', Icons.folder_outlined, projet == null ? 'Projet' : 'Projet : ${projet!.nom}'),
                  const PopupMenuDivider(),
                  _item(c, 'cours', Icons.menu_book_outlined, 'Mes cours'),
                ],
                child: _rond(fond: sv.surface, bord: sv.line, child: Icon(Icons.add, color: sv.ink, size: 24)),
              ),
              const Spacer(),
              // Micro : parler à voix haute avec le prof (agent vocal).
              IconButton(
                tooltip: 'Parler à voix haute',
                onPressed: busy ? null : onVoice,
                padding: EdgeInsets.zero,
                icon: _rond(fond: Colors.transparent, child: Icon(Icons.mic_none_rounded, color: sv.ink, size: 24)),
              ),
              const SizedBox(width: 6),
              // Envoyer : rond clair avec une flèche, grisé tant qu'il n'y a rien à envoyer.
              if (busy)
                _rond(
                  fond: sv.ink.withValues(alpha: 0.15),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: sv.ink)),
                )
              else
                GestureDetector(
                  onTap: aEnvoyer ? onSend : null,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: aEnvoyer ? 1 : 0.35,
                    child: _rond(fond: sv.ink, child: Icon(Icons.arrow_upward_rounded, color: sv.surface, size: 24)),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Étiquette « projet » ou « cours » au-dessus du texte.
class _Etiquette extends StatelessWidget {
  final IconData icone;
  final String texte;
  final VoidCallback? onTap, onRemove;
  const _Etiquette({required this.icone, required this.texte, this.onTap, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Material(
      color: sv.tealSoft,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(8, 5, onRemove == null ? 10 : 4, 5),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, size: 15, color: sv.ink),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(texte, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
            ),
            if (onRemove != null)
              GestureDetector(
                onTap: onRemove,
                child: Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.close, size: 15, color: sv.inkMuted)),
              ),
          ]),
        ),
      ),
    );
  }
}
