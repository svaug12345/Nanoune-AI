import 'package:flutter/material.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/fichiers.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';
import '../widgets/fichier_carte.dart';
import '../widgets/photo_picker.dart';
import 'cours_screen.dart' show dateFr;
import '../widgets/colonne.dart';
import '../widgets/avec_menu.dart';

/// Les projets, comme dans l'appli Claude.
///
/// Un projet regroupe des conversations sur un même sujet (un exposé, l'oral du brevet,
/// un chapitre…). Il a :
/// - des instructions : ce que l'IA doit savoir ou faire dans toutes ses conversations ;
/// - des fichiers : PDF, textes, images que l'IA a toujours sous les yeux.

/// Fenêtre de création ou de modification d'un projet (nom + description).
Future<Projet?> editerProjet(BuildContext context, {Projet? projet}) async {
  final nom = TextEditingController(text: projet?.nom ?? '');
  final desc = TextEditingController(text: projet?.description ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(projet == null ? 'Nouveau projet' : 'Modifier le projet'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: nom,
          autofocus: projet == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nom', hintText: 'Ex. Exposé sur les volcans'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: desc,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Description (facultatif)', hintText: 'De quoi parle ce projet ?'),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(projet == null ? 'Créer' : 'Enregistrer')),
      ],
    ),
  );
  if (ok != true || nom.text.trim().isEmpty) return null;
  final p = projet ?? Projet(id: newId(), date: DateTime.now(), nom: '');
  p.nom = nom.text.trim();
  p.description = desc.text.trim();
  await Store.saveProjet(p);
  return p;
}

/// Feuille « Projet » du menu + : ranger la conversation dans un projet.
Future<void> choisirProjetPourConversation(BuildContext context, {Conversation? conv}) async {
  final ctrl = ChatController.instance;
  // 1.8.0 : on peut aussi ranger une AUTRE conversation que celle ouverte (menu « ⋯ »).
  final courante = conv == null || conv.id == ctrl.conv?.id;
  final actuel = courante ? ctrl.projet?.id : conv?.projetId;
  final projets = await Store.listProjets();
  if (!context.mounted) return;
  final sv = context.sv;
  final choix = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Text('Ranger cette conversation dans…', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ),
          for (final p in projets)
            ListTile(
              leading: Icon(Icons.folder_outlined, color: sv.accent),
              title: Text(p.nom),
              subtitle: p.description.isEmpty ? null : Text(p.description, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: actuel == p.id ? Icon(Icons.check, color: sv.accent) : null,
              onTap: () => Navigator.pop(c, p.id),
            ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Nouveau projet…'),
            onTap: () => Navigator.pop(c, '+'),
          ),
          if (actuel != null)
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('Sortir du projet'),
              onTap: () => Navigator.pop(c, '-'),
            ),
        ]),
      ),
    ),
  );
  if (choix == null || !context.mounted) return;
  Projet? cible;
  if (choix == '+') {
    cible = await editerProjet(context);
    if (cible == null) return;
  } else if (choix != '-') {
    cible = projets.firstWhere((p) => p.id == choix);
  }
  if (courante) return ctrl.choisirProjet(cible);
  // Autre conversation : on change son projet et on l'enregistre.
  conv!.projetId = cible?.id;
  await Store.saveConversation(conv);
}

/// La liste des projets.
class ProjetsScreen extends StatefulWidget {
  const ProjetsScreen({super.key});
  @override
  State<ProjetsScreen> createState() => _ProjetsScreenState();
}

