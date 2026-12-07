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


  /// Couleur propre à chaque matière (bandeau, numéros, liserés des cartes).
  static const _couleurs = <String, Color>{
    'maths': Color(0xFF4F8DF7),
    'francais': Color(0xFFE5677F),
    'histoire': Color(0xFFE0A33B),
    'geo': Color(0xFF3FB27F),
    'emc': Color(0xFF9B7BEA),
    'pc': Color(0xFFF07F45),
    'svt': Color(0xFF8CC63F),
    'techno': Color(0xFF3EC1D3),
    'langues': Color(0xFF2EC4B6),
    'arts': Color(0xFFE76FB4),
    'methodes': Color(0xFFF2C94C),
  };

  /// Ouvre la fiche d'un chapitre : ses notions et les 5 façons de le creuser avec l'IA.
  /// Sur ordinateur : une fenêtre au centre ; sur téléphone : une feuille qui monte du bas.
  void _ouvrirChapitre(Chapitre c, int numero, Color couleur) {
    final m = _m;
    final contenu = _FicheChapitre(
      matiere: m,
      chapitre: c,
      numero: numero,
      couleur: couleur,
      // On ferme la fiche AVANT de lancer la conversation.
      action: (f) {
        Navigator.of(context, rootNavigator: true).pop();
        f();
      },
      onExpliquer: () => _expliquer(c),
      onFiche: () => _fiche(c),
      onQuiz: () => _quiz(c),
      onExercice: () => _exercice(c),
      onQuestion: () => _preparer('Sur « ${c.titre} » (${m.nom}) : '),
    );
    if (MediaQuery.sizeOf(context).width >= 700) {
      showDialog(
        context: context,
        useRootNavigator: true,
        builder: (_) => Dialog(
          backgroundColor: context.sv.surfaceRaised,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: contenu),
        ),
      );
    } else {
      showModalBottomSheet(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: context.sv.surfaceRaised,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => contenu,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final m = _m;
    final couleur = _couleurs[m.id] ?? sv.accent;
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
                selectedColor: (_couleurs[programme3e[i].id] ?? sv.accent).withValues(alpha: 0.28),
                onSelected: (_) => setState(() => _choix = i),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              key: PageStorageKey(m.id), // chaque matière garde sa position de défilement
              padding: EdgeInsets.fromLTRB(12, 8, 12, 16 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                _Bandeau(matiere: m, couleur: couleur),
                const SizedBox(height: 14),
                // Les chapitres en cartes : 1, 2 ou 3 colonnes selon la largeur.
                LayoutBuilder(builder: (context, box) {
                  final colonnes = box.maxWidth >= 860 ? 3 : (box.maxWidth >= 520 ? 2 : 1);
                  const ecart = 12.0;
                  final largeur = (box.maxWidth - ecart * (colonnes - 1)) / colonnes;
                  return Wrap(spacing: ecart, runSpacing: ecart, children: [
                    for (var i = 0; i < m.chapitres.length; i++)
                      SizedBox(
                        width: largeur,
                        child: _CarteChapitre(
                          chapitre: m.chapitres[i],
                          numero: i + 1,
                          couleur: couleur,
                          onTap: () => _ouvrirChapitre(m.chapitres[i], i + 1, couleur),
                        ),
                      ),
                  ]);
                }),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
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

/// Bandeau coloré en haut de la matière : grand emoji, nom, esprit de l'année, brevet.
class _Bandeau extends StatelessWidget {
  final Matiere matiere;
  final Color couleur;
  const _Bandeau({required this.matiere, required this.couleur});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final m = matiere;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [couleur.withValues(alpha: 0.32), sv.surfaceRaised],
        ),
        border: Border.all(color: couleur.withValues(alpha: 0.35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(m.emoji, style: const TextStyle(fontSize: 44)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.nom, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${m.chapitres.length} grands sujets à explorer',
                style: TextStyle(color: couleur, fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 8),
            Text(m.intro, style: const TextStyle(height: 1.4)),
            if (m.brevet.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: sv.surface.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.school_outlined, size: 18, color: couleur),
                  const SizedBox(width: 8),
                  Expanded(child: Text(m.brevet, style: TextStyle(color: sv.inkMuted, height: 1.4, fontSize: 13))),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// Un chapitre en carte : grand numéro coloré, titre, résumé, aperçu des notions.
/// Toucher la carte ouvre sa fiche (notions complètes + boutons pour creuser).
class _CarteChapitre extends StatefulWidget {
  final Chapitre chapitre;
  final int numero;
  final Color couleur;
  final VoidCallback onTap;
  const _CarteChapitre({required this.chapitre, required this.numero, required this.couleur, required this.onTap});

  @override
  State<_CarteChapitre> createState() => _CarteChapitreState();
}

class _CarteChapitreState extends State<_CarteChapitre> {
  bool _survol = false; // sur ordinateur : la carte s'éclaire et monte un peu au survol

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final c = widget.chapitre;
    final coul = widget.couleur;
    return MouseRegion(
      onEnter: (_) => setState(() => _survol = true),
      onExit: (_) => setState(() => _survol = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        transform: Matrix4.translationValues(0, _survol ? -3 : 0, 0),
        height: 196,
        decoration: BoxDecoration(
          color: sv.surfaceRaised,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _survol ? coul.withValues(alpha: 0.7) : sv.line),
          boxShadow: _survol ? [BoxShadow(color: coul.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))] : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: widget.onTap,
            child: Stack(children: [
              // Liseré de couleur à gauche.
              Positioned(
                left: 0,
                top: 16,
                bottom: 16,
                child: Container(width: 4, decoration: BoxDecoration(color: coul, borderRadius: BorderRadius.circular(4))),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(widget.numero.toString().padLeft(2, '0'),
                        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: coul.withValues(alpha: 0.85), height: 1)),
                    const Spacer(),
                    Text('${c.notions.length} notions', style: TextStyle(color: sv.inkMuted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 8),
                  Text(c.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 1.25)),
                  const SizedBox(height: 4),
                  Text(c.resume, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: sv.inkMuted, fontSize: 13, height: 1.3)),
                  const Spacer(),
                  // Aperçu : les deux premières notions en petites pastilles.
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final n in c.notions.take(2))
                      Container(
                        constraints: const BoxConstraints(maxWidth: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: coul.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                        child: Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: sv.ink)),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(Icons.auto_awesome, size: 15, color: coul),
                    const SizedBox(width: 6),
                    Text('Creuser avec l\'IA', style: TextStyle(color: coul, fontWeight: FontWeight.w700, fontSize: 13)),
                    const Spacer(),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: _survol ? coul : sv.inkMuted),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La fiche d'un chapitre : toutes les notions + les 5 boutons pour creuser avec l'IA.
class _FicheChapitre extends StatelessWidget {
  final Matiere matiere;
  final Chapitre chapitre;
  final int numero;
  final Color couleur;
  final void Function(VoidCallback) action; // ferme la fiche puis lance l'action
  final VoidCallback onExpliquer, onFiche, onQuiz, onExercice, onQuestion;
  const _FicheChapitre({
    required this.matiere,
    required this.chapitre,
    required this.numero,
    required this.couleur,
    required this.action,
    required this.onExpliquer,
    required this.onFiche,
    required this.onQuiz,
    required this.onExercice,
    required this.onQuestion,
  });

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final c = chapitre;
    Widget tuile(String emoji, String titre, String sousTitre, VoidCallback f) => InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => action(f),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: sv.line),
              color: sv.surface.withValues(alpha: 0.5),
            ),
            child: Row(children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(sousTitre, style: TextStyle(color: sv.inkMuted, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: couleur.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
              child: Text('${matiere.emoji} ${matiere.nom} · chapitre $numero',
                  style: TextStyle(color: couleur, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(c.titre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.2)),
          const SizedBox(height: 4),
          Text(c.resume, style: TextStyle(color: sv.inkMuted)),
          const SizedBox(height: 16),
          Text('Ce qu\'il faut savoir', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          for (final n in c.notions)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 10),
                  child: Container(width: 7, height: 7, decoration: BoxDecoration(color: couleur, shape: BoxShape.circle)),
                ),
                Expanded(child: Text(n, style: const TextStyle(height: 1.35))),
              ]),
            ),
          const SizedBox(height: 14),
          Text('Creuser avec l\'IA', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            final deux = box.maxWidth >= 420;
            final w = deux ? (box.maxWidth - 10) / 2 : box.maxWidth;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(width: w, child: tuile('💡', 'Explique-moi', 'L\'essentiel + 2 questions', onExpliquer)),
              SizedBox(width: w, child: tuile('📝', 'Fiche', 'À garder pour réviser', onFiche)),
              SizedBox(width: w, child: tuile('🎯', 'Quiz', '5 questions, une à la fois', onQuiz)),
              SizedBox(width: w, child: tuile('🧩', 'Exercice brevet', 'Comme le jour J', onExercice)),
              SizedBox(width: w, child: tuile('❓', 'Ma question', 'Je demande ce que je veux', onQuestion)),
            ]);
          }),
        ]),
      ),
    );
  }
}
