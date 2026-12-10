import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/chat_controller.dart';
import '../services/fichiers.dart';
import '../services/medias.dart';
import '../services/plateforme/dictee.dart';
import '../services/plateforme/outils.dart';
import '../services/mise_a_jour.dart';
import '../services/settings.dart';
import '../services/store.dart';
import '../services/synchro.dart';
import '../theme/sv_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/avec_menu.dart';
import '../widgets/conversation_menu.dart';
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
    // Web : Ctrl+V d'une image ou d'un fichier (capture d'écran…) → pièce jointe.
    ecouterCollage(_colle);
    retirerChargement();
    ctrl.addListener(_changed);
    Settings.instance.addListener(_refresh);
    input.addListener(_refresh);
    // Clavier d'ordinateur : Entrée envoie, Maj+Entrée passe à la ligne (comme Claude).
    focus.onKeyEvent = _touche;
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
    if (_ecoute) arreterDictee();
    arreterCollage();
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
    // Texte préparé par un autre écran (ex. « Ma question » dans Programme de 3e).
    final b = ctrl.brouillon;
    if (b != null) {
      ctrl.brouillon = null;
      input.value = TextEditingValue(text: b, selection: TextSelection.collapsed(offset: b.length));
      focus.requestFocus();
    }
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

  /// Vrai sur un ordinateur (Windows, Mac, Linux), dans l'appli comme dans le navigateur.
  /// Sur téléphone, on garde le comportement habituel : la touche Entrée du clavier
  /// à l'écran passe à la ligne, et on envoie avec la flèche (comme l'appli Claude).
  static bool get _surOrdinateur =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  /// Appelée pour chaque touche frappée dans la zone de saisie.
  /// On ne s'occupe que d'Entrée ; toutes les autres touches suivent leur chemin normal.
  KeyEventResult _touche(FocusNode noeud, KeyEvent e) {
    if (!_surOrdinateur || e is! KeyDownEvent) return KeyEventResult.ignored;
    final entree = e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!entree) return KeyEventResult.ignored;
    // Maj+Entrée : on laisse la zone de saisie ajouter un retour à la ligne.
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    // Saisie d'un caractère composé en cours (accents via le clavier, IME) : Entrée sert à le valider.
    if (input.value.composing.isValid) return KeyEventResult.ignored;
    // Entrée seule : on envoie (sauf si une réponse est déjà en train de s'écrire).
    // « handled » empêche la zone de saisie d'ajouter un saut de ligne.
    if (!ctrl.busy) {
      _send();
      // Filet de sécurité pour certains navigateurs : si un saut de ligne s'est quand même
      // glissé dans la zone vidée, on l'efface à l'image suivante.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (input.text.trim().isEmpty && input.text.isNotEmpty) input.clear();
      });
    }
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    if (_ecoute) await arreterDictee(); // on envoie : la dictée s'arrête
    final text = input.text;
    final ph = List.of(photos);
    final fi = List.of(fichiers);
    if (text.trim().isEmpty && ph.isEmpty && fi.isEmpty) return;
    input.clear();
    focus.requestFocus(); // on peut enchaîner la question suivante sans recliquer
    _forcerBas = true;
    setState(() {
      photos.clear();
      fichiers.clear();
    });
    await ctrl.envoyer(text, photos: ph, fichiers: fi);
  }

  /// Menu latéral affiché en permanence sur grand écran (on peut le replier, comme dans Claude).
  /// 1.8.1 : réglage partagé avec les rubriques (avec_menu.dart).
  bool get _menuVisible => menuVisible.value;

  // ---- Dictée vocale (1.8.0) ----
  // Micro = dictée : ta voix s'écrit dans la zone de saisie, tu relis puis tu envoies.
  // (L'« onde » à côté lance, elle, la conversation vocale avec le prof.)
  bool _ecoute = false;
  String _avantDictee = ''; // le texte déjà tapé avant de dicter : on écrit à la suite

  Future<void> _dictee() async {
    if (_ecoute) {
      await arreterDictee(); // la fin arrive ensuite par onFin
      return;
    }
    _avantDictee = input.text.trimRight();
    final souci = await demarrerDictee(
      onTexte: (t) {
        if (!mounted) return;
        final sep = _avantDictee.isEmpty || t.isEmpty ? '' : ' ';
        final texte = '$_avantDictee$sep$t';
        input.value = TextEditingValue(text: texte, selection: TextSelection.collapsed(offset: texte.length));
      },
      onFin: (erreur) {
        if (!mounted) return;
        setState(() => _ecoute = false);
        if (erreur != null) _message(erreur);
      },
    );
    if (souci != null) return _message(souci);
    if (mounted) setState(() => _ecoute = true);
  }

  /// Une image ou un fichier collé avec Ctrl+V devient une pièce jointe.
  Future<void> _colle(Uint8List octets, String mime, String nom) async {
    final type = mime.isNotEmpty ? mime : Fichiers.typeDe(nom);
    final essai = Fichier(path: '', nom: nom, mime: type, taille: octets.length);
    final souci = Fichiers.probleme(essai);
    if (souci != null) return _message(souci);
    final ref = await Medias.ajouter(octets, mime: type);
    if (mounted) setState(() => fichiers.add(Fichier(path: ref, nom: nom, mime: type, taille: octets.length)));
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

  void _push(Widget w) => pousser(context, w); // à droite du menu sur ordinateur

  List<Widget> _suggestions() => [
        _Suggestion('🎙️', 'Parler au prof', _voice),
        if (Settings.instance.enTroisieme) _Suggestion('🎤', 'Oral du brevet', () => _push(const BrevetScreen(onglet: 1))),
        _Suggestion('🌍', 'Langues', () => _push(const LanguesScreen())),
        if (Settings.instance.enTroisieme) _Suggestion('🎓', 'Réviser le brevet', () => _push(const BrevetScreen())),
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
      ];

  Widget _composer() => _Composer(
        input: input,
        focus: focus,
        photos: photos,
        fichiers: fichiers,
        cours: ctrl.cours,
        projet: ctrl.projet,
        busy: ctrl.busy,
        ecoute: _ecoute,
        onDictee: dicteePossible() ? _dictee : null,
        onPlus: _menuPlus,
        onRemovePhoto: (p) => setState(() => photos.remove(p)),
        onRemoveFichier: (f) => setState(() => fichiers.remove(f)),
        onRemoveCours: (c) => ctrl.choisirCours(ctrl.cours.where((x) => x.id != c.id).toList()),
        onProjet: () => choisirProjetPourConversation(context),
        onSend: _send,
        onVoice: _voice,
      );

  /// Largeur maximale de la colonne de discussion (comme Claude sur ordinateur).
  static const _largeurColonne = 780.0;

  Widget _colonne(Widget enfant) => Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: _largeurColonne), child: enfant),
      );

  @override
  Widget build(BuildContext context) {
    final msgs = ctrl.conv?.messages.where((m) => m.role != 'system').toList() ?? [];
    final vide = msgs.isEmpty && !ctrl.busy;
    // Grand écran (ordinateur, tablette en paysage) : menu fixe à gauche, colonne centrée.
    final large = MediaQuery.sizeOf(context).width >= 900;
    final accueil = _Accueil(
      prenom: Settings.instance.prenom,
      avecCours: ctrl.cours.isNotEmpty,
      projet: ctrl.projet?.nom,
      fond: !large,
    );

    final Widget corps;
    if (vide && large) {
      // Nouvelle conversation sur ordinateur : salutation, zone de saisie et suggestions
      // au milieu de l'écran, comme la page d'accueil de Claude.
      corps = Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: _colonne(Column(mainAxisSize: MainAxisSize.min, children: [
            accueil,
            const SizedBox(height: 8),
            _composer(),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, runSpacing: 8, children: _suggestions()),
          ])),
        ),
      );
    } else {
      corps = Column(children: [
        Expanded(
          child: vide
              ? accueil
              // SelectionArea : on peut sélectionner le texte des messages à la souris
              // et le copier avec Ctrl+C (ou un appui long sur téléphone).
              : SelectionArea(
                  child: LayoutBuilder(
                    builder: (context, c) => ListView(
                      controller: scroll,
                      // Marges calculées pour centrer une colonne de 780 px max.
                      padding: EdgeInsets.fromLTRB(
                        ((c.maxWidth - _largeurColonne) / 2).clamp(16, double.infinity),
                        8,
                        ((c.maxWidth - _largeurColonne) / 2).clamp(16, double.infinity),
                        24,
                      ),
                      children: [
                        for (var i = 0; i < msgs.length; i++)
                          msgs[i].role == 'user'
                              ? MessageUser(text: msgs[i].displayText, images: msgs[i].images, fichiers: msgs[i].fichiers)
                              : MessageIA(
                                  text: msgs[i].displayText,
                                  dernier: i == msgs.length - 1 && !ctrl.busy,
                                  onRetry: ctrl.relancer,
                                  reflexion: msgs[i].reflexion,
                                  secondes: msgs[i].secondes,
                                ),
                        // Réponse en préparation : étape, chrono et réflexion (voir EnReflexion).
                        if (ctrl.busy)
                          MessageIA(
                            text: ctrl.streaming,
                            enCours: true,
                            etape: ctrl.etape,
                            debut: ctrl.debut,
                            reflexion: ctrl.reflexion,
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        if (vide)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: _suggestions(),
            ),
          ),
        _colonne(_composer()),
      ]);
    }

    final page = Scaffold(
      drawer: large ? null : const AppDrawer(),
      // Ouvrir le menu relance une synchro : les conversations faites ailleurs apparaissent.
      onDrawerChanged: (ouvert) {
        if (ouvert) Synchro.instance.synchroniser();
      },
      appBar: AppBar(
        leading: large
            ? IconButton(
                tooltip: _menuVisible ? 'Masquer le menu' : 'Afficher le menu',
                icon: const Icon(Icons.view_sidebar_outlined),
                onPressed: () {
                  setState(() => menuVisible.value = !menuVisible.value);
                  if (_menuVisible) Synchro.instance.synchroniser();
                },
              )
            : Builder(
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
          // « ⋯ » de la conversation ouverte : épingler, renommer, projet, archiver, supprimer.
          if (ctrl.conv != null && !vide)
            PopupMenuButton<ActionConv>(
              tooltip: 'Options de la conversation',
              icon: const Icon(Icons.more_horiz),
              color: context.sv.surfaceRaised,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: context.sv.line)),
              enabled: !ctrl.busy,
              itemBuilder: (m) => entreesMenuConv(m, ctrl.conv!),
              onSelected: (a) => faireActionConv(context, ctrl.conv!, a),
            ),
          IconButton(
            tooltip: 'Nouvelle conversation',
            icon: const Icon(Icons.edit_square),
            onPressed: ctrl.busy ? null : () => ctrl.nouvelle(),
          ),
        ],
      ),
      body: corps,
    );
    if (!large || !_menuVisible) return page;
    return Row(children: [const AppDrawer(permanent: true), Expanded(child: page)]);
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
  final bool fond; // pluie « Matrix » en fond (pas sur le web : elle ralentit la page)
  const _Accueil({required this.prenom, required this.avecCours, this.projet, this.fond = true});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Stack(children: [
      if (fond && !kIsWeb) const Positioned.fill(child: MatrixRain(opacity: 0.07, fontSize: 14, speed: 6)),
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
  final bool ecoute; // dictée en cours
  final VoidCallback? onDictee; // null : pas de dictée sur cet appareil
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
    this.ecoute = false,
    this.onDictee,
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
            decoration: InputDecoration(
              hintText: ecoute ? 'Je t\'écoute… parle, ton texte s\'écrit ici' : 'Écris à Nanoune AI…',
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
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
              // Comme dans Claude, deux boutons différents :
              // 🎤 micro = DICTÉE : ta voix devient du texte ici (tu relis, puis tu envoies) ;
              // 〰️ onde = CONVERSATION VOCALE : tu parles avec le prof, il te répond à voix haute.
              if (onDictee != null)
                IconButton(
                  tooltip: ecoute ? 'Arrêter la dictée' : 'Dicter (ta voix s\'écrit)',
                  onPressed: onDictee,
                  padding: EdgeInsets.zero,
                  icon: ecoute
                      ? _Pulsation(child: _rond(fond: sv.danger, child: const Icon(Icons.stop_rounded, color: Colors.white, size: 24)))
                      : _rond(fond: Colors.transparent, child: Icon(Icons.mic_none_rounded, color: sv.ink, size: 24)),
                ),
              IconButton(
                tooltip: 'Conversation vocale avec le prof',
                onPressed: busy || ecoute ? null : onVoice,
                padding: EdgeInsets.zero,
                icon: _rond(fond: Colors.transparent, child: Icon(Icons.graphic_eq_rounded, color: sv.ink, size: 24)),
              ),
              const SizedBox(width: 6),
              // Envoyer : rond clair avec une flèche, grisé tant qu'il n'y a rien à envoyer.
              if (busy)
                _rond(
                  fond: sv.ink.withValues(alpha: 0.15),
                  child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: sv.ink)),
                )
              else
                MouseRegion(
                  // Sur ordinateur, la souris devient une main au-dessus du bouton.
                  cursor: aEnvoyer ? SystemMouseCursors.click : SystemMouseCursors.basic,
                  child: GestureDetector(
                  onTap: aEnvoyer ? onSend : null,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: aEnvoyer ? 1 : 0.35,
                    child: _rond(fond: sv.ink, child: Icon(Icons.arrow_upward_rounded, color: sv.surface, size: 24)),
                  ),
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


/// Fait doucement « respirer » le bouton pendant la dictée : on voit que le micro écoute.
class _Pulsation extends StatefulWidget {
  final Widget child;
  const _Pulsation({required this.child});

  @override
  State<_Pulsation> createState() => _PulsationState();
}

class _PulsationState extends State<_Pulsation> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: Tween(begin: 0.92, end: 1.06).animate(CurvedAnimation(parent: _a, curve: Curves.easeInOut)),
        child: widget.child,
      );
}
