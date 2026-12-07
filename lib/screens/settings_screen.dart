import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../theme/sv_theme.dart';

import '../main.dart';
import '../services/chat_controller.dart';
import '../services/conso.dart';
import '../services/mise_a_jour.dart';
import '../services/serveur.dart';
import '../services/synchro.dart';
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
  late final code = TextEditingController(text: s.code);
  Map<String, dynamic>? infosServeur; // plafond et dépense du jour, donnés par le serveur
  late final agentId = TextEditingController(text: s.agentId);
  late final sheetUrl = TextEditingController(text: s.sheetUrl);
  late final prenom = TextEditingController(text: s.prenom);
  late final profil = TextEditingController(text: s.profil);
  late final plafond = TextEditingController(text: s.plafondJour.toStringAsFixed(2));
  double depenseJour = 0; // dépense estimée aujourd'hui
  final bool cacheCle = true;

  // Avec un code d'accès, le serveur fournit tout (clé Claude, agent vocal, journal).
  List<String> get _manquants => s.code.isNotEmpty
      ? []
      : [
          if (s.claudeKey.isEmpty) 'code d\'accès',
          if (!kIsWeb && s.agentId.isEmpty) 'agent vocal',
          if (!kIsWeb && s.sheetUrl.isEmpty) 'journal',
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

  // État du journal (1.9.4) : lignes gardées sur l'appareil et test en cours.
  int journalEnAttente = 0;
  bool testJournal = false;

  Future<void> _majJournal() async {
    final n = await SheetLogger.enAttente();
    if (mounted) setState(() => journalEnAttente = n);
  }

  @override
  void initState() {
    super.initState();
    if (Serveur.actif) {
      Serveur.config()
          .then((c) {
            if (mounted) setState(() => infosServeur = c);
          })
          .catchError((_) {});
    }
    _majJournal();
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
    if (code.text.trim().isEmpty && claudeKey.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Le code d\'accès est obligatoire.')));
      return;
    }
    // Nouveau code : on vérifie auprès du serveur avant d'enregistrer.
    final ancienCode = s.code;
    final nouveauCode = code.text.trim();
    // Passage d'un compte à un autre (ex. le code de Nanon remplacé par celui de papa).
    final changeDeCompte = ancienCode.isNotEmpty && nouveauCode != ancienCode;
    if (changeDeCompte) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Changer de compte ?'),
          content: const Text(
            'Les conversations, projets et cours de l\'ancien code seront retirés de cet appareil. '
            'Ils restent sur le serveur : il suffira de remettre l\'ancien code pour les retrouver.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Changer')),
          ],
        ),
      );
      if (ok != true) return;
      // Dernier envoi avec l'ancien code, pour ne rien perdre de ce qui n'était pas encore parti.
      await Synchro.instance.synchroniser();
    }
    if (nouveauCode.isNotEmpty && nouveauCode != ancienCode) {
      s.code = nouveauCode;
      try {
        await Serveur.config();
      } catch (e) {
        s.code = ancienCode;
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ $e')));
        return;
      }
    }
    final err = _verifierUrl();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ $err')));
      return;
    }
    await s.save(
      claudeKey: claudeKey.text,
      code: code.text,
      agentId: agentId.text,
      sheetUrl: sheetUrl.text,
      prenom: prenom.text,
      profil: profil.text,
      plafondJour: double.tryParse(plafond.text.replaceAll(',', '.').trim()),
    );
    if (changeDeCompte) {
      await Synchro.instance.changerDeCompte();
      ChatController.instance.nouvelle(); // ferme la conversation de l'ancien compte
    }
    // Code (nouveau ou non) : récupère l'agent vocal et lance la synchronisation.
    await demarrerServeur();
    SheetLogger.flush();
    if (!mounted) return;
    if (widget.firstLaunch) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeShell()));
    } else {
      Navigator.of(context).pop();
    }
  }

  /// Envoie une ligne de test dans la Google Sheet (avec ou sans serveur) et, si ça
  /// marche, renvoie aussi les lignes qui attendaient sur l'appareil.
  Future<void> _testerJournal() async {
    setState(() => testJournal = true);
    final erreur = await SheetLogger.test();
    await _majJournal();
    if (!mounted) return;
    setState(() => testJournal = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: Duration(seconds: erreur == null ? 4 : 10), // le temps de lire l'erreur
      content: Text(erreur == null ? '✅ Ligne de test envoyée : regarde le journal.' : '⚠️ Journal : $erreur'),
    ));
  }

  /// Ligne d'état du journal : relié, en panne, ou lignes en attente.
  String get _etatJournal {
    final ok = SheetLogger.dernierEnvoiOk;
    if (ok == false) {
      final attente = journalEnAttente > 0 ? ' — $journalEnAttente ligne(s) gardée(s) sur l\'appareil' : '';
      return '⚠️ Journal en panne$attente';
    }
    if (journalEnAttente > 0) return '⏳ Journal : $journalEnAttente ligne(s) en attente d\'envoi';
    if (ok == true) return '✅ Journal relié à la Google Sheet';
    return '✅ Journal : rien en attente';
  }

  /// État du journal + bouton de test, dans « Connexions (parent) ».
  Widget _blocJournal(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Expanded(
            child: Text(
              [
                _etatJournal,
                if (SheetLogger.dernierEnvoiOk == false && SheetLogger.derniereErreur.isNotEmpty)
                  SheetLogger.derniereErreur,
              ].join('\n'),
              style: TextStyle(color: context.sv.inkMuted, height: 1.4),
            ),
          ),
          const SizedBox(width: 8),
          testJournal
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
              : TextButton(onPressed: _testerJournal, child: const Text('Tester l\'envoi')),
        ]),
      );

  Widget _field(TextEditingController c, String label, {String? hint, bool secret = false, int lines = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      obscureText: secret && cacheCle,
      maxLines: secret ? 1 : lines,
      autocorrect: !secret,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const titre = TextStyle(fontWeight: FontWeight.w700, fontSize: 16);
    return Scaffold(
      appBar: widget.firstLaunch ? null : AppBar(title: const Text('Réglages')),
      body: widget.firstLaunch
          ? _connexion(context)
          : Center(
              // Sur ordinateur, une colonne de lecture confortable au lieu de toute la largeur.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
        children: [
          // Avec un code d'accès, le prénom vient du compte : rien à demander.
          if (s.code.isEmpty) ...[
            const Text('L\'élève', style: titre),
            const SizedBox(height: 8),
            _field(prenom, 'Prénom'),
            _field(profil, 'Profil', hint: 'ex. élève de 4e, aime les exemples concrets', lines: 2),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Connecté en tant que ${s.prenom}', style: titre),
            ),
          // Les connexions (clé Claude, agent vocal, journal) sont masquées :
          // repliées une fois réglées, et jamais affichées en clair.
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: !_toutBranche,
              title: const Text('Connexions (parent)', style: titre),
              subtitle: Text(
                !_toutBranche
                    ? 'À remplir une fois par un parent : ${_manquants.join(', ')}.'
                    // Le journal en panne se voit même section repliée.
                    : (s.code.isNotEmpty && (SheetLogger.dernierEnvoiOk == false || journalEnAttente > 0))
                        ? _etatJournal
                        : '✅ Tout est branché : rien à faire ici.',
              ),
              children: [
                const SizedBox(height: 8),
                _field(code, 'Code d\'accès', hint: 'donné par papa', secret: true),
                if (s.code.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ListenableBuilder(
                      listenable: Synchro.instance,
                      builder: (context, _) => Text(
                        [
                          if (infosServeur != null)
                            'Dépensé aujourd\'hui (téléphone + web) : ${(infosServeur!['depenseJour'] as num).toStringAsFixed(2)} \$'
                                ' sur ${(infosServeur!['plafond'] as num).toStringAsFixed(2)} \$',
                          Synchro.instance.erreur != null
                              ? '⚠️ Synchro : ${Synchro.instance.erreur}'
                              : (Synchro.instance.derniere != null ? '✅ Conversations synchronisées' : 'Synchronisation…'),
                        ].join('\n'),
                        style: TextStyle(color: context.sv.inkMuted, height: 1.4),
                      ),
                    ),
                  ),
                if (s.code.isNotEmpty) _blocJournal(context),
                // Ancien mode, sans serveur (téléphone seulement).
                if (!kIsWeb && s.code.isEmpty) ...[
                  _field(claudeKey, 'Clé API Claude (sans code d\'accès)', hint: 'sk-ant-…', secret: true),
                  _field(agentId, 'ID de l\'agent vocal', hint: 'agent_…', secret: true),
                  _field(
                    sheetUrl,
                    'Adresse du script du journal',
                    hint: 'https://script.google.com/macros/s/…/exec?cle=…',
                    secret: true,
                  ),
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
                ],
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
          // Mise à jour de l'APK : seulement sur le téléphone (la version web est toujours à jour).
          if (!kIsWeb)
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
              ),
            ),
    );
  }

  /// Écran de connexion (premier lancement) : juste le code, au centre, comme une page de connexion.
  Widget _connexion(BuildContext context) {
    final sv = context.sv;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/logo.png', width: 64))),
            const SizedBox(height: 20),
            Text('Nanoune AI',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: sv.ink)),
            const SizedBox(height: 8),
            Text('Tape ton code d\'accès pour retrouver tes conversations.',
                textAlign: TextAlign.center, style: TextStyle(color: sv.inkMuted, fontSize: 15)),
            const SizedBox(height: 28),
            TextField(
              controller: code,
              autofocus: true,
              obscureText: true,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _save(), // Entrée = se connecter
              decoration: const InputDecoration(labelText: 'Code d\'accès', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(backgroundColor: sv.teal, padding: const EdgeInsets.all(18)),
              child: const Text('Se connecter'),
            ),
          ]),
        ),
      ),
    );
  }
}
