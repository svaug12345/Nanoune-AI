// Rubrique « Orientation » (1.9.0) : préparer l'après-3e avec l'IA.
//
// Même principe que la rubrique Langues :
// - un grand bouton pour en PARLER À VOIX HAUTE (écran vocal) ;
// - une liste d'activités : chacune ouvre une nouvelle conversation avec une consigne
//   précise (écrit) ou lance l'écran vocal (oral).
// En haut, un rappel des grandes étapes de l'année de 3e, pour se repérer.
//
// Les DATES EXACTES changent chaque année et selon l'académie : la page ne donne que
// les périodes (« 2e trimestre », « mai »…), et l'IA renvoie vers le professeur
// principal, le psychologue de l'Éducation nationale (PsyEN) et le site Onisep.

import 'package:flutter/material.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import '../widgets/colonne.dart';
import 'voice_screen.dart';

/// Repères donnés à l'IA (et à l'écran vocal) pour qu'elle parte d'informations justes.
/// Ce sont les grandes lignes nationales, qui bougent peu d'une année à l'autre.
const reperesOrientation = '''
REPÈRES SUR L'ORIENTATION APRÈS LA 3e (France, grandes lignes nationales) :
- Deux voies après la 3e :
  • la voie générale et technologique : seconde générale et technologique (2de GT), commune à tous ;
    en fin de 2de, choix entre la 1re générale (3 enseignements de spécialité, puis 2 en terminale)
    et une 1re technologique (séries STMG, STI2D, ST2S, STL, STD2A, STHR, STAV, S2TMD) ;
  • la voie professionnelle : bac professionnel en 3 ans (la 2de pro est souvent organisée par
    « famille de métiers ») ou CAP en 2 ans ; possible au lycée professionnel ou en apprentissage
    (en alternance avec une entreprise, sous contrat).
- Étapes de l'année de 3e (les dates précises sont fixées par l'académie et le collège) :
  • 2e trimestre : l'élève et sa famille donnent des intentions d'orientation provisoires ;
    le conseil de classe rend un avis provisoire ;
  • vers mai : choix définitifs et demandes d'affectation (formations et lycées, par ordre de
    préférence) dans le service en ligne Orientation / Affelnet ;
  • juin : le conseil de classe du 3e trimestre fait une proposition ; si elle correspond à la
    demande, elle devient décision d'orientation ; en cas de désaccord : dialogue avec le chef
    d'établissement, puis possibilité de faire appel ;
  • fin juin / début juillet : résultat de l'affectation, puis inscription au lycée.
- Qui peut aider : le professeur principal, le psychologue de l'Éducation nationale (PsyEN, au
  collège ou au CIO), les journées portes ouvertes des lycées, le site onisep.fr (fiches métiers
  et formations).
''';

/// Consignes communes à toutes les activités d'orientation.
/// 1.9.1 — souhait de Sébastien : Nanon est une très bonne élève, elle ne doit se mettre
/// AUCUNE barrière et comprendre que tout lui est possible. L'IA l'encourage donc à
/// viser haut et à ne fermer aucune porte, tout en partant de ce qu'elle aime.
const _cadre = 'On travaille sur mon orientation. Je suis une bonne élève : aide-moi à comprendre que tout est '
    'possible pour moi et à ne me mettre aucune barrière. Si je dis « c\'est trop dur », « ce n\'est pas pour moi » '
    'ou « il n\'y a pas de filles là-dedans », aide-moi à dépasser cette idée avec des exemples concrets. '
    'Ose me parler des parcours ambitieux (filières sélectives, classes prépa, grandes écoles, médecine, recherche, '
    'études à l\'étranger, création d\'entreprise…) et des métiers où les filles sont encore peu nombreuses, '
    'sans jamais me les imposer : tout part de ce que j\'aime, et c\'est moi qui choisis. '
    'Pose-moi une ou deux questions à la fois et écoute mes réponses ; reste concrète, avec des exemples. '
    'Pour les dates précises, les places ou les lycées de mon secteur, n\'invente rien : '
    'dis-moi de voir avec mon professeur principal, le PsyEN ou onisep.fr.';

class _Activite {
  final IconData icon;
  final String titre, sous, consigne;
  final bool oral;
  const _Activite(this.icon, this.titre, this.sous, this.consigne, {this.oral = false});
}