class _ProjetsScreenState extends State<ProjetsScreen> {
  List<Projet> projets = [];
  Map<String, int> nbConv = {}; // nombre de conversations par projet

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final p = await Store.listProjets();
    final n = <String, int>{};
    for (final c in await Store.listConversations()) {
      if (c.projetId != null) n[c.projetId!] = (n[c.projetId!] ?? 0) + 1;
    }
    if (!mounted) return;
    setState(() {
      projets = p;
      nbConv = n;
    });
  }

  Future<void> _ouvrir(Projet p) async {
    await pousser(context, ProjetScreen(projet: p)); // à droite du menu sur ordinateur
    _charger();
  }

  Future<void> _creer() async {
    final p = await editerProjet(context);
    if (p != null) _ouvrir(p);
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Scaffold(
      appBar: AppBar(title: const Text('Projets', style: TextStyle(fontWeight: FontWeight.w700))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creer,
        icon: const Icon(Icons.add),
        label: const Text('Nouveau projet'),
      ),
      body: Colonne(child: projets.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.folder_open_outlined, size: 56, color: sv.accent),
                  const SizedBox(height: 16),
                  const Text('Range tes conversations par projet', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    'Un exposé, l\'oral du brevet, un chapitre difficile… Dans un projet, tu donnes '
                    'des consignes et des fichiers une seule fois : l\'IA s\'en sert dans toutes les conversations du projet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: sv.inkMuted, height: 1.4),
                  ),
                ]),
              ),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 90 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                for (final p in projets)
                  Card(
                    color: sv.surfaceRaised,
                    child: ListTile(
                      leading: Icon(Icons.folder_outlined, color: sv.accent),
                      title: Text(p.nom, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text([
                        if (p.description.isNotEmpty) p.description,
                        '${nbConv[p.id] ?? 0} conversation(s) · ${p.fichiers.length} fichier(s)',
                      ].join('\n'), maxLines: 3, overflow: TextOverflow.ellipsis),
                      onTap: () => _ouvrir(p),
                    ),
                  ),
              ],
            )),
    );
  }
}

/// Un projet : ses instructions, ses fichiers et ses conversations.
class ProjetScreen extends StatefulWidget {
  final Projet projet;
  const ProjetScreen({super.key, required this.projet});
  @override
  State<ProjetScreen> createState() => _ProjetScreenState();
}

