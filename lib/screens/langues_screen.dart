import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/programme.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import 'voice_screen.dart';
import '../widgets/colonne.dart';

class Langue {
  final String code, drapeau, nom, adjectif; // adjectif : « l'anglais »
  final String bonjour; // accroche dans la langue
  const Langue(this.code, this.drapeau, this.nom, this.adjectif, this.bonjour);
}

const langues = [
  Langue('en', '🇬🇧', 'Anglais', 'l\'anglais', 'Hi {p}! Ready to practise some English? What would you like to talk about?'),
  Langue('de', '🇩🇪', 'Allemand', 'l\'allemand', 'Hallo {p}! Bist du bereit, ein bisschen Deutsch zu üben? Worüber möchtest du sprechen?'),
  Langue('es', '🇪🇸', 'Espagnol', 'l\'espagnol', '¡Hola {p}! ¿Lista para practicar un poco de español? ¿De qué quieres hablar?'),
];

/// Part de langue étrangère dans l'échange.
class Dosage {
  final String titre, sous;
  final String Function(Langue l) consigne;
  final bool immersion; // l'agent écoute et parle d'abord dans la langue
  const Dosage(this.titre, this.sous, this.consigne, {this.immersion = false});
}

final dosages = [
  Dosage('Surtout en français', 'Pour démarrer en douceur',
      (l) => 'Parle surtout en français : explique en français, et fais-la pratiquer ${l.adjectif} avec des phrases courtes '
          '(mots, expressions, petites phrases qu\'elle répète ou qu\'elle construit).'),
  Dosage('Moitié-moitié', 'Les explications en français, l\'échange en ${'langue'}',
      (l) => 'Mélange : la conversation et les exercices en ${l.nom.toLowerCase()}, les explications et les corrections en français.'),
  Dosage('Tout dans la langue', 'Immersion, le français seulement si tu es perdue',
      (l) => 'Immersion : parle uniquement en ${l.nom.toLowerCase()}, simplement. Ne repasse en français que si elle le demande '
          'ou si elle est vraiment perdue.',
      immersion: true),
];

class _Activite {
  final IconData icon;
  final String titre, sous;
  final String Function(Langue l) consigne;
  final bool oral;
  const _Activite(this.icon, this.titre, this.sous, this.consigne, {this.oral = true});
}

final _activites = [
  _Activite(Icons.forum_outlined, 'Conversation libre', 'On parle de ce que tu veux',
      (l) => 'Conversation libre en ${l.nom.toLowerCase()} : demande-lui de quoi elle a envie de parler (sa journée, ses passions, '
          'ses séries, ses projets) et fais-la parler le plus possible.'),
  _Activite(Icons.theater_comedy_outlined, 'Jeu de rôle', 'Restaurant, gare, correspondant, magasin…',
      (l) => 'Jeu de rôle en ${l.nom.toLowerCase()} : propose-lui trois situations de la vie courante (par exemple au restaurant, '
          'à la gare, accueillir un correspondant), laisse-la choisir, puis joue la scène avec elle. Rejoue-la en plus difficile si elle réussit.'),
  _Activite(Icons.record_voice_over_outlined, 'Préparer une présentation', 'Se présenter, raconter, décrire',
      (l) => 'Aide-la à préparer une petite présentation orale en ${l.nom.toLowerCase()} (se présenter, raconter un voyage, '
          'décrire sa famille ou un projet, selon ce qu\'elle choisit). Construisez-la ensemble phrase par phrase, puis '
          'fais-la la redire d\'un trait et donne-lui un retour.'),
  _Activite(Icons.style_outlined, 'Vocabulaire', 'Un thème, des mots, des petites phrases',
      (l) => 'Travail de vocabulaire en ${l.nom.toLowerCase()} : demande-lui un thème (ou propose-en un du programme de 3e), '
          'fais-lui découvrir une dizaine de mots utiles, puis fais-la les réutiliser dans des phrases. Interroge-la à la fin.'),
  _Activite(Icons.spellcheck, 'Corriger mon texte', 'Tu écris, l\'IA t\'aide à te corriger',
      (l) => 'Je vais t\'écrire un texte en ${l.nom.toLowerCase()} (ou t\'envoyer une photo). Ne le corrige pas à ma place : '
          'souligne les erreurs une par une avec un indice, laisse-moi les corriger moi-même, puis explique la règle. '
          'Termine par la version corrigée et deux ou trois tournures plus naturelles. Commence par me demander mon texte.',
      oral: false),
  _Activite(Icons.menu_book_outlined, 'Comprendre une règle', 'Grammaire, conjugaison, à l\'écrit',
      (l) => 'Aide-moi à comprendre un point de grammaire ou de conjugaison en ${l.nom.toLowerCase()}. Demande-moi d\'abord '
          'lequel (ou propose ceux du programme de 3e), puis explique avec des exemples simples, et fais-moi faire '
          'quelques petits exercices un par un.',
      oral: false),
];

