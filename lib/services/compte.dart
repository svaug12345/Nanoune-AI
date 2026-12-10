import '../main.dart';
import 'chat_controller.dart';
import 'serveur.dart';
import 'settings.dart';
import 'sheet_logger.dart';
import 'synchro.dart';

/// Le compte de la personne (1.10.0) : ce qui se passe sur l'appareil quand on se
/// connecte ou qu'on se déconnecte. Les échanges avec le serveur sont dans serveur.dart.
class Compte {
  /// Une session vient d'être ouverte par le serveur ([session] = {jeton, email}) :
  /// on l'enregistre, puis on remet l'appareil en accord avec le compte.
  ///
  /// Le point délicat : l'appareil contient peut-être déjà des conversations,
  /// arrivées avec l'ancien code d'accès ou avec un autre compte. Le serveur range
  /// les données de chaque personne dans un « coffre » :
  /// - même coffre qu'avant (Nanon passe de son code à son compte) : on ne touche à rien ;
  /// - autre coffre (quelqu'un d'autre se connecte sur cet appareil) : on retire de
  ///   l'appareil les données de l'ancien (elles restent sur le serveur) et on
  ///   télécharge celles du nouveau.
  static Future<void> ouvrir(Map<String, dynamic> session) async {
    final s = Settings.instance;
    var ancienCoffre = s.coffre;
    if (Serveur.actif) {
      // On avait déjà un accès (ancien code…) : on note son coffre s'il n'est pas connu,
      // et on envoie une dernière fois ce qui n'était pas encore parti.
      if (ancienCoffre.isEmpty) {
        try {
          ancienCoffre = ((await Serveur.config())['profil'] ?? '').toString();
        } catch (_) {}
      }
      await Synchro.instance.synchroniser();
    }

    await s.ouvrirSession(session['jeton'].toString(), session['email'].toString());

    String nouveauCoffre = '';
    try {
      nouveauCoffre = ((await Serveur.config())['profil'] ?? '').toString();
    } catch (_) {}
    if (ancienCoffre.isNotEmpty && nouveauCoffre.isNotEmpty && ancienCoffre != nouveauCoffre) {
      await Synchro.instance.changerDeCompte();
      ChatController.instance.nouvelle(); // ferme la conversation de l'ancien compte
    }
    // Récupère le prénom, l'agent vocal, et lance la synchronisation.
    await demarrerServeur();
    SheetLogger.flush();
  }

  /// Entrée avec l'ancien code d'accès (déjà vérifié par le serveur, qui a répondu
  /// que ce code ouvre le coffre [coffre]). Même règle que ci-dessus pour les données.
  static Future<void> ouvrirAvecCode(String code, String coffre) async {
    final s = Settings.instance;
    final change = s.coffre.isNotEmpty && coffre.isNotEmpty && s.coffre != coffre;
    await s.save(claudeKey: s.claudeKey, code: code, agentId: s.agentId, sheetUrl: s.sheetUrl, prenom: s.prenom, profil: s.profil);
    if (change) {
      await Synchro.instance.changerDeCompte();
      ChatController.instance.nouvelle();
    }
    await demarrerServeur();
    SheetLogger.flush();
  }

  /// Déconnexion demandée par la personne : la session est fermée sur le serveur, et
  /// les conversations sont retirées de CET appareil (elles restent sur le serveur).
  static Future<void> fermer() async {
    await Synchro.instance.synchroniser(); // dernier envoi, pour ne rien perdre
    await Serveur.deconnexion();
    await Settings.instance.fermerSession();
    await Synchro.instance.changerDeCompte();
    await Settings.instance.definirCoffre('');
    ChatController.instance.nouvelle();
  }
}
