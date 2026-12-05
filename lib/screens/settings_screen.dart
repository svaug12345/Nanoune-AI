import 'package:flutter/material.dart';

import '../theme/sv_theme.dart';

import '../main.dart';
import '../services/settings.dart';
import '../services/sheet_logger.dart';

class SettingsScreen extends StatefulWidget {
  final bool firstLaunch;
  const SettingsScreen({super.key, this.firstLaunch = false});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final s = Settings.instance;
  late final claudeKey = TextEditingController(text: s.claudeKey);
  late final agentId = TextEditingController(text: s.agentId);
  late final sheetUrl = TextEditingController(text: s.sheetUrl);
  late final prenom = TextEditingController(text: s.prenom);
  late final profil = TextEditingController(text: s.profil);
  late String model = s.model;
  bool cacheCle = true;

  static const modeles = {
    'claude-opus-5-5': 'Claude Opus 5.5 — le plus fort',
    'claude-sonnet-5-5': 'Claude Sonnet 5.5 — 2× moins cher',
  };

  Future<void> _save() async {
    if (claudeKey.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La clé API Claude est obligatoire.')));
      return;
    }
    await s.save(
      claudeKey: claudeKey.text,
      agentId: agentId.text,
      sheetUrl: sheetUrl.text,
      prenom: prenom.text,
      profil: profil.text,
      model: model,
    );
    SheetLogger.flush();
    if (!mounted) return;
    if (widget.firstLaunch) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _testSheet() async {
    await s.save(
      claudeKey: claudeKey.text,
      agentId: agentId.text,
      sheetUrl: sheetUrl.text,
      prenom: prenom.text,
      profil: profil.text,
      model: model,
    );
    final ok = await SheetLogger.test();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? '✅ Ligne de test envoyée : regarde ta Google Sheet.' : '⚠️ Échec : vérifie l\'URL du script.'),
    ));
  }

  Widget _field(TextEditingController c, String label, {String? hint, bool secret = false, int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          obscureText: secret && cacheCle,
          maxLines: secret ? 1 : lines,
          autocorrect: !secret,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            border: const OutlineInputBorder(),
            suffixIcon: secret
                ? IconButton(
                    icon: Icon(cacheCle ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => cacheCle = !cacheCle),
                  )
                : null,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: AppBar(title: Text(widget.firstLaunch ? '👋 Bienvenue' : '⚙️ Réglages')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.firstLaunch)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('Avant de commencer, il faut brancher l\'appli. Ces informations restent sur ce téléphone.'),
            ),
          const Text('L\'élève', style: titre),
          const SizedBox(height: 8),
          _field(prenom, 'Prénom'),
          _field(profil, 'Profil', hint: 'ex. élève de 4e, aime les exemples concrets', lines: 2),
          const Text('Claude (questions écrites, photos, cours)', style: titre),
          const SizedBox(height: 8),
          _field(claudeKey, 'Clé API Claude', hint: 'sk-ant-…', secret: true),
          DropdownButtonFormField<String>(
            initialValue: model,
            decoration: const InputDecoration(labelText: 'Modèle', border: OutlineInputBorder()),
            items: [for (final e in modeles.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => model = v ?? model),
          ),
          const SizedBox(height: 20),
          const Text('ElevenLabs (mode vocal)', style: titre),
          const SizedBox(height: 8),
          _field(agentId, 'ID de l\'agent', hint: 'agent_…'),
          const SizedBox(height: 8),
          const Text('Journal des échanges (Google Sheet)', style: titre),
          const SizedBox(height: 8),
          _field(sheetUrl, 'URL du script Google Apps Script', hint: 'https://script.google.com/macros/s/…/exec'),
          OutlinedButton.icon(onPressed: _testSheet, icon: const Icon(Icons.send), label: const Text('Tester l\'envoi vers la Sheet')),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(backgroundColor: context.sv.teal, padding: const EdgeInsets.all(16)),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }
}
