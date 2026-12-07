import 'dart:js_interop';
import 'dart:js_interop_unsafe';

// Dictée dans le navigateur avec l'API « Web Speech » (SpeechRecognition).
// Chrome et Edge la proposent (préfixée « webkit » dans Chrome) ; Firefox non.
// On la manipule « à la main » (globalContext) : le paquet `web` ne la décrit pas partout.

JSObject? _ecoute; // la reconnaissance en cours, s'il y en a une

String? get _nomApi => globalContext.has('SpeechRecognition')
    ? 'SpeechRecognition'
    : (globalContext.has('webkitSpeechRecognition') ? 'webkitSpeechRecognition' : null);

bool dicteePossible() => _nomApi != null;

Future<String?> demarrerDictee({
  required void Function(String texte) onTexte,
  required void Function(String? erreur) onFin,
}) async {
  final nom = _nomApi;
  if (nom == null) return 'Ton navigateur ne sait pas faire la dictée : essaie avec Chrome ou Edge.';
  await arreterDictee();

  final rec = (globalContext[nom] as JSFunction).callAsConstructor<JSObject>();
  rec['lang'] = 'fr-FR'.toJS;
  rec['continuous'] = true.toJS; // continue à écouter jusqu'à ce qu'on appuie sur « stop »
  rec['interimResults'] = true.toJS; // le texte s'affiche pendant qu'on parle
  String? erreur;

  // À chaque nouveau morceau compris : on recompose tout le texte dicté depuis le début.
  rec['onresult'] = ((JSObject e) {
    final resultats = e['results'] as JSObject;
    final n = (resultats['length'].dartify() as num).toInt();
    final texte = StringBuffer();
    for (var i = 0; i < n; i++) {
      final r = resultats.getProperty<JSObject>(i.toJS); // un « résultat »…
      final alt = r.getProperty<JSObject>(0.toJS); // …et sa meilleure proposition
      texte.write(' ${alt['transcript'].dartify() ?? ''}');
    }
    onTexte(texte.toString().replaceAll(RegExp(r'\s+'), ' ').trim());
  }).toJS;

  rec['onerror'] = ((JSObject e) {
    final code = e['error'].dartify()?.toString();
    erreur = switch (code) {
      'not-allowed' || 'service-not-allowed' => 'Autorise le micro dans ton navigateur pour pouvoir dicter 🎙️',
      'audio-capture' => 'Aucun micro trouvé sur cet ordinateur.',
      'network' => 'La dictée a besoin d\'internet.',
      'no-speech' || 'aborted' => null, // rien entendu, ou arrêt demandé : pas un vrai souci
      _ => 'La dictée s\'est arrêtée ($code).',
    };
  }).toJS;

  // Fin de l'écoute (stop, silence prolongé, erreur…).
  rec['onend'] = ((JSObject _) {
    if (identical(_ecoute, rec)) _ecoute = null;
    onFin(erreur);
  }).toJS;

  _ecoute = rec;
  try {
    rec.callMethod<JSAny?>('start'.toJS);
  } catch (_) {
    _ecoute = null;
    return 'La dictée n\'a pas pu démarrer.';
  }
  return null;
}

Future<void> arreterDictee() async {
  try {
    _ecoute?.callMethod<JSAny?>('stop'.toJS);
  } catch (_) {}
}
