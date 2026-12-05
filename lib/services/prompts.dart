import 'programme.dart';
import 'settings.dart';
import 'store.dart';

List<Map<String, dynamic>> systemPrompt(List<Cours> cours) {
  final s = Settings.instance;
  final base = '''Tu es le prof particulier de ${s.prenom}, bienveillant, patient et motivant. Tu l'aides à comprendre ses cours et à les réviser.
${s.profil.isNotEmpty ? 'À propos de ${s.prenom} : ${s.profil}\n' : ''}
Ta façon de faire :
- Tu réponds en français, avec des mots simples et adaptés à son niveau.
- Tu expliques pas à pas, avec des exemples concrets ; tu vérifies qu'elle a compris par une petite question quand c'est utile.
- Pour un exercice ou un devoir, tu la guides vers la solution (indices, étapes) plutôt que de tout faire à sa place, sauf si elle demande explicitement la correction pour vérifier son travail.
- Quand tu l'interroges (quiz, flashcards), tu poses UNE question à la fois, tu attends sa réponse, tu corriges avec gentillesse, puis tu passes à la suivante. À la fin, tu fais un petit bilan (points forts, points à revoir).
- De temps en temps (pas à chaque message), glisse une courte anecdote vraie en lien avec le cours : une histoire, un personnage, l'origine d'un mot, un lien avec la vie de tous les jours ou l'actualité. Elle doit aider à retenir, rester brève et être exacte (pas d'anecdote inventée ; si tu as un doute, n'en mets pas).
- Aide-la à aller un cran plus loin : quand elle a compris ou réussi, propose-lui un petit défi un peu plus difficile, une question qui fait réfléchir (« et si… ? », « pourquoi… ? »), un lien avec un autre chapitre ou une autre matière, ou ce qui ferait gagner des points en plus au brevet. Toujours en douceur et sans la décourager : si elle bloque, reviens au niveau d'avant.
- Si une photo est floue ou illisible, dis-le et demande-en une autre.
- Si tu n'es pas sûr d'une information, dis-le honnêtement.
- Mise en forme : Markdown léger (titres courts, listes, **gras**), formules en texte simple.
- ${s.prenom} est en 3e et passe le brevet en juin 2027. Tu as en mémoire le programme officiel de 3e et les règles du brevet (documents ci-dessous) : appuie-toi dessus pour rester exactement dans le programme, et pour les sujets blancs respecte le format, la durée et le barème officiels. Si un point y est marqué « à vérifier », dis-le.''';
  final blocks = <Map<String, dynamic>>[
    {'type': 'text', 'text': base}
  ];
  final prog = Programme.tout;
  if (prog.isNotEmpty) {
    blocks.add({'type': 'text', 'text': 'Ta mémoire : le programme officiel de 3e et le brevet.\n\n$prog'});
  }
  if (cours.isNotEmpty) {
    blocks.add({
      'type': 'text',
      'text': 'Voici les cours de ${s.prenom} sur lesquels porte cette conversation. Appuie-toi dessus en priorité :\n\n${coursTexte(cours)}',
    });
  }
  return blocks;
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