/// Coach de langues : anglais, allemand, espagnol, à l'oral ou à l'écrit.
class LanguesScreen extends StatefulWidget {
  const LanguesScreen({super.key});
  @override
  State<LanguesScreen> createState() => _LanguesScreenState();
}

class _LanguesScreenState extends State<LanguesScreen> {
  int langue = 0, dosage = 1;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() {
          langue = (p.getInt('langue') ?? 0).clamp(0, langues.length - 1);
          dosage = (p.getInt('langue_dosage') ?? 1).clamp(0, dosages.length - 1);
        });
      }
    });
  }

  Future<void> _garder() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('langue', langue);
    await p.setInt('langue_dosage', dosage);
  }

  void _lancer(_Activite a) {
    final l = langues[langue];
    final d = dosages[dosage];
    final p = Settings.instance.prenom;
    final consigne = 'SÉANCE DE LANGUE : coach de ${l.nom.toLowerCase()}. ${a.consigne(l)}\n'
        'Dosage choisi : ${d.titre}. ${d.consigne(l)} Si elle demande plus ou moins de français pendant la séance, adapte-toi.';
    if (a.oral) {
      Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceScreen(
          consigne: consigne,
          contexte: 'Programme de langues vivantes de 3e (cycle 4) :\n${Programme.get('autres-matieres')}',
          titreSession: '${l.drapeau} ${a.titre} (${l.nom.toLowerCase()})',
          langue: d.immersion ? l.code : null,
          accroche: d.immersion
              ? l.bonjour.replaceAll('{p}', p)
              : 'Coucou $p ! On travaille ${l.adjectif}. ${a.titre} : tu es prête ? ${l.bonjour.replaceAll('{p}', p).split('!').first} !',
        ),
      ));
      return;
    }
    final ctrl = ChatController.instance;
    ctrl.nouvelle();
    goToChat();
    ctrl.envoyer(consigne.replaceFirst('SÉANCE DE LANGUE : coach', 'Sois mon coach'));
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Langues')),
      body: Colonne(child: ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          const Text('Quelle langue ?', style: titre),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (var i = 0; i < langues.length; i++)
                ButtonSegment(value: i, label: Text('${langues[i].drapeau} ${langues[i].nom}')),
            ],
            selected: {langue},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              setState(() => langue = s.first);
              _garder();
            },
          ),
          const SizedBox(height: 20),
          const Text('Combien de français ?', style: titre),
          const SizedBox(height: 4),
          RadioGroup<int>(
            groupValue: dosage,
            onChanged: (v) {
              setState(() => dosage = v!);
              _garder();
            },
            child: Column(children: [
              for (var i = 0; i < dosages.length; i++)
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  value: i,
                  title: Text(dosages[i].titre),
                  subtitle: Text(i == 1
                      ? 'Les explications en français, l\'échange en ${langues[langue].nom.toLowerCase()}'
                      : dosages[i].sous),
                ),
            ]),
          ),
          Text('Tu peux aussi changer en cours de route : dis-le simplement au coach.',
              style: TextStyle(color: sv.inkMuted, fontSize: 13)),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _lancer(_activites.first),
            icon: const Icon(Icons.graphic_eq),
            label: Text('PARLER EN ${langues[langue].nom.toUpperCase()}'),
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
                onTap: () => _lancer(a),
              ),
            ),
        ],
      )),
    );
  }
}
