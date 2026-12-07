import 'package:flutter/material.dart';

import '../main.dart' show goToChat;
import '../services/chat_controller.dart';
import '../services/programme_3e.dart';
import '../theme/sv_theme.dart';
import '../widgets/colonne.dart';

/// « Programme de 3e » : les grands sujets de chaque matière, et des boutons
/// pour creuser chacun avec l'IA (explication, fiche, quiz, exercice type brevet…).
///
/// Chaque bouton ouvre une NOUVELLE conversation avec une question toute prête :
/// seuls le chapitre et ses notions sont envoyés (pas le programme entier),
/// pour que ça coûte peu.
class ProgrammeScreen extends StatefulWidget {
  const ProgrammeScreen({super.key});
  @override
  State<ProgrammeScreen> createState() => _ProgrammeScreenState();
}

class _ProgrammeScreenState extends State<ProgrammeScreen> {
  // On se souvient de la matière choisie tant que l'appli est ouverte.
  static int _choix = 0;

  Matiere get _m => programme3e[_choix];

  /// Lance une nouvelle conversation et envoie [question] tout de suite.
  void _demander(String titre, String question) {
    final ctrl = ChatController.instance;
    if (ctrl.busy) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Attends la fin de la réponse en cours, puis réessaie.')));
      return;
    }
    ctrl.nouvelle();
    goToChat(); // retour à la discussion (on ferme cet écran)
    ctrl.envoyer(question, titre: titre);
  }

  /// Ouvre une nouvelle conversation avec un début de question à compléter.
  void _preparer(String texte) {
    final ctrl = ChatController.instance;
    if (!ctrl.busy) ctrl.nouvelle();
    goToChat();
    ctrl.preparer(texte);
  }

  // Les questions toutes prêtes. Elles disent à l'IA de faire TRAVAILLER Nanon
  // (questions une par une, correction après sa réponse) plutôt que de tout faire à sa place.
  String _contexte(Chapitre c) =>
      '« ${c.titre} » (${_m.nom}, programme de 3e, brevet 2027). Notions : ${c.notions.join(' ; ')}.';

  void _expliquer(Chapitre c) => _demander('💡 ${c.titre}',
      'Explique-moi simplement le chapitre ${_contexte(c)}\n'
      'Commence par l\'essentiel à retenir en quelques lignes, donne un exemple concret, '
      'puis pose-moi 2 petites questions pour vérifier que j\'ai compris (attends mes réponses avant de corriger).');

  void _fiche(Chapitre c) => _demander('📝 Fiche : ${c.titre}',
      'Fais-moi une fiche de révision claire et courte sur ${_contexte(c)}\n'
      'Avec : définitions, ce qu\'il faut savoir faire, un exemple type, les pièges fréquents, '
      'et 3 questions d\'auto-test (réponses cachées en fin de fiche).');

  void _quiz(Chapitre c) => _demander('🎯 Quiz : ${c.titre}',
      'Fais-moi un quiz de 5 questions sur ${_contexte(c)}\n'
      'Pose UNE seule question à la fois, attends ma réponse, corrige-la en expliquant, '
      'puis passe à la suivante. À la fin, donne-moi mon score et ce que je dois revoir.');

  void _exercice(Chapitre c) => _demander('🧩 Exercice : ${c.titre}',
      'Donne-moi un exercice type brevet sur ${_contexte(c)}\n'
      'Présente-le comme au vrai brevet (avec le barème), mais ne donne PAS la correction : '
      'je te l\'envoie quand j\'ai fini et tu me corriges question par question.');

  void _vueEnsemble() => _demander('🗺️ ${_m.nom} en 3e',
      'Fais-moi une vue d\'ensemble de ${_m.nom} en 3e (année 2026-2027) : les grands chapitres, '
      'ce qui est le plus important pour le brevet 2027, et par quoi je devrais commencer pour réviser. '
      'Chapitres : ${_m.chapitres.map((c) => c.titre).join(' ; ')}.');

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final m = _m;
    return Scaffold(
      appBar: AppBar(title: const Text('🗺️ Programme de 3e', style: TextStyle(fontWeight: FontWeight.w700))),
      body: Colonne(
        child: Column(children: [
          // Les matières, en pastilles qui défilent.
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              itemCount: programme3e.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text('${programme3e[i].emoji} ${programme3e[i].nom}'),
                selected: i == _choix,
                onSelected: (_) => setState(() => _choix = i),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              key: PageStorageKey(m.id), // chaque matière garde sa position de défilement
              padding: EdgeInsets.fromLTRB(12, 8, 12, 16 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                // En-tête de la matière : l'esprit de l'année + le brevet.
                Card(
                  color: sv.surfaceRaised,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m.emoji}  ${m.nom}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text(m.intro, style: const TextStyle(height: 1.4)),
                      if (m.brevet.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.school_outlined, size: 18, color: sv.accent),
                          const SizedBox(width: 8),
                          Expanded(child: Text(m.brevet, style: TextStyle(color: sv.inkMuted, height: 1.4, fontSize: 13.5))),
                        ]),
                      ],
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: _vueEnsemble,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Vue d\'ensemble avec l\'IA'),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 6),
                for (final c in m.chapitres) _CarteChapitre(
                  chapitre: c,
                  onExpliquer: () => _expliquer(c),
                  onFiche: () => _fiche(c),
                  onQuiz: () => _quiz(c),
                  onExercice: () => _exercice(c),
                  onQuestion: () => _preparer('Sur « ${c.titre} » (${m.nom}) : '),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
                  child: Text(
                    'D\'après les programmes officiels du collège (education.gouv.fr) et le document '
                    '« Ce que votre enfant va apprendre en 3e » (2026-2027). L\'ordre des chapitres peut '
                    'changer selon ton prof.',
                    style: TextStyle(color: sv.inkMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Un chapitre : titre et résumé ; on le déplie pour voir les notions et les boutons.
class _CarteChapitre extends StatelessWidget {
  final Chapitre chapitre;
  final VoidCallback onExpliquer, onFiche, onQuiz, onExercice, onQuestion;
  const _CarteChapitre({
    required this.chapitre,
    required this.onExpliquer,
    required this.onFiche,
    required this.onQuiz,
    required this.onExercice,
    required this.onQuestion,
  });

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    Widget bouton(String emoji, String texte, VoidCallback onTap) => ActionChip(
          avatar: Text(emoji),
          label: Text(texte),
          onPressed: onTap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        );
    return Card(
      color: sv.surfaceRaised,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(), // pas de traits quand c'est déplié
        title: Text(chapitre.titre, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(chapitre.resume, style: TextStyle(color: sv.inkMuted, fontSize: 13)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final n in chapitre.notions)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•  ', style: TextStyle(color: sv.accent, fontWeight: FontWeight.w800)),
                Expanded(child: Text(n, style: const TextStyle(height: 1.35))),
              ]),
            ),
          const SizedBox(height: 10),
          Text('Creuser avec l\'IA', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            bouton('💡', 'Explique-moi', onExpliquer),
            bouton('📝', 'Fiche', onFiche),
            bouton('🎯', 'Quiz', onQuiz),
            bouton('🧩', 'Exercice brevet', onExercice),
            bouton('❓', 'Ma question', onQuestion),
          ]),
        ],
      ),
    );
  }
}
