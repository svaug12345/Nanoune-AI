import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/programme.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import '../widgets/matrix.dart';
import 'voice_screen.dart';
import '../widgets/colonne.dart';

/// Premières épreuves écrites du brevet 2027 (BO spécial n° 2 du 25/08/2026 : 24, 25 et 28 juin).
final dateBrevet = DateTime(2027, 6, 24);

class Epreuve {
  final String emoji, nom, sous, programme; // programme : fichier de assets/programme
  const Epreuve(this.emoji, this.nom, this.sous, this.programme);
}

const epreuves = [
  Epreuve('📖', 'Français', 'Compréhension, grammaire, dictée, rédaction', 'francais'),
  Epreuve('📐', 'Mathématiques', 'Automatismes sans calculatrice, puis problèmes', 'maths'),
  Epreuve('🏛️', 'Histoire-géographie et EMC', 'Repères, documents, développement construit', 'histoire-geo-emc'),
  Epreuve('⚗️', 'Sciences', 'Deux disciplines sur trois : physique-chimie, SVT, technologie', 'sciences'),
];

class _Mode {
  final IconData icon;
  final String titre, sous;
  final String Function(String matiere) prompt;
  final bool oral;
  const _Mode(this.icon, this.titre, this.sous, this.prompt, {this.oral = false});
}

/// À l'oral (proposé en premier) : consignes données à l'agent vocal.
final _modesOral = [
  _Mode(Icons.record_voice_over_outlined, 'Interro type brevet', 'Le prof t\'interroge comme le jour J',
      (m) => 'Interroge-la à l\'oral sur le programme de $m de 3e, avec des questions du niveau du brevet 2027 : '
          'une question à la fois, attends sa réponse, corrige gentiment en expliquant, puis passe à la suivante. '
          'Varie les chapitres. Quand elle veut arrêter, fais un bilan : ce qu\'elle maîtrise et ce qu\'elle doit revoir.',
      oral: true),
  _Mode(Icons.bolt_outlined, 'Questions flash', 'Réponses courtes, du tac au tac',
      (m) => 'Fais-lui des questions flash à l\'oral en $m : connaissances, définitions, repères, automatismes du brevet. '
          'Questions très courtes, réponses courtes, rythme rapide. Tu dis juste ou faux en une phrase, la bonne réponse si besoin, '
          'puis la suivante. Toutes les dix questions, annonce son score.',
      oral: true),
  _Mode(Icons.school_outlined, 'Exercice guidé', 'Un exercice type, résolu ensemble',
      (m) => 'Propose-lui à l\'oral un exercice type du brevet de $m, adapté à l\'oral (énoncé court et clair). '
          'Guide-la étape par étape avec des questions et des indices, sans donner la réponse tout de suite. '
          'À la fin, récapitule la méthode à retenir.',
      oral: true),
  _Mode(Icons.lightbulb_outline, 'La méthode', 'Comment réussir l\'épreuve, expliqué à voix haute',
      (m) => 'Explique-lui à l\'oral comment réussir l\'épreuve de $m au brevet 2027 : déroulé, ce qui rapporte des points, '
          'pièges, gestion du temps. Par petits morceaux, en vérifiant qu\'elle suit, et réponds à ses questions.',
      oral: true),
];

/// À l'écrit, dans la conversation avec Claude.
final _modesEcrit = [
  _Mode(Icons.assignment_outlined, 'Sujet blanc complet', 'Comme le jour J, puis corrigé et noté',
      (m) => 'Donne-moi un sujet blanc complet de $m, inédit, au format exact de l\'épreuve du brevet 2027 '
          '(mêmes parties, même durée, même barème) et sur le programme de 3e. Présente-le comme un vrai sujet, '
          'avec la durée et le barème. Ne donne pas les réponses. Je le fais de mon côté, puis je t\'envoie mes réponses '
          '(texte ou photo de ma copie) : tu corriges partie par partie avec le barème, tu me donnes une note, '
          'puis mes points forts et ce que je dois revoir.'),
  _Mode(Icons.edit_note, 'Un exercice type', 'Un seul exercice, corrigé avec le barème',
      (m) => 'Donne-moi UN exercice type du brevet de $m (comme dans les vrais sujets), avec son barème. '
          'J\'y réponds, puis tu me corriges et tu me dis combien de points j\'aurais eus.'),
  _Mode(Icons.bolt_outlined, 'Questions flash', '10 questions rapides, une par une',
      (m) => 'Interroge-moi avec 10 questions rapides de $m sur ce qu\'il faut savoir pour le brevet '
          '(connaissances, automatismes, repères). UNE question à la fois, tu attends ma réponse, tu corriges, '
          'puis la suivante. Bilan à la fin avec les points à revoir.'),
  _Mode(Icons.lightbulb_outline, 'La méthode', 'Comment réussir cette épreuve',
      (m) => 'Explique-moi comment réussir l\'épreuve de $m au brevet : comment elle se déroule, ce qui rapporte '
          'des points, les pièges, comment gérer mon temps. Termine par un mini exemple corrigé.'),
];

