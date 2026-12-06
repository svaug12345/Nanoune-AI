
import 'package:flutter/material.dart';

import '../theme/sv_theme.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/claude.dart';
import '../services/prompts.dart';
import '../services/sheet_logger.dart';
import '../services/store.dart';
import '../widgets/media_image.dart';
import '../widgets/photo_picker.dart';
import 'voice_screen.dart';
import '../widgets/colonne.dart';

String emojiMatiere(String m) {
  const table = {
    'math': '📐', 'fran': '📖', 'hist': '🏛️', 'géo': '🌍', 'geo': '🌍', 'svt': '🌱', 'phys': '⚗️', 'chim': '⚗️',
    'angl': '🇬🇧', 'espa': '🇪🇸', 'allem': '🇩🇪', 'tech': '⚙️', 'musi': '🎵', 'art': '🎨', 'philo': '💭',
    'éco': '📊', 'eco': '📊', 'latin': '🏺', 'emc': '⚖️',
  };
  final l = m.toLowerCase();
  for (final e in table.entries) {
    if (l.contains(e.key)) return e.value;
  }
  return '📘';
}

String dateFr(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Lance une révision : à l'oral avec l'agent vocal, ou à l'écrit dans « Discuter ».
void lancerRevision(BuildContext context, Revision r, List<Cours> cours) {
  if (r.oral) {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => VoiceScreen(cours: cours, consigne: r.promptPour(cours.length)),
    ));
    return;
  }
  final ctrl = ChatController.instance;
  ctrl.nouvelle(avecCours: cours);
  Navigator.of(context).popUntil((route) => route.isFirst);
  goToChat();
  ctrl.envoyer(r.promptPour(cours.length));
}

class CoursScreen extends StatefulWidget {
  const CoursScreen({super.key});
  @override
  State<CoursScreen> createState() => _CoursScreenState();
}

class _CoursScreenState extends State<CoursScreen> {
  List<Cours> cours = [];
  final pending = <String>[];
  final note = TextEditingController();
  bool analyse = false;
  String? status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Store.listCours();
    if (mounted) setState(() => cours = l);
  }

  Future<void> _analyser() async {
    setState(() {
      analyse = true;
      status = '⏳ Je lis ton cours… (ça peut prendre une minute)';
    });
    try {
      final r = await Claude.analyseCours(pending, note.text);
      final kept = <String>[];
      for (final p in pending) {
        kept.add(await Store.keepPhoto(p));
      }
      final c = Cours(
        id: newId(),
        date: DateTime.now(),
        titre: r['titre'] ?? 'Cours',
        matiere: r['matiere'] ?? '',
        transcription: r['transcription'] ?? '',
        resume: r['resume'] ?? '',
        photos: kept,
      );
      await Store.saveCours(c);
      SheetLogger.log(
        type: 'cours',
        conversation: 'Nouveau cours : ${c.titre}',
        cours: '${c.titre} (${c.matiere})',
        question: '${kept.length} photo(s)${note.text.trim().isNotEmpty ? ' — ${note.text.trim()}' : ''}',
        reponse: c.resume,
        usage: r['usage'],
        modele: r['modele'] ?? '',
        contexte: 'lecture de cours',
        pieces: kept.length,
      );
      pending.clear();
      note.clear();
      status = null;
      await _load();
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoursDetail(cours: c)));
      }
    } catch (e) {
      status = '⚠️ $e';
    } finally {
      if (mounted) setState(() => analyse = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('📚 Mes cours', style: TextStyle(fontWeight: FontWeight.w700))),
      body: Colonne(child: ListView(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          Card(
            color: context.sv.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Ajouter un cours', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text('Prends en photo toutes les pages du cours, puis lance l\'analyse.',
                    style: TextStyle(color: context.sv.inkMuted)),
                if (pending.isNotEmpty)
                  Wrap(children: [
                    for (final p in pending) PhotoThumb(path: p, onRemove: analyse ? null : () => setState(() => pending.remove(p)))
                  ]),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: analyse
                      ? null
                      : () async {
                          final p = await pickPhotos(context);
                          setState(() => pending.addAll(p));
                        },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(pending.isEmpty ? 'Ajouter des pages' : 'Ajouter une autre page'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: note,
                  enabled: !analyse,
                  decoration: const InputDecoration(
                    hintText: 'Précision (facultatif) : ex. « Histoire, chapitre 3 »',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: pending.isEmpty || analyse ? null : _analyser,
                  style: FilledButton.styleFrom(backgroundColor: context.sv.teal, padding: const EdgeInsets.all(14)),
                  child: Text(pending.isEmpty
                      ? 'Analyser le cours'
                      : 'Analyser le cours (${pending.length} photo${pending.length > 1 ? 's' : ''})'),
                ),
                if (analyse) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
                if (status != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(status!)),
              ]),
            ),
          ),
          if (cours.isEmpty)
            Padding(
              padding: EdgeInsets.all(30),
              child: Text('Aucun cours pour l\'instant. Prends-en un en photo ! 📸',
                  textAlign: TextAlign.center, style: TextStyle(color: context.sv.inkMuted)),
            ),
          for (final c in cours)
            CoursTile(
              cours: c,
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoursDetail(cours: c)));
                _load();
              },
            ),
        ],
      )),
    );
  }
}

