// Dictée vocale (1.8.0) : la voix devient du texte dans la zone de saisie,
// comme le micro de l'appli Claude. À ne pas confondre avec la conversation
// vocale (bouton « onde »), où l'on parle avec l'agent vocal.
//
// - téléphone Android : reconnaissance vocale du téléphone (code Kotlin dans MainActivity) ;
// - navigateur : API Web Speech (Chrome, Edge…).
//
// Les deux versions offrent les mêmes fonctions :
//   dicteePossible()   → vrai si la dictée existe sur cet appareil ;
//   demarrerDictee(…)  → lance l'écoute ; renvoie un message d'erreur, ou null si c'est parti ;
//   arreterDictee()    → arrête l'écoute (le texte déjà reconnu est gardé).
export 'dictee_io.dart' if (dart.library.js_interop) 'dictee_web.dart';