/// La rubrique Brevet : s'entraîner aux épreuves écrites et simuler l'oral.
class BrevetScreen extends StatelessWidget {
  final int onglet;
  const BrevetScreen({super.key, this.onglet = 0});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return DefaultTabController(
      length: 2,
      initialIndex: onglet,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Brevet'),
          bottom: TabBar(
            // Sur ordinateur, les deux onglets restent groupés au centre au lieu de s'écarter.
            isScrollable: MediaQuery.sizeOf(context).width > largeurColonne,
            tabAlignment: MediaQuery.sizeOf(context).width > largeurColonne ? TabAlignment.center : null,
            indicatorColor: sv.accent,
            labelColor: sv.ink,
            unselectedLabelColor: sv.inkMuted,
            tabs: const [Tab(text: 'RÉVISER PAR MATIÈRE'), Tab(text: 'ORAL DU BREVET')],
          ),
        ),
        body: Colonne(child: const TabBarView(children: [_Ecrits(), _Oral()])),
      ),
    );
  }
}

/// Compte à rebours façon terminal.
class _CompteARebours extends StatelessWidget {
  const _CompteARebours();
  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final j = dateBrevet.difference(DateTime.now()).inDays;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: sv.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: sv.line),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('> brevet_2027', style: GoogleFonts.jetBrainsMono(fontSize: 13, color: sv.accent)),
            const SizedBox(height: 4),
            GlitchText(j > 0 ? 'J-$j' : 'C\'est le moment !',
                style: GoogleFonts.jetBrainsMono(fontSize: 34, fontWeight: FontWeight.w800, color: sv.ink)),
            Text('avant les épreuves écrites (24 juin 2027)', style: TextStyle(color: sv.inkMuted, fontSize: 13)),
          ]),
        ),
        Text('🎓', style: TextStyle(fontSize: 44, shadows: [Shadow(color: sv.accent, blurRadius: 18)])),
      ]),
    );
  }
}

class _Ecrits extends StatelessWidget {
  const _Ecrits();

  void _lancer(BuildContext context, _Mode mode, Epreuve e) {
    Navigator.of(context).pop(); // ferme le choix du mode
    final prompt = mode.prompt(e.nom.toLowerCase().startsWith('sciences') ? 'sciences' : e.nom.toLowerCase());
    if (mode.oral) {
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceScreen(
          consigne: prompt,
          contexte: Programme.get(e.programme),
          titreSession: '${mode.titre} : ${e.nom}',
          accroche: 'Salut ${Settings.instance.prenom} ! ${mode.titre} en ${e.nom.toLowerCase()}, pour le brevet. Tu es prête ? On y va.',
        ),
      ));
      return;
    }
    final ctrl = ChatController.instance;
    // Sujet blanc, exercice type… : on joint les règles du brevet et le programme de la matière.
    ctrl.nouvelle(avecDocs: ['brevet', e.programme]);
    goToChat();
    ctrl.envoyer(prompt);
  }

  void _choisir(BuildContext context, Epreuve e) {
    final sv = context.sv;
    var oral = true; // l'oral est proposé par défaut
    showModalBottomSheet(
      context: context,
      backgroundColor: sv.surfaceRaised,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Text('${e.emoji}  ${e.nom}', style: Theme.of(context).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, icon: Icon(Icons.graphic_eq), label: Text('À L\'ORAL')),
                  ButtonSegment(value: false, icon: Icon(Icons.edit_outlined), label: Text('À L\'ÉCRIT')),
                ],
                selected: {oral},
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: sv.teal,
                  selectedForegroundColor: sv.onTeal,
                  minimumSize: const Size.fromHeight(48),
                ),
                onSelectionChanged: (v) => setSheet(() => oral = v.first),
              ),
            ),
            const SizedBox(height: 8),
            for (final m in oral ? _modesOral : _modesEcrit)
              ListTile(
                leading: Icon(m.icon, color: sv.accent),
                title: Text(m.titre, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(m.sous),
                trailing: oral ? Icon(Icons.mic, color: sv.accent, size: 20) : null,
                onTap: () => _lancer(sheet, m, e),
              ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.of(context).viewPadding.bottom), children: [
      const _CompteARebours(),
      const SizedBox(height: 20),
      Text('Choisis une matière : tu réviseras à l\'oral ou à l\'écrit', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      for (final e in epreuves)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Text(e.emoji, style: const TextStyle(fontSize: 28)),
              title: Text(e.nom, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(e.sous),
              trailing: Icon(Icons.chevron_right, color: sv.inkMuted),
              onTap: () => _choisir(context, e),
            ),
          ),
        ),
    ]);
  }
}

class _Oral extends StatefulWidget {
  const _Oral();
  @override
  State<_Oral> createState() => _OralState();
}

