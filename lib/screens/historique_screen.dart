import 'package:flutter/material.dart';

import '../theme/sv_theme.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/store.dart';
import '../services/synchro.dart';
import '../widgets/messages.dart';
import 'cours_screen.dart';
import '../widgets/colonne.dart';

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
    Synchro.instance.addListener(_load); // nouveautés venues d'un autre appareil
    _load();
  }

  @override
  void dispose() {
    Synchro.instance.removeListener(_load);
    super.dispose();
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
      body: Colonne(child: convs.isEmpty
          ? Center(child: Text('Pas encore de conversation.', style: TextStyle(color: context.sv.inkMuted)))
          : ListView(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).viewPadding.bottom),
              children: [
                for (final c in convs)
                  Dismissible(
                    key: ValueKey(c.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: context.sv.danger.withValues(alpha: 0.25),
                      child: const Icon(Icons.delete_outline),
                    ),
                    onDismissed: (_) async {
                      await Store.deleteConversation(c);
                      convs.remove(c);
                    },
                    child: Card(
                      color: context.sv.surfaceRaised,
                      child: ListTile(
                        leading: Text(c.vocal ? '🎙️' : '💬', style: const TextStyle(fontSize: 22)),
                        title: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            '${_heure(c.maj)} · ${c.messages.where((m) => m.role == 'user').length} message(s)'),
                        onTap: () async {
                          if (c.vocal) {
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => TranscriptScreen(conv: c)));
                          } else {
                            await ChatController.instance.ouvrir(c);
                            goToChat();
                          }
                        },
                      ),
                    ),
                  ),
              ],
            )),
    );
  }
}

/// Affiche le texte d'une conversation vocale.
class TranscriptScreen extends StatelessWidget {
  final Conversation conv;
  const TranscriptScreen({super.key, required this.conv});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(conv.titre)),
        body: Colonne(child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
          children: [
            for (final m in conv.messages) m.role == 'user' ? MessageUser(text: m.text) : MessageIA(text: m.text),
          ],
        )),
      );
}
