import 'package:flutter/material.dart';

import 'screens/chat_screen.dart';
import 'screens/settings_screen.dart';
import 'services/programme.dart';
import 'services/settings.dart';
import 'services/sheet_logger.dart';
import 'services/store.dart';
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
  SheetLogger.flush();
  runApp(const NanounApp());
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
      home: Splash(
        next: () => Settings.instance.isReady ? const HomeShell() : const SettingsScreen(firstLaunch: true),
      ),
    );
  }
}

/// L'écran principal : la discussion, avec le menu latéral (comme l'appli Claude).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});
  @override
  Widget build(BuildContext context) => const ChatScreen();
}
