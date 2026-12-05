import 'package:flutter/material.dart';

import '../main.dart';
import '../services/store.dart';
import 'cours_screen.dart';

class ReviserScreen extends StatefulWidget {
  const ReviserScreen({super.key});
  @override
  State<ReviserScreen> createState() => _ReviserScreenState();
}

class _ReviserScreenState extends State<ReviserScreen> {
  List<Cours> cours = [];
  final choisis = <String>{};

  @override
  void initState() {
    super.initState();
    Store.listCours().then((l) => mounted ? setState(() => cours = l) : null);
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(color: Color(0xFF6E6A8A));
    return Scaffold(
      appBar: AppBar(title: const Text('🧠 Réviser', style: TextStyle(fontWeight: FontWeight.w700))),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const Padding(padding: EdgeInsets.all(4), child: Text('1. Choisis un ou plusieurs cours :', style: muted)),
          if (cours.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Ajoute d\'abord un cours dans « Mes cours » 📸', textAlign: TextAlign.center, style: muted),
            ),
          for (final c in cours)
            CoursTile(
              cours: c,
              leading: Checkbox(
                value: choisis.contains(c.id),
                activeColor: violet,
                onChanged: (v) => setState(() => v == true ? choisis.add(c.id) : choisis.remove(c.id)),
              ),
              onTap: () => setState(() => choisis.contains(c.id) ? choisis.remove(c.id) : choisis.add(c.id)),
            ),
          const Padding(padding: EdgeInsets.fromLTRB(4, 12, 4, 4), child: Text('2. Choisis comment réviser :', style: muted)),
          RevisionButtons(getCours: () => cours.where((c) => choisis.contains(c.id)).toList()),
        ],
      ),
    );
  }
}
