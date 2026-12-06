package fr.svaug.nanoun_ai

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Activité principale.
 *
 * On y ajoute un petit « canal » entre Flutter et Android pour choisir des fichiers
 * (PDF, textes, images) avec le sélecteur de fichiers d'Android, sans dépendance
 * supplémentaire. Le fichier choisi est copié dans le cache de l'appli, puis Flutter
 * reçoit son chemin, son nom, son type et sa taille.
 */
class MainActivity : FlutterActivity() {
    private val canal = "fr.svaug.nanoun_ai/fichiers"
    private val codeChoix = 4242
    private var enAttente: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
            if (call.method != "choisir") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (enAttente != null) {
                result.error("occupe", "Un choix de fichier est déjà en cours", null)
                return@setMethodCallHandler
            }
            enAttente = result
            // ACTION_OPEN_DOCUMENT : le sélecteur système (Fichiers, Drive, Téléchargements…).
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "text/*", "image/*", "application/json"))
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
            try {
                startActivityForResult(intent, codeChoix)
            } catch (e: Exception) {
                enAttente = null
                result.error("indisponible", "Aucun sélecteur de fichiers sur ce téléphone", null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != codeChoix) return
        val result = enAttente ?: return
        enAttente = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, Any>>()) // choix annulé
            return
        }
        // Plusieurs fichiers : clipData ; un seul : data.
        val uris = mutableListOf<Uri>()
        data.clipData?.let { c -> for (i in 0 until c.itemCount) uris.add(c.getItemAt(i).uri) }
        if (uris.isEmpty()) data.data?.let { uris.add(it) }

        // La copie peut prendre un moment (gros PDF, fichier Drive) : hors du fil principal.
        Thread {
            try {
                val liste = uris.map { copier(it) }
                runOnUiThread { result.success(liste) }
            } catch (e: Exception) {
                runOnUiThread { result.error("lecture", e.message ?: "Fichier illisible", null) }
            }
        }.start()
    }

    /** Copie le contenu d'un fichier choisi dans le cache et renvoie ses infos. */
    private fun copier(uri: Uri): Map<String, Any> {
        var nom = "fichier"
        contentResolver.query(uri, null, null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val i = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (i >= 0) nom = c.getString(i) ?: nom
            }
        }
        val mime = contentResolver.getType(uri) ?: "application/octet-stream"
        val dossier = File(cacheDir, "fichiers").apply { mkdirs() }
        val propre = nom.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val dest = File(dossier, "${System.currentTimeMillis()}_$propre")
        val entree = contentResolver.openInputStream(uri) ?: throw Exception("Impossible d'ouvrir $nom")
        entree.use { input -> dest.outputStream().use { input.copyTo(it) } }
        return mapOf("path" to dest.absolutePath, "nom" to nom, "mime" to mime, "taille" to dest.length())
    }
}