class CoursTile extends StatelessWidget {
  final Cours cours;
  final VoidCallback? onTap;
  final Widget? leading;
  const CoursTile({super.key, required this.cours, this.onTap, this.leading});

  @override
  Widget build(BuildContext context) => Card(
        color: context.sv.surfaceRaised,
        child: ListTile(
          onTap: onTap,
          leading: leading ??
              CircleAvatar(
                backgroundColor: context.sv.tealSoft,
                child: Text(emojiMatiere(cours.matiere), style: const TextStyle(fontSize: 20)),
              ),
          title: Text(cours.titre, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${cours.matiere} · ${dateFr(cours.date)} — ${cours.resume}', maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
      );
}

class RevisionButtons extends StatelessWidget {
  final List<Cours> Function() getCours;
  const RevisionButtons({super.key, required this.getCours});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (final r in revisions)
        Card(
          color: r.oral ? context.sv.teal : context.sv.onTeal,
          child: ListTile(
            title: Text(r.titre, style: TextStyle(fontWeight: FontWeight.w700, color: r.oral ? context.sv.onTeal : null)),
            subtitle: Text(r.sous, style: TextStyle(color: r.oral ? context.sv.onTeal.withValues(alpha: 0.75) : null)),
            trailing: Icon(Icons.chevron_right, color: r.oral ? context.sv.onTeal : null),
            onTap: () {
              final c = getCours();
              if (c.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choisis d\'abord au moins un cours.')));
                return;
              }
              lancerRevision(context, r, c);
            },
          ),
        ),
    ]);
  }
}

class CoursDetail extends StatelessWidget {
  final Cours cours;
  const CoursDetail({super.key, required this.cours});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(cours.titre),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Supprimer',
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Supprimer ce cours ?'),
                  content: Text('« ${cours.titre} » et ses photos seront effacés du téléphone.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
                  ],
                ),
              );
              if (ok == true) {
                await Store.deleteCours(cours);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: Colonne(child: ListView(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          Card(
            color: context.sv.surfaceRaised,
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('💬 Poser une question sur ce cours', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () {
                ChatController.instance.nouvelle(avecCours: [cours]);
                Navigator.of(context).popUntil((route) => route.isFirst);
                goToChat();
              },
            ),
          ),
          RevisionButtons(getCours: () => [cours]),
          const SizedBox(height: 8),
          if (cours.photos.isNotEmpty)
            SizedBox(
              height: 120,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in cours.photos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(),
                          body: InteractiveViewer(child: Center(child: MediaImage(p, fit: BoxFit.contain))),
                        ),
                      )),
                      child: ClipRRect(borderRadius: BorderRadius.circular(10), child: MediaImage(p, height: 120, width: 90)),
                    ),
                  ),
              ]),
            ),
          Card(
            color: context.sv.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${cours.matiere} · ${dateFr(cours.date)}', style: TextStyle(color: context.sv.inkMuted)),
                const SizedBox(height: 6),
                Text('À retenir : ${cours.resume}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const Divider(),
                MarkdownBody(data: cours.transcription, selectable: true),
              ]),
            ),
          ),
        ],
      )),
    );
  }
}
