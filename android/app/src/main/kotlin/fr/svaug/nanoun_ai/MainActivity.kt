package fr.svaug.nanoun_ai

import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Le choix de fichiers passe par le paquet file_picker (téléphone et web) :
// pas de code Android spécifique pour ça.
//
// 1.8.0 : la DICTÉE VOCALE (bouton micro de la zone de saisie).
// On utilise la reconnaissance vocale du téléphone (celle du clavier Google).
// Le code Dart (lib/services/plateforme/dictee_io.dart) parle avec ce fichier
// par le canal « fr.svaug.nanoun_ai/dictee » :
//   Dart → Android : « demarrer » (avec la langue) et « arreter » ;
//   Android → Dart : « texte » (ce qui est compris jusqu'ici) puis « fin » (erreur ou null).
class MainActivity : FlutterActivity() {
    private var reconnaisseur: SpeechRecognizer? = null
    private var canal: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fr.svaug.nanoun_ai/dictee").apply {
            setMethodCallHandler { appel, resultat ->
                when (appel.method) {
                    "demarrer" -> demarrer(appel.argument<String>("langue") ?: "fr-FR", resultat)
                    "arreter" -> {
                        // stopListening : Android finit d'analyser ce qui a été dit, puis envoie le résultat.
                        reconnaisseur?.stopListening()
                        resultat.success(null)
                    }
                    else -> resultat.notImplemented()
                }
            }
        }
    }

    private fun demarrer(langue: String, resultat: MethodChannel.Result) {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            resultat.error("indisponible", "La reconnaissance vocale n'est pas disponible sur ce téléphone.", null)
            return
        }
        reconnaisseur?.destroy()
        val r = SpeechRecognizer.createSpeechRecognizer(this)
        reconnaisseur = r
        r.setRecognitionListener(object : RecognitionListener {
            // Événements dont on n'a pas besoin.
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}

            // Texte provisoire pendant qu'on parle : il s'affiche au fur et à mesure.
            override fun onPartialResults(partialResults: Bundle?) {
                if (reconnaisseur !== r) return
                texteDe(partialResults)?.let { canal?.invokeMethod("texte", it) }
            }

            // Texte définitif : on l'envoie, puis on termine.
            override fun onResults(results: Bundle?) {
                if (reconnaisseur !== r) return
                texteDe(results)?.let { canal?.invokeMethod("texte", it) }
                finir(null)
            }

            override fun onError(error: Int) {
                if (reconnaisseur !== r) return
                finir(messageErreur(error))
            }
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, langue)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            // Laisse le temps de réfléchir entre deux phrases avant de s'arrêter tout seul.
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 3000L)
        }
        r.startListening(intent)
        resultat.success(null)
    }

    private fun texteDe(b: Bundle?): String? =
        b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()

    private fun finir(erreur: String?) {
        canal?.invokeMethod("fin", erreur)
        reconnaisseur?.destroy()
        reconnaisseur = null
    }

    private fun messageErreur(code: Int): String? = when (code) {
        // Rien entendu : on s'arrête simplement, sans message.
        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> null
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Autorise le micro pour pouvoir dicter."
        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "La dictée a besoin d'internet."
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "Le micro est déjà utilisé, réessaie dans un instant."
        else -> "La dictée s'est arrêtée (erreur $code)."
    }

    override fun onDestroy() {
        reconnaisseur?.destroy()
        reconnaisseur = null
        super.onDestroy()
    }
}
