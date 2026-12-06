import 'package:flutter/material.dart';

import '../theme/sv_theme.dart';

import '../main.dart';
import '../services/conso.dart';
import '../services/mise_a_jour.dart';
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
  late final plafond = TextEditingController(text: s.plafondJour.toStringAsFixed(2));
  double depenseJour = 0; // dépense estimée aujourd'hui
  final bool cacheCle = true;

  List<String> get _manquants => [
        if (s.claudeKey.isEmpty) 'clé Claude',
        if (s.agentId.isEmpty) 'agent vocal',
        if (s.sheetUrl.isEmpty) 'journal',
      ];
  bool get _toutBranche => _manquants.isEmpty;

  /// Erreur fréquente : l'adresse du tableur au lieu de celle du script.
  String? _verifierUrl() {
    final u = sheetUrl.text.trim();
    if (u.isEmpty) return null;
    if (u.contains('docs.google.com')) {
      return 'C\'est l\'adresse du tableur. Il faut celle du script : https://script.google.com/macros/s/…/exec?cle=…';
    }
    if (!u.startsWith('https://script.google.com/')) return 'L\'adresse du journal doit commencer par https://script.google.com/';
    return null;
  }
  String version = '';
  bool chercheMaj = false;

  @override
  void initState() {
    super.initState();
    MiseAJour.versionActuelle().then((v) {
      if (mounted) setState(() => version = v);
    });
    Conso.aujourdhui().then((d) {
      if (mounted) setState(() => depenseJour = d);
    });
  }

  Future<void> _verifierMaj() async {
    setState(() => chercheMaj = true);
    try {
      final v = await MiseAJour.chercher();
      if (!mounted) return;
      if (v == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Tu as déjà la dernière version.')));
      } else {
        await MiseAJour.proposer(context, v);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ Vérification impossible : $e')));
      }
    } finally {
      if (mounted) setState(() => chercheMaj = false);
    }
  }

  Future<void> _save() async {
    if (claudeKey.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La clé API Claude est obligatoire.')));
      return;
    }
    final err = _verifierUrl();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ $err')));
      return;
    }
    await s.save(
      claudeKey: claudeKey.text,
      agentId: agentId.text,
      sheetUrl: sheetUrl.text,
      prenom: prenom.text,
      profil: profil.text,
      plafondJour: double.tryParse(plafond.text.replaceAll(',', '.').trim()),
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
    final err = _verifierUrl();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ $err')));
      return;
    }
    await s.save(
      claudeKey: claudeKey.text,
      agentId: agentId.text,
      sheetUrl: sheetUrl.text,
      prenom: prenom.text,
      profil: profil.text,
    );
    final ok = await SheetLogger.test();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? '✅ Ligne de test envoyée : regarde le journal.' : '⚠️ Échec : vérifie l\'URL du script.'),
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
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: AppBar(title: Text(widget.firstLaunch ? '👋 Bienvenue' : '⚙️ Réglages')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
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
          // Les connexions (clé Claude, agent vocal, journal) sont masquées :
          // repliées une fois réglées, et jamais affichées en clair.
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: !_toutBranche,
              title: const Text('Connexions (parent)', style: titre),
              subtitle: Text(_toutBranche
                  ? '✅ Tout est branché : rien à faire ici.'
                  : 'À remplir une fois par un parent : ${_manquants.join(', ')}.'),
              children: [
                const SizedBox(height: 8),
                _field(claudeKey, 'Clé API Claude', hint: 'sk-ant-…', secret: true),
                _field(agentId, 'ID de l\'agent vocal', hint: 'agent_…', secret: true),
                _field(sheetUrl, 'Adresse du script du journal', hint: 'https://script.google.com/macros/s/…/exec?cle=…', secret: true),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: plafond,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Plafond de dépense par jour (\$, 0 = aucun)',
                      helperText: 'Dépensé aujourd\'hui (estimation) : ${depenseJour.toStringAsFixed(2)} \$',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                      onPressed: _testSheet, icon: const Icon(Icons.send), label: const Text('Tester l\'envoi vers le journal')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(backgroundColor: context.sv.teal, padding: const EdgeInsets.all(16)),
            child: const Text('Enregistrer'),
          ),
          const SizedBox(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.system_update),
            title: Text('Nanoune AI ${version.isEmpty ? '' : 'version $version'}'),
            subtitle: const Text('Vérifier s\'il existe une nouvelle version'),
            trailing: chercheMaj
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Icon(Icons.chevron_right),
            onTap: chercheMaj ? null : _verifierMaj,
          ),
        ],
      ),
    );
  }
}
