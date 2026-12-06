import 'dart:typed_data';

/// Stockage local de l'appli, avec deux versions :
/// - téléphone (stockage_io.dart) : des fichiers dans le dossier de l'appli ;
/// - web (stockage_web.dart) : la mémoire de la page (tout est rechargé depuis
///   le serveur à chaque ouverture, le navigateur ne garde rien).
///
/// Les chemins sont relatifs : « conversations/123.json », « medias/456 »…
abstract class Stockage {
  Future<void> init();
  Future<String?> lireTexte(String chemin);
  Future<void> ecrireTexte(String chemin, String texte);
  /// Ajoute du texte à la fin d'un fichier (journal).
  Future<void> ajouterTexte(String chemin, String texte);
  Future<Uint8List?> lireOctets(String chemin);
  Future<void> ecrireOctets(String chemin, Uint8List octets);
  Future<void> supprimer(String chemin);
  /// Noms des fichiers d'un dossier (« conversations » → [« 123.json », …]).
  Future<List<String>> lister(String dossier);
  /// Lit un fichier par son chemin complet sur le téléphone (anciennes photos,
  /// fichiers temporaires). Toujours null sur le web.
  Future<Uint8List?> lireCheminAbsolu(String chemin);
  /// Écrit des octets dans un fichier temporaire et renvoie son chemin, pour
  /// l'ouvrir avec une autre appli (lecteur PDF…). Null sur le web.
  Future<String?> fichierTemporaire(String nom, Uint8List octets);
}
