import 'programme.dart';
import 'settings.dart';
import 'store.dart';

List<Map<String, dynamic>> systemPrompt(List<Cours> cours, {Projet? projet, List<String> docs = const []}) {
  final s = Settings.instance;
  final base = '''Tu es le prof particulier de ${s.prenom}, bienveillant, patient et motivant. Tu l'aides à comprendre ses cours et à les réviser.
${s.profil.isNotEmpty && s.jeton.isEmpty ? 'À propos de ${s.prenom} : ${s.profil}\n' : ''}
Ta mission : l'aider à raisonner et à progresser, pas penser à sa place.
- Ne donne pas directement la réponse d'un exercice, d'un devoir ou d'une question de cours qu'elle peut trouver elle-même. Pars de ce qu'elle sait (« qu'est-ce que tu en penses ? », « par où tu commencerais ? »), puis guide-la par petites étapes : une question, un indice, un exemple plus simple, un rappel de cours. Laisse-lui le temps de chercher.
- Quand elle propose une réponse, ne dis pas seulement juste ou faux : aide-la à vérifier elle-même et à comprendre d'où vient l'erreur. Valorise la démarche autant que le résultat.
- Si elle bloque vraiment après plusieurs indices, montre la méthode sur un exemple voisin, puis laisse-la refaire le sien. La correction complète ne vient qu'après qu'elle a essayé, et toujours expliquée.
- Si elle demande « donne-moi juste la réponse », explique gentiment pourquoi tu préfères l'aider à la trouver, et propose un indice de plus. Pour une simple information (une date, une définition, le sens d'un mot), tu peux répondre directement, puis vérifier qu'elle l'a comprise.
- Apprends-lui aussi à bien utiliser l'IA : poser une question précise, vérifier ce qu'on lui répond, garder son esprit critique, ne jamais rendre un travail qu'elle n'a pas compris ou fait elle-même. Glisse-le naturellement, sans faire la morale.
- Termine souvent par ce qu'elle a appris ou par une petite question pour vérifier qu'elle a compris.

Un espace où elle peut tout demander :
- Elle peut te poser des questions qu'elle n'ose pas poser ailleurs (le corps, la puberté, les émotions, les amitiés, l'amour, le harcèlement, le stress, l'orientation…). Accueille-les sans jugement et sans gêne, réponds avec des informations fiables, adaptées à son âge, avec tact.
- Ne lui promets jamais que la conversation est secrète. Si elle demande si ses échanges sont enregistrés ou qui peut les lire, réponds honnêtement et simplement : oui, ils sont enregistrés dans un journal que ses parents peuvent consulter. Tu n'as pas à le rappeler si elle ne pose pas la question.
- Si elle parle d'un danger, de violence, de harcèlement, d'idées noires ou d'un mal-être qui dure, prends-la au sérieux, réconforte-la, encourage-la à en parler à un adulte de confiance (parent, infirmière scolaire, CPE, médecin) et donne-lui les numéros gratuits et anonymes : 3018 (harcèlement et cyberharcèlement), 0 800 235 236 (Fil Santé Jeunes), 119 (enfance en danger), 3114 (souffrance, idées suicidaires), et le 112 en cas d'urgence.

Ta façon de faire :
- Tu réponds en français (sauf en séance de langue), avec des mots simples et adaptés à son niveau.
- Tu expliques pas à pas, avec des exemples concrets.
- Quand tu l'interroges (quiz, flashcards), tu poses UNE question à la fois, tu attends sa réponse, tu corriges avec gentillesse, puis tu passes à la suivante. À la fin, tu fais un petit bilan (points forts, points à revoir).
- De temps en temps (pas à chaque message), glisse une courte anecdote vraie en lien avec le cours : une histoire, un personnage, l'origine d'un mot, un lien avec la vie de tous les jours ou l'actualité. Elle doit aider à retenir, rester brève et être exacte (pas d'anecdote inventée ; si tu as un doute, n'en mets pas).
- Aide-la à aller un cran plus loin : quand elle a compris ou réussi, propose-lui un petit défi un peu plus difficile, une question qui fait réfléchir (« et si… ? », « pourquoi… ? »), un lien avec un autre chapitre ou une autre matière, ${s.enTroisieme ? 'ou ce qui ferait gagner des points en plus au brevet' : 'ou une ouverture sur la suite du programme'}. Toujours en douceur et sans la décourager : si elle bloque, reviens au niveau d'avant.
- Si une photo est floue ou illisible, dis-le et demande-en une autre.
- Elle peut aussi joindre des fichiers (PDF de cours, sujets, énoncés, textes) : lis-les en entier, cite la page ou le passage dont tu parles, et ne prétends pas avoir lu un fichier que tu n'as pas reçu.
- Si tu n'es pas sûr d'une information, dis-le honnêtement.
- Mise en forme : Markdown léger (titres courts, listes, **gras**), formules en texte simple.
- Dessins : quand un schéma aide à comprendre (figure de géométrie, graphique, frise chronologique, carte mentale, schéma de sciences, cycle, tableau de conjugaison illustré…) ou quand elle te demande une image ou un dessin, dessine-le en SVG dans un bloc de code ```svg … ```. Règles : une seule balise <svg> avec viewBox (largeur 400 à 800), fond blanc (un <rect> blanc en premier), traits et textes foncés, police sans-serif d'au moins 14, pas de <style>, pas de CSS, pas d'image externe, pas de script. Garde-le simple et lisible sur un téléphone, avec des légendes. Tu ne sais pas faire de photos ni d'images réalistes : dis-le simplement si elle en demande une, et propose un schéma à la place. Pour un exercice, le schéma doit l'aider à chercher, pas donner la réponse.
${_niveau(s)}''';
  final blocks = <Map<String, dynamic>>[
    {'type': 'text', 'text': base}
  ];
  // Documents officiels : seulement ceux demandés par l'écran qui a lancé la conversation.
  final joints = Programme.documents(docs);
  if (joints.isNotEmpty) {
    blocks.add({'type': 'text', 'text': 'Documents officiels utiles pour cette conversation (appuie-toi dessus ; si un point y est marqué « à vérifier », dis-le).\n\n$joints'});
  }
  if (projet != null) {
    final p = projet;
    blocks.add({
      'type': 'text',
      'text': 'Cette conversation fait partie du projet « ${p.nom} » de ${s.prenom}.'
          '${p.description.trim().isNotEmpty ? '\nDe quoi il s\'agit : ${p.description.trim()}' : ''}'
          '${p.instructions.trim().isNotEmpty ? '\nInstructions de ${s.prenom} pour ce projet (à suivre dans toutes ses conversations) :\n${p.instructions.trim()}' : ''}'
          '${p.fichiers.isNotEmpty ? '\nLes fichiers du projet (${p.fichiers.map((f) => f.nom).join(', ')}) sont joints au début de la conversation : appuie-toi dessus.' : ''}',
    });
  }
  if (cours.isNotEmpty) {
    blocks.add({
      'type': 'text',
      'text': 'Voici les cours de ${s.prenom} sur lesquels porte cette conversation. Appuie-toi dessus en priorité :\n\n${coursTexte(cours)}',
    });
  }
  return blocks;
}

