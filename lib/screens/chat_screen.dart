import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/settings.dart';
import '../widgets/photo_picker.dart';
import 'settings_screen.dart';
import 'voice_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ctrl = ChatController.instance;
  final input = TextEditingController();
  final scroll = ScrollController();
  final photos = <String>[];

  @override
  void initState() {
    super.initState();
    ctrl.addListener(_changed);
  }

  @override
  void dispose() {
    ctrl.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (ctrl.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ ${ctrl.error}')));
      ctrl.error = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = input.text;
    final ph = List.of(photos);
    if (text.trim().isEmpty && ph.isEmpty) return;
    input.clear();
    setState(photos.clear);
    await ctrl.envoyer(text, photos: ph);
  }

  void _voice() {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => VoiceScreen(cours: ctrl.cours),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final prenom = Settings.instance.prenom;
    final msgs = ctrl.conv?.messages.where((m) => m.role != 'system').toList() ?? [];
    return Scaffold(
      appBar: AppBar(
        title: Text('✨ ${prenom}AI', style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton(onPressed: ctrl.busy ? null : () => ctrl.nouvelle(), child: const Text('＋ Nouvelle')),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 64),
        child: FloatingActionButton.extended(
          onPressed: _voice,
          backgroundColor: violet,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.graphic_eq),
          label: const Text('Parler', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
      body: Column(
        children: [
          if (ctrl.cours.isNotEmpty)
            Container(
              width: double.infinity,
              color: const Color(0xFFEBE8FF),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                const Text('📖'),
                for (final c in ctrl.cours) Chip(label: Text(c.titre), visualDensity: VisualDensity.compact),
              ]),
            ),
          Expanded(
            child: msgs.isEmpty && !ctrl.busy
                ? _Welcome(prenom: prenom, avecCours: ctrl.cours.isNotEmpty)
                : ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    children: [
                      for (final m in msgs) _Bubble(user: m.role == 'user', text: m.displayText, images: m.images),
                      if (ctrl.busy) _Bubble(user: false, text: ctrl.streaming, typing: ctrl.streaming.isEmpty),
                    ],
                  ),
          ),
          if (photos.isNotEmpty)
            SizedBox(
              height: 76,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(6),
                children: [for (final p in photos) PhotoThumb(path: p, onRemove: () => setState(() => photos.remove(p)))],
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                IconButton(
                  icon: const Icon(Icons.photo_camera_outlined),
                  tooltip: 'Photo',
                  onPressed: () async {
                    final p = await pickPhotos(context);
                    if (p.isNotEmpty) setState(() => photos.addAll(p));
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: input,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Écris ta question…',
                      filled: true,
                      fillColor: const Color(0xFFF6F4FF),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: ctrl.busy ? null : _send,
                  icon: const Icon(Icons.send_rounded),
                  style: IconButton.styleFrom(backgroundColor: violet),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  final String prenom;
  final bool avecCours;
  const _Welcome({required this.prenom, required this.avecCours});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(avecCours ? '📖' : '👋', style: const TextStyle(fontSize: 52)),
            const SizedBox(height: 8),
            Text(
              avecCours
                  ? 'C\'est parti ! Pose-moi tes questions sur ce cours.'
                  : 'Salut $prenom ! Pose-moi une question, envoie une photo d\'exercice, ou appuie sur « Parler » pour discuter à voix haute.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF6E6A8A), fontSize: 16),
            ),
          ]),
        ),
      );
}

class _Bubble extends StatelessWidget {
  final bool user;
  final String text;
  final List<String> images;
  final bool typing;
  const _Bubble({required this.user, required this.text, this.images = const [], this.typing = false});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.86),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: user ? violet : Colors.white,
          border: user ? null : Border.all(color: const Color(0xFFE4E0F5)),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(user ? 18 : 6),
            bottomRight: Radius.circular(user ? 6 : 18),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final p in images)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(File(p), height: 140, fit: BoxFit.cover),
              ),
            ),
          if (typing)
            const Text('●●●', style: TextStyle(color: Color(0xFF6E6A8A), letterSpacing: 3))
          else if (user)
            SelectableText(text, style: const TextStyle(color: Colors.white, fontSize: 16))
          else
            MarkdownBody(
              data: text,
              selectable: true,
              styleSheet: MarkdownStyleSheet(p: const TextStyle(fontSize: 16, height: 1.4)),
            ),
        ]),
      ),
    );
  }
}
