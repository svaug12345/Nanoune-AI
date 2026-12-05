import 'package:flutter/material.dart';

import 'screens/chat_screen.dart';
import 'screens/cours_screen.dart';
import 'screens/historique_screen.dart';
import 'screens/reviser_screen.dart';
import 'screens/settings_screen.dart';
import 'services/settings.dart';
import 'services/sheet_logger.dart';
import 'services/store.dart';

const violet = Color(0xFF6D5DFC);
const corail = Color(0xFFFF7A8A);

/// Onglet affiché (les autres écrans l'utilisent pour ouvrir « Discuter »).
final tabNotifier = ValueNotifier<int>(0);
void goToChat() => tabNotifier.value = 0;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  await Settings.instance.load();
  SheetLogger.flush();
  runApp(const NanounApp());
}

class NanounApp extends StatelessWidget {
  const NanounApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NanounAI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: violet, primary: violet, secondary: corail),
        scaffoldBackgroundColor: const Color(0xFFF6F4FF),
        appBarTheme: const AppBarTheme(backgroundColor: Colors.white, surfaceTintColor: Colors.white),
        useMaterial3: true,
      ),
      home: Settings.instance.isReady ? const HomeShell() : const SettingsScreen(firstLaunch: true),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  final _keys = List.generate(4, (_) => UniqueKey());

  @override
  void initState() {
    super.initState();
    tabNotifier.addListener(_onTab);
  }

  @override
  void dispose() {
    tabNotifier.removeListener(_onTab);
    super.dispose();
  }

  void _onTab() => setState(() {
        tab = tabNotifier.value;
        if (tab != 0) _keys[tab] = UniqueKey(); // rafraîchit les listes
      });

  void setTab(int i) {
    if (tabNotifier.value == i) {
      _onTab();
    } else {
      tabNotifier.value = i;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const ChatScreen(),
      CoursScreen(key: _keys[1]),
      ReviserScreen(key: _keys[2]),
      HistoriqueScreen(key: _keys[3]),
    ];
    return Scaffold(
      body: IndexedStack(index: tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: setTab,
        backgroundColor: Colors.white,
        destinations: const [
          NavigationDestination(icon: Text('💬', style: TextStyle(fontSize: 22)), label: 'Discuter'),
          NavigationDestination(icon: Text('📚', style: TextStyle(fontSize: 22)), label: 'Mes cours'),
          NavigationDestination(icon: Text('🧠', style: TextStyle(fontSize: 22)), label: 'Réviser'),
          NavigationDestination(icon: Text('🕘', style: TextStyle(fontSize: 22)), label: 'Historique'),
        ],
      ),
    );
  }
}