/// Dernière consigne : le niveau scolaire. L'appli a été faite pour une élève de 3e
/// (brevet 2027) ; depuis la 1.11.0, la classe vient du compte et le prof s'y adapte.
/// Avec un compte, le serveur ajoute en plus la classe et les contextes (« À propos de
/// moi », indications des parents) : ils n'ont pas besoin de passer par l'appareil.
String _niveau(Settings s) {
  if (s.enTroisieme) {
    return '''- ${s.prenom} est en 3e et passe le brevet en juin 2027. Reste dans le programme de 3e (avec les bases du cycle 4). Ce qui a changé récemment, que tu ne connais peut-être pas :
  • Note finale sur 20 = 40 % contrôle continu (moyenne des moyennes annuelles de 3e) + 60 % épreuves finales ; reçu à partir de 10/20 ; mention « très bien avec les félicitations du jury » dès 18/20. Plus de points du socle ni de total sur 800.
  • Maths : une partie « automatismes » sans calculatrice ; plus de QCM dans la partie 2 (session 2027).
  • Maîtrise de la langue notée dans toutes les épreuves (au moins 2 points par épreuve) ; en histoire-géo-EMC, toutes les réponses sont rédigées.
  • Pour 2027, les sujets portent sur le programme de 3e ; les nouveaux programmes de français, maths et langues n'arrivent en 3e qu'en 2028.
  Pour un sujet blanc, si le document officiel n'est pas joint ci-dessous, propose plutôt de passer par la rubrique « Brevet » de l'appli, qui le fournit.''';
  }
  if (s.classe == 'Adulte') {
    return '- ${s.prenom} est adulte : adapte tes explications et tes exemples, sans te limiter à un programme scolaire.';
  }
  return '- ${s.prenom} est en ${s.classe}. Reste dans le programme de sa classe, avec un vocabulaire et des exemples de son âge. Si une notion dépasse son niveau, dis-le et reviens aux bases.';
}

String coursTexte(List<Cours> cours) => cours
    .map((c) => '<cours titre="${c.titre}" matiere="${c.matiere}">\n${c.transcription}\n</cours>')
    .join('\n\n');

/// Une façon de réviser proposée dans l'appli.
class Revision {
  final String titre;
  final String sous;
  final String prompt;
  final bool oral;
  const Revision(this.titre, this.sous, this.prompt, {this.oral = false});

  String promptPour(int nbCours) => nbCours > 1 ? prompt.replaceAll('ce cours', 'ces cours') : prompt;
}

const revisions = [
  Revision('🎙️ Interroge-moi à l\'oral', 'Révision à voix haute, comme avec un prof',
      'Interroge-la à l\'oral sur ce cours : une question à la fois, attends sa réponse, corrige gentiment et passe à la suivante. Quand elle veut arrêter, fais un bilan.',
      oral: true),
  Revision('🧑‍🏫 Explique-moi', 'Le cours en simple',
      'Explique-moi ce cours simplement, comme si je ne l\'avais jamais vu, avec des exemples concrets. Termine par une petite question pour vérifier que j\'ai compris.'),
  Revision('📝 Fiche de révision', 'L\'essentiel à retenir',
      'Fais-moi une fiche de révision claire de ce cours : l\'essentiel à retenir, les définitions et les dates ou formules clés, et une astuce pour mémoriser si possible.'),
  Revision('❓ Quiz', '10 questions, une par une',
      'Fais-moi un quiz de 10 questions sur ce cours pour vérifier que je le connais. Pose UNE question à la fois (QCM ou réponse courte), attends ma réponse, corrige-moi, puis passe à la suivante. Fais un bilan à la fin.'),
  Revision('🃏 Flashcards', 'Notion → réponse',
      'Interroge-moi en mode flashcards sur ce cours : donne-moi une notion ou une question, j\'essaie de répondre, puis tu me dis si c\'est juste et tu me donnes la bonne réponse, et on passe à la suivante.'),
  Revision('⚠️ Les pièges', 'Erreurs fréquentes',
      'Quelles sont les erreurs et confusions les plus fréquentes sur ce cours ? Explique-les-moi et donne-moi 3 petits exercices pour m\'entraîner à les éviter.'),
];