const _activites = [
  _Activite(Icons.self_improvement_outlined, 'Mieux me connaître', 'Mes goûts, mes qualités, ce qui me motive',
      'Aide-moi à mieux me connaître pour mon orientation : pose-moi des questions une par une sur ce que j\'aime '
      '(matières, activités, loisirs), ce qui me donne de l\'énergie ou m\'ennuie, ma façon de travailler '
      '(seule ou en équipe, dehors ou au bureau, avec les mains ou sur écran…), mes qualités. '
      'Au bout de quelques questions, fais un petit portrait de moi et propose des pistes de domaines à explorer.',
      oral: true),
  _Activite(Icons.auto_awesome_outlined, 'Rêver grand', 'Si tout était possible… (et ça l\'est !)',
      'Joue avec moi au jeu « si tout était possible » : demande-moi ce que je ferais si je n\'avais aucune limite '
      '(ni de notes, ni d\'argent, ni de « ce n\'est pas pour les filles »). À partir de mes réponses, montre-moi '
      'des métiers et des parcours, y compris les plus ambitieux, et le chemin concret pour y arriver depuis la 3e. '
      'Raconte-moi aussi un ou deux parcours inspirants de femmes qui l\'ont fait.',
      oral: true),
  _Activite(Icons.work_outline, 'Découvrir des métiers', 'À partir de tes envies',
      'Fais-moi découvrir des métiers. Demande-moi d\'abord un domaine, une passion ou un métier qui m\'intrigue. '
      'Pour chaque métier proposé : ce qu\'on y fait vraiment dans une journée, les qualités utiles, '
      'les études pour y arriver (voie générale, technologique ou professionnelle), et deux ou trois métiers voisins. '
      'Termine en me disant où trouver la fiche du métier (onisep.fr).'),
  _Activite(Icons.alt_route, 'Les voies après la 3e', 'Générale, technologique, pro, apprentissage',
      'Explique-moi simplement les voies après la 3e : seconde générale et technologique, bac pro, CAP, apprentissage. '
      'Pour chacune : à qui elle convient, à quoi ressemble une semaine, et ce qu\'on peut faire après. '
      'Fais un petit tableau pour comparer, puis demande-moi laquelle m\'attire et pourquoi.'),
  _Activite(Icons.apartment_outlined, 'Choisir un lycée', 'Options, sections, portes ouvertes',
      'Aide-moi à choisir un lycée. Demande-moi ce qui compte pour moi (options, langues, sections particulières, '
      'trajet, internat, ambiance, sport…), explique-moi ce qu\'est le lycée de secteur, puis prépare avec moi '
      'une liste de questions à poser aux journées portes ouvertes.'),
  _Activite(Icons.format_list_numbered, 'Préparer mes vœux', 'Les étapes et l\'ordre des vœux',
      'Explique-moi comment se passent les vœux d\'orientation et d\'affectation en 3e, étape par étape '
      '(intentions provisoires, vœux définitifs, conseil de classe, affectation). Aide-moi ensuite à réfléchir '
      'à l\'ordre de mes vœux : du plus souhaité au moins souhaité, sans oublier un vœu de sécurité. '
      'Rappelle-moi de vérifier les dates exactes avec mon professeur principal.'),
  _Activite(Icons.trending_up, 'Penser à la suite', 'Spécialités de 1re, bac, études',
      'Aide-moi à voir un peu plus loin que la seconde, sans me mettre la pression : comment on choisit ses '
      'spécialités en 1re (ou une série technologique), et quelles études et métiers elles ouvrent. '
      'Pars de ce que j\'aime : demande-le-moi d\'abord.'),
  _Activite(Icons.record_voice_over_outlined, 'M\'entraîner à un entretien', 'Lycée, section, apprentissage',
      'Entraîne-moi à un entretien de motivation (pour une section ou un lycée particulier, ou pour trouver '
      'un employeur en apprentissage). Demande-moi d\'abord pour quoi, puis joue le jury ou le recruteur : '
      'pose les questions une par une, et donne-moi un retour bienveillant et précis à la fin.',
      oral: true),
  _Activite(Icons.edit_note, 'Écrire ma lettre de motivation', 'Tu écris, l\'IA t\'aide à l\'améliorer',
      'Aide-moi à écrire une lettre de motivation (section, lycée, apprentissage ou stage). Ne l\'écris pas à ma place : '
      'pose-moi des questions pour trouver mes arguments, laisse-moi rédiger, puis aide-moi à l\'améliorer '
      'paragraphe par paragraphe. Commence par me demander pour quoi c\'est.'),
];

