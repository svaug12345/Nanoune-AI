import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'screens/chat_screen.dart';
import 'screens/settings_screen.dart';
import 'services/plateforme/outils.dart';
import 'services/programme.dart';
import 'services/serveur.dart';
import 'services/settings.dart';
import 'services/sheet_logger.dart';
import 'services/store.dart';
import 'services/synchro.dart';
import 'theme/sv_theme.dart';
import 'widgets/splash.dart';

/// Navigateur global : permet de revenir à la discussion depuis n'importe quel écran.
final navKey = GlobalKey<NavigatorState>();
void goToChat() => navKey.currentState?.popUntil((r) => r.isFirst);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  await Settings.instance.load();
  await Programme.charger();
  await demarrerServeur();
  SheetLogger.flush();
  runApp(const NanounApp());
  // Web : on retire l'écran de chargement de la page dès que la première image de
  // l'appli est dessinée (y compris la page de connexion), en fondu.
  WidgetsBinding.instance.addPostFrameCallback((_) => retirerChargement());
}

/// Avec un code d'accès : récupère l'ID de l'agent vocal (s'il n'est pas déjà réglé)
/// et lance la synchronisation des conversations, projets et cours.
/// Sur le web, on attend la première synchro (sinon la page s'ouvrirait vide) ;
/// sur le téléphone, elle se fait en arrière-plan.
Future<void> demarrerServeur() async {
  if (!Serveur.actif) return;
  try {
    final c = await Serveur.config();
    final agent = (c['agentId'] ?? '').toString();
    if (Settings.instance.agentId.isEmpty && agent.isNotEmpty) Settings.instance.agentId = agent;
    // Le prénom affiché (« Bonsoir, Seb ») vient du compte : pas besoin de le demander.
    await Settings.instance.definirPrenomDuCompte((c['profil'] ?? '').toString());
  } catch (_) {} // hors ligne : on continue avec ce qu'on a
  final synchro = Synchro.instance.demarrer();
  if (kIsWeb) await synchro.timeout(const Duration(seconds: 30), onTimeout: () {});
}

class NanounApp extends StatelessWidget {
  const NanounApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nanoune AI',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      // Thème sombre SV : sarcelle sur fond presque noir, pour l'ambiance Matrix.
      theme: buildSvTheme(Brightness.dark),
      // Sur le web, pas d'écran d'intro animé : la page s'ouvre directement (plus rapide).
      home: kIsWeb
          ? (Settings.instance.isReady ? const HomeShell() : const SettingsScreen(firstLaunch: true))
          : Splash(next: () => Settings.instance.isReady ? const HomeShell() : const SettingsScreen(firstLaunch: true)),
    );
  }
}

/// L'écran principal : la discussion, avec le menu latéral (comme l'appli Claude).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});
  @override
  Widget build(BuildContext context) => const ChatScreen();
}