class _OralState extends State<_Oral> {
  final sujet = TextEditingController();
  final notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      sujet.text = p.getString('oral_sujet') ?? '';
      notes.text = p.getString('oral_notes') ?? '';
    });
  }

  Future<void> _sauver() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('oral_sujet', sujet.text.trim());
    await p.setString('oral_notes', notes.text.trim());
  }

  String get _contexte => '''SUJET DE L'ORAL DE ${Settings.instance.prenom.toUpperCase()} : ${sujet.text.trim().isEmpty ? '(pas encore précisé : demande-lui son sujet avant de commencer)' : sujet.text.trim()}

SES NOTES / SON PLAN :
${notes.text.trim().isEmpty ? '(aucune note fournie)' : notes.text.trim()}

RÈGLES ET GRILLE DE L'ORAL DU BREVET :
${Programme.get('oral-brevet')}''';

  Future<void> _simulation() async {
    await _sauver();
    if (!mounted) return;
    final prenom = Settings.instance.prenom;
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => VoiceScreen(
        contexte: _contexte,
        titreSession: 'Oral blanc : ${sujet.text.trim().isEmpty ? 'brevet' : sujet.text.trim()}',
        consigne: 'SIMULATION DE L\'ORAL DU BREVET. Tu joues le jury (deux professeurs bienveillants mais exigeants), '
            'en suivant le déroulé officiel décrit dans le contexte. '
            '1) Exposé : laisse $prenom présenter son sujet sans l\'interrompre, pendant la durée officielle ; '
            'si elle bloque longtemps, encourage-la en une phrase. '
            '2) Entretien : pose des questions une par une sur son sujet, sa démarche, ce qu\'elle a appris, '
            'ses choix, les liens avec le programme ; relance si la réponse est courte. '
            '3) Quand l\'entretien est fini (ou si elle le demande), sors du rôle de jury et fais un retour : '
            'ce qui était réussi, ce qu\'il faut améliorer, une note estimée selon la grille officielle, et 3 conseils précis. '
            'Parle naturellement, phrases courtes, comme un vrai jury.',
        accroche: 'Bonjour $prenom, installe-toi. Nous sommes ton jury pour l\'oral du brevet. '
            'Quand tu es prête, présente-nous ton sujet. Nous t\'écoutons sans t\'interrompre.',
      ),
    ));
  }

  void _chat(String prompt) async {
    await _sauver();
    final ctrl = ChatController.instance;
    ctrl.nouvelle(avecDocs: ['oral-brevet']); // règles et grille de l'oral
    goToChat();
    ctrl.envoyer('$prompt\n\nMon sujet d\'oral : ${sujet.text.trim().isEmpty ? '(je ne l\'ai pas encore choisi)' : sujet.text.trim()}'
        '${notes.text.trim().isEmpty ? '' : '\nMes notes :\n${notes.text.trim()}'}');
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.of(context).viewPadding.bottom), children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: sv.tealSoft, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🎤 L\'oral du brevet', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(oralResume, style: const TextStyle(height: 1.45)),
        ]),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: sujet,
        onChanged: (_) => _sauver(),
        decoration: const InputDecoration(labelText: 'Le sujet de mon oral', hintText: 'ex. Mon stage en entreprise, un projet EPI…'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: notes,
        onChanged: (_) => _sauver(),
        minLines: 3,
        maxLines: 8,
        decoration: const InputDecoration(labelText: 'Mon plan ou mes notes (facultatif)', alignLabelWithHint: true),
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _simulation,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
        icon: const Icon(Icons.graphic_eq),
        label: const Text('SIMULATION AVEC LE JURY'),
      ),
      const SizedBox(height: 6),
      Text('À voix haute : exposé, questions du jury, puis retour et note estimée.',
          textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 18),
      Text('Préparer à l\'écrit', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 6),
      for (final (icon, titre, prompt) in [
        (Icons.account_tree_outlined, 'Construire mon plan', 'Aide-moi à construire le plan de mon oral du brevet, partie par partie, en respectant la durée de l\'exposé. Pose-moi des questions pour m\'aider à trouver quoi dire.'),
        (Icons.help_outline, 'Les questions du jury', 'Quelles questions le jury de l\'oral du brevet peut-il me poser sur mon sujet ? Donne-m\'en 12, classées par type, avec pour chacune une piste de bonne réponse.'),
        (Icons.spellcheck, 'Améliorer mon exposé', 'Je vais t\'envoyer le texte de mon exposé (ou une photo). Dis-moi ce qui est bien, ce qu\'il faut améliorer selon la grille de l\'oral du brevet, et propose une version plus fluide à dire à l\'oral.'),
      ])
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(icon, color: sv.accent),
            title: Text(titre, style: const TextStyle(fontWeight: FontWeight.w700)),
            trailing: Icon(Icons.chevron_right, color: sv.inkMuted),
            onTap: () => _chat(prompt),
          ),
        ),
    ]);
  }
}

/// Résumé affiché en haut de l'onglet Oral.
const oralResume = 'Seule : 15 minutes, soit environ 5 minutes d\'exposé sans être interrompue, puis 10 minutes d\'entretien avec le jury. '
    'Noté sur 20 (8 points pour l\'expression orale, 12 pour la maîtrise du sujet), coefficient 2. '
    'Entraîne-toi ici en conditions réelles, à voix haute.';
