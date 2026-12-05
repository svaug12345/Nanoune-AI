import 'package:flutter/material.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/store.dart';
import 'cours_screen.dart';

class HistoriqueScreen extends StatefulWidget {
  const HistoriqueScreen({super.key});
  @override
  State<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends State<HistoriqueScreen> {
  List<Conversation> convs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Store.listConversations();
    if (mounted) setState(() => convs = l);
  }

  String _heure(DateTime d) => '${dateFr(d)} ${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('🕘 Historique', style: TextStyle(fontWeight: FontWeight.w700))),
      body: convs.isEmpty
          ? const Center(child: Text('Pas encore de conversation.', style: TextStyle(color: Color(0xFF6E6A8A))))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final c in convs)
                  Dismissible(
                    key: ValueKey(c.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: Colors.red.shade100,
                      child: const Icon(Icons.delete_outline),
                    ),
                    onDismissed: (_) async {
                      await Store.deleteConversation(c);
                      convs.remove(c);
                    },
                    child: Card(
                      color: Colors.white,
                      child: ListTile(
                        leading: Text(c.vocal ? '🎙️' : '💬', style: const TextStyle(fontSize: 22)),
                        title: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            '${_heure(c.maj)} · ${c.messages.where((m) => m.role == 'user').length} message(s)'),
                        onTap: () async {
                          if (c.vocal) {
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => _Transcript(conv: c)));
                          } else {
                            await ChatController.instance.ouvrir(c);
                            goToChat();
                          }
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Affiche le texte d'une conversation vocale.
class _Transcript extends StatelessWidget {
  final Conversation conv;
  const _Transcript({required this.conv});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(conv.titre)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final m in conv.messages)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                    text: m.role == 'user' ? 'Moi : ' : 'Prof : ',
                    style: TextStyle(fontWeight: FontWeight.w700, color: m.role == 'user' ? violet : corail),
                  ),
                  TextSpan(text: m.text),
                ])),
              ),
          ],
        ),
      );
}
