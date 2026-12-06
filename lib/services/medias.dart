import 'dart:typed_data';

import 'plateforme/stockage.dart';
import 'serveur.dart';
import 'synchro.dart';

/// Les photos et fichiers de l'appli.
///
/// Chacun est désigné par une référence « m:<id> » (au lieu d'un chemin sur le
/// téléphone), pour pouvoir être retrouvé aussi sur le web :
/// - une copie est gardée localement (dossier « medias ») ;
/// - une copie est envoyée au serveur, et téléchargée au besoin sur un autre appareil.
///
/// Les anciennes données (avant la 1.7.0) contiennent des chemins complets :
/// ils restent lisibles sur le téléphone, et sont convertis par la synchronisation.
class Medias {
  static const _prefixe = 'm:';
  static bool estRef(String s) => s.startsWith(_prefixe);
  static String _id(String ref) => ref.substring(_prefixe.length);

  // Petit cache en mémoire pour ne pas relire les mêmes images à chaque affichage.
  static final _cache = <String, Uint8List>{};
  static int _tailleCache = 0;
  static const _maxCache = 60 * 1024 * 1024;

  static void _garder(String ref, Uint8List o) {
    if (o.length > 10 * 1024 * 1024) return;
    if (_tailleCache + o.length > _maxCache) {
      _cache.clear();
      _tailleCache = 0;
    }
    _cache[ref] = o;
    _tailleCache += o.length;
  }

  /// Oublie les images gardées en mémoire (changement de compte).
  static void viderCache() {
    _cache.clear();
    _tailleCache = 0;
  }

  /// Enregistre un nouveau média et renvoie sa référence. L'envoi au serveur se fait en arrière-plan.
  static Future<String> ajouter(Uint8List octets, {String mime = 'application/octet-stream'}) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}${octets.length % 997}';
    final ref = '$_prefixe$id';
    await stockage.ecrireOctets('medias/$id', octets);
    _garder(ref, octets);
    await Synchro.instance.mediaAEnvoyer(id, mime);
    return ref;
  }

  /// Octets d'un média (référence « m:… » ou ancien chemin), null s'il est introuvable.
  static Future<Uint8List?> lire(String ref) async {
    final enCache = _cache[ref];
    if (enCache != null) return enCache;
    Uint8List? o;
    if (estRef(ref)) {
      o = await stockage.lireOctets('medias/${_id(ref)}');
      if (o == null && Serveur.actif) {
        // Pas sur cet appareil : on le télécharge (ex. photo prise sur le téléphone, vue sur le web).
        try {
          o = await Serveur.lireMedia(_id(ref));
          if (o != null) await stockage.ecrireOctets('medias/${_id(ref)}', o);
        } catch (_) {}
      }
    } else {
      o = await stockage.lireCheminAbsolu(ref); // ancien chemin sur le téléphone
    }
    if (o != null) _garder(ref, o);
    return o;
  }

  /// Supprime la copie locale (la copie du serveur reste : elle peut servir ailleurs).
  static Future<void> supprimer(String ref) async {
    _cache.remove(ref);
    if (estRef(ref)) await stockage.supprimer('medias/${_id(ref)}');
  }

  /// Transforme un ancien chemin en référence (copie dans « medias »). Null si le fichier n'existe plus.
  static Future<String?> convertir(String chemin, {String mime = 'image/jpeg'}) async {
    if (estRef(chemin)) return chemin;
    final o = await stockage.lireCheminAbsolu(chemin);
    if (o == null) return null;
    return ajouter(o, mime: mime);
  }

  /// Octets d'un média local à envoyer au serveur (utilisé par la synchronisation).
  static Future<Uint8List?> octetsLocaux(String id) => stockage.lireOctets('medias/$id');
}