/// Les grandes étapes de l'année, affichées en haut de l'écran.
const _etapes = [
  ('2e trimestre', 'Tes intentions d\'orientation provisoires, puis l\'avis du conseil de classe'),
  ('Vers mai', 'Tes vœux définitifs : formations et lycées, par ordre de préférence'),
  ('Juin', 'Le conseil de classe propose, la décision d\'orientation est prise'),
  ('Fin juin', 'Résultat de l\'affectation, puis inscription au lycée'),
];

class OrientationScreen extends StatelessWidget {
  const OrientationScreen({super.key});

  void _lancer(BuildContext context, _Activite a) {
    final p = Settings.instance.prenom;
    // Message écrit à la 1re personne : c'est ce que Nanon voit dans la conversation.
    final consigne = '${a.consigne}\n\n$_cadre';
    if (a.oral) {
      // À l'oral : l'écran vocal reçoit la consigne et les repères en « contexte ».
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceScreen(
          consigne: consigne,
          contexte: reperesOrientation,
          titreSession: '🧭 ${a.titre}',
          accroche: 'Coucou $p ! On parle de ton orientation : ${a.titre.toLowerCase()}. Tu es prête ?',
        ),
      ));
      return;
    }
    // À l'écrit : nouvelle conversation, avec les repères au début de la demande.
    final ctrl = ChatController.instance;
    ctrl.nouvelle();
    goToChat();
    ctrl.envoyer('$consigne\n\n$reperesOrientation', titre: '🧭 ${a.titre}'); // titre court dans le menu
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Orientation')),
      body: Colonne(child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          // --- Carte « Ton année de 3e » : frise des étapes ---
          Card(
            color: sv.surfaceRaised,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.explore_outlined, color: sv.accent),
                  const SizedBox(width: 8),
                  const Text('Ton année de 3e', style: titre),
                ]),
                const SizedBox(height: 4),
                Text('Tout est possible pour toi : ose rêver grand, aucune porte n\'est fermée.',
                    style: TextStyle(color: sv.accent, fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 10),
                for (var i = 0; i < _etapes.length; i++)
                  _Etape(numero: i + 1, quand: _etapes[i].$1, quoi: _etapes[i].$2, derniere: i == _etapes.length - 1),
                const SizedBox(height: 6),
                Text('Les dates exactes sont données par ton collège. '
                    'Pour t\'aider : ton professeur principal, le psychologue de l\'Éducation nationale (PsyEN) et onisep.fr.',
                    style: TextStyle(color: sv.inkMuted, fontSize: 12.5)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _lancer(context, _activites.first),
            icon: const Icon(Icons.graphic_eq),
            label: const Text('PARLER DE MON ORIENTATION'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
          ),
          const SizedBox(height: 20),
          const Text('Ou choisis une activité', style: titre),
          const SizedBox(height: 6),
          for (final a in _activites)
            Card(
              color: sv.surfaceRaised,
              child: ListTile(
                leading: Icon(a.icon, color: sv.accent),
                title: Text(a.titre),
                subtitle: Text(a.sous),
                trailing: Text(a.oral ? '🎙️ oral' : '✍️ écrit', style: TextStyle(color: sv.inkMuted, fontSize: 12.5)),
                onTap: () => _lancer(context, a),
              ),
            ),
        ],
      )),
    );
  }
}

/// Une étape de la frise : pastille numérotée, trait vertical vers la suivante, texte.
class _Etape extends StatelessWidget {
  final int numero;
  final String quand, quoi;
  final bool derniere;
  const _Etape({required this.numero, required this.quand, required this.quoi, required this.derniere});

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    // IntrinsicHeight : le trait vertical prend la hauteur du texte d'à côté.
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: sv.teal,
            foregroundColor: sv.onTeal,
            child: Text('$numero', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          if (!derniere) Expanded(child: Container(width: 2, color: sv.line)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12, top: 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(quand, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(quoi, style: TextStyle(color: sv.inkMuted, fontSize: 13.5)),
            ]),
          ),
        ),
      ]),
    );
  }
}