class _ProjetScreenState extends State<ProjetScreen> {
  late Projet p = widget.projet;
  List<Conversation> convs = [];
  bool ajout = false; // copie de fichiers en cours

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final l = (await Store.listConversations()).where((c) => c.projetId == p.id).toList();
    if (mounted) setState(() => convs = l);
  }

  /// Enregistre et prévient la conversation ouverte si elle est dans ce projet.
  Future<void> _sauver() async {
    await Store.saveProjet(p);
    await ChatController.instance.rafraichirProjet();
    if (mounted) setState(() {});
  }

  void _nouvelleConversation() {
    ChatController.instance.nouvelle(dansProjet: p);
    goToChat();
  }

  Future<void> _instructions() async {
    final t = TextEditingController(text: p.instructions);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Instructions du projet'),
        content: TextField(
          controller: t,
          autofocus: true,
          minLines: 5,
          maxLines: 12,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Ex. « Je prépare un exposé de 5 min sur les volcans pour la SVT. '
                'Aide-moi à faire le plan, mais laisse-moi écrire les phrases. »',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true) return;
    p.instructions = t.text.trim();
    await _sauver();
  }

  /// Ajoute des fichiers au projet (source : 'fichiers', 'photos' ou 'camera').
  Future<void> _ajouter(String source) async {
    List<Fichier> choisis;
    try {
      if (source == 'fichiers') {
        choisis = await Fichiers.choisir(onSouci: _message);
      } else {
        final photos = source == 'camera' ? await prendrePhoto(context) : await choisirPhotos(context);
        choisis = [
          for (var i = 0; i < photos.length; i++) await Fichiers.depuisPhoto(photos[i], p.fichiers.length + i + 1),
        ];
      }
    } catch (e) {
      _message('Impossible d\'ouvrir le fichier : $e');
      return;
    }
    if (choisis.isEmpty) return;
    setState(() => ajout = true);
    for (final f in choisis) {
      final souci = Fichiers.probleme(f);
      if (souci != null) {
        _message(souci);
        continue;
      }
      p.fichiers.add(await Store.keepFichier(f));
    }
    setState(() => ajout = false);
    await _sauver();
  }

  Future<void> _retirer(Fichier f) async {
    p.fichiers.remove(f);
    await Store.supprimerFichier(f);
    await _sauver();
  }

  Future<void> _supprimer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Supprimer « ${p.nom} » ?'),
        content: const Text('Les instructions et les fichiers du projet seront effacés. '
            'Ses conversations sont gardées dans ton historique.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.sv.danger),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Store.deleteProjet(p);
    final ctrl = ChatController.instance;
    if (ctrl.projet?.id == p.id) await ctrl.choisirProjet(null);
    if (mounted) Navigator.of(context).pop();
  }

  void _message(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final section = TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: sv.ink);
    return Scaffold(
      appBar: AppBar(
        title: Text(p.nom, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'modifier') {
                if (await editerProjet(context, projet: p) != null) await _sauver();
              } else {
                await _supprimer();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'modifier', child: Text('Renommer / description')),
              PopupMenuItem(value: 'supprimer', child: Text('Supprimer le projet')),
            ],
          ),
        ],
      ),
      body: Colonne(child: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          if (p.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(p.description, style: TextStyle(color: sv.inkMuted, fontSize: 15, height: 1.4)),
            ),
          FilledButton.icon(
            onPressed: _nouvelleConversation,
            icon: const Icon(Icons.edit_square, size: 20),
            label: const Text('NOUVELLE CONVERSATION'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
          ),
          const SizedBox(height: 24),

          // ---- Instructions ----
          Row(children: [
            Expanded(child: Text('Instructions', style: section)),
            TextButton(onPressed: _instructions, child: Text(p.instructions.isEmpty ? 'Ajouter' : 'Modifier')),
          ]),
          Card(
            color: sv.surfaceRaised,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _instructions,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  p.instructions.isEmpty
                      ? 'Explique à l\'IA ce que tu fais dans ce projet et comment elle doit t\'aider. '
                          'Elle s\'en souviendra dans toutes les conversations du projet.'
                      : p.instructions,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.instructions.isEmpty ? sv.inkMuted : sv.ink, height: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // ---- Fichiers ----
          Row(children: [
            Expanded(child: Text('Fichiers', style: section)),
            if (ajout)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else
              PopupMenuButton<String>(
                tooltip: 'Ajouter des fichiers',
                onSelected: _ajouter,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'fichiers',
                      child: ListTile(leading: Icon(Icons.upload_file_outlined), title: Text('Fichiers'), contentPadding: EdgeInsets.zero)),
                  PopupMenuItem(
                      value: 'photos',
                      child: ListTile(leading: Icon(Icons.photo_outlined), title: Text('Photos'), contentPadding: EdgeInsets.zero)),
                  PopupMenuItem(
                      value: 'camera',
                      child: ListTile(
                          leading: Icon(Icons.photo_camera_outlined), title: Text('Appareil photo'), contentPadding: EdgeInsets.zero)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text('Ajouter', style: TextStyle(color: sv.accent, fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
          if (p.fichiers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('PDF de cours, sujet, énoncé, texte, photos… L\'IA les lira avant chaque réponse.',
                  style: TextStyle(color: sv.inkMuted, height: 1.4)),
            )
          else
            Wrap(children: [
              for (final f in p.fichiers)
                FichierCarte(
                  fichier: f,
                  largeur: (MediaQuery.of(context).size.width - 48) / 2,
                  onRemove: () => _retirer(f),
                ),
            ]),
          const SizedBox(height: 20),

          // ---- Conversations ----
          Text('Conversations', style: section),
          const SizedBox(height: 6),
          if (convs.isEmpty)
            Text('Pas encore de conversation dans ce projet.', style: TextStyle(color: sv.inkMuted))
          else
            for (final c in convs)
              Card(
                color: sv.surfaceRaised,
                child: ListTile(
                  title: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(dateFr(c.maj)),
                  onTap: () async {
                    await ChatController.instance.ouvrir(c);
                    goToChat();
                  },
                ),
              ),
        ])),
    );
  }
}
