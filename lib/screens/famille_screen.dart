import 'package:flutter/material.dart';

import '../services/serveur.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';
import '../widgets/colonne.dart';
import 'enfant_screen.dart' show classesConnues;

/// 1.11.0 — Écran « Famille », réservé au compte qui gère la famille.
///
/// C'est ici qu'on ouvre Nanoune AI à une nouvelle personne, sans passer par
/// Cloudflare : son adresse mail, son prénom, parent ou enfant, son foyer, et
/// combien elle peut dépenser par jour. Elle reçoit un mail d'invitation et crée
/// elle-même son mot de passe (personne d'autre ne le connaît).
///
/// Les « foyers » séparent les familles : un parent ne voit que les enfants de
/// son propre foyer. Le serveur vérifie tout (voir worker/src/index.js, /famille).
class FamilleScreen extends StatefulWidget {
  const FamilleScreen({super.key});

  @override
  State<FamilleScreen> createState() => _FamilleScreenState();
}

class _FamilleScreenState extends State<FamilleScreen> {
  bool _charge = true;
  String? _erreur;
  List<Map<String, dynamic>> _foyers = [];
  double _plafondDefaut = 1.5;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    try {
      final r = await Serveur.famille();
      if (!mounted) return;
      setState(() {
        _foyers = [for (final f in r['foyers'] as List) Map<String, dynamic>.from(f)];
        _plafondDefaut = (r['plafondDefaut'] as num?)?.toDouble() ?? 1.5;
        _charge = false;
        _erreur = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = e.toString();
          _charge = false;
        });
      }
    }
  }

  /// Ouvre la fiche (nouvelle personne si [membre] est null), puis recharge la liste.
  Future<void> _fiche({Map<String, dynamic>? membre, String foyer = ''}) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.sv.surfaceRaised,
      builder: (_) => _Fiche(membre: membre, foyer: foyer, foyers: _foyers, plafondDefaut: _plafondDefaut),
    );
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 6)));
    await _charger();
    // Mes propres enfants ont peut-être changé : le menu « Mes enfants » se met à jour.
    try {
      await Settings.instance.definirFamille(await Serveur.config());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Scaffold(
      appBar: AppBar(title: const Text('Famille', style: TextStyle(fontWeight: FontWeight.w700))),
      floatingActionButton: _charge || _erreur != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: sv.teal,
              foregroundColor: sv.onTeal,
              onPressed: () => _fiche(foyer: _foyers.isEmpty ? '' : _foyers.first['id'].toString()),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Inviter quelqu\'un'),
            ),
      body: _charge
          ? const Center(child: CircularProgressIndicator())
          : _erreur != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('⚠️ $_erreur', textAlign: TextAlign.center, style: TextStyle(color: sv.inkMuted)),
                  ),
                )
              : Colonne(
                  largeur: 640,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 96 + MediaQuery.of(context).viewPadding.bottom),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        child: Text(
                          'Seules les personnes de cette liste peuvent se connecter. '
                          'Un parent voit, en lecture seule, les enfants de son foyer.',
                          style: TextStyle(color: sv.inkMuted, height: 1.4),
                        ),
                      ),
                      for (final f in _foyers) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                          child: Text('Foyer « ${f['nom']} »', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                        for (final m in (f['membres'] as List)) _ligne(Map<String, dynamic>.from(m)),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _ligne(Map<String, dynamic> m) {
    final sv = context.sv;
    final prenom = (m['prenom'] ?? '').toString();
    final parent = m['role'] == 'parent';
    final depense = (m['depenseJour'] as num?)?.toDouble() ?? 0;
    final plafond = (m['plafondApplique'] as num?)?.toDouble() ?? 0;
    return Card(
      color: sv.surfaceRaised,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: parent ? sv.teal : sv.tealSoft,
          foregroundColor: parent ? sv.onTeal : sv.ink,
          child: Text(prenom.isEmpty ? '?' : prenom[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        title: Text(
          [
            prenom.isEmpty ? m['email'] : prenom,
            parent ? 'parent' : 'enfant',
            if ((m['classe'] ?? '').toString().isNotEmpty) m['classe'],
            if (m['admin'] == true) 'gère la famille',
          ].join(' · '),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${m['email']}\n'
          '${m['compteCree'] == true ? 'Aujourd\'hui : ${depense.toStringAsFixed(2)} \$ sur ${plafond == 0 ? 'illimité' : '${plafond.toStringAsFixed(2)} \$'}' : 'Invitation envoyée : compte pas encore créé'}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.edit_outlined, size: 20),
        onTap: () => _fiche(membre: m),
      ),
    );
  }
}

/// La fiche d'une personne : invitation (nouvelle) ou modification.
/// Se ferme en renvoyant le message à afficher, ou null si on annule.
class _Fiche extends StatefulWidget {
  final Map<String, dynamic>? membre;
  final String foyer;
  final List<Map<String, dynamic>> foyers;
  final double plafondDefaut;
  const _Fiche({required this.membre, required this.foyer, required this.foyers, required this.plafondDefaut});

  @override
  State<_Fiche> createState() => _FicheState();
}

class _FicheState extends State<_Fiche> {
  static const _nouveau = '+'; // choix « Nouveau foyer… » de la liste

  late final Map<String, dynamic>? m = widget.membre;
  late final _email = TextEditingController(text: (m?['email'] ?? '').toString());
  late final _prenom = TextEditingController(text: (m?['prenom'] ?? '').toString());
  late final _plafond = TextEditingController(
      text: m?['plafond'] == null ? '' : (m!['plafond'] as num).toStringAsFixed(2));
  final _nomFoyer = TextEditingController();
  late String _role = (m?['role'] ?? 'enfant').toString();
  late String _classe = classesConnues.contains(m?['classe']) ? m!['classe'].toString() : '';
  late String _foyer = (m?['foyer'] ?? widget.foyer).toString();
  bool _envoi = false;
  String? _erreur;

  bool get _existant => m != null;
  bool get _admin => m?['admin'] == true;

  @override
  void initState() {
    super.initState();
    if (!widget.foyers.any((f) => f['id'] == _foyer)) _foyer = _nouveau;
  }

  @override
  void dispose() {
    _email.dispose();
    _prenom.dispose();
    _plafond.dispose();
    _nomFoyer.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final email = _email.text.trim().toLowerCase();
    final prenom = _prenom.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _erreur = 'Cette adresse mail n\'a pas l\'air valable.');
      return;
    }
    if (prenom.isEmpty) {
      setState(() => _erreur = 'Indique son prénom.');
      return;
    }
    if (_foyer == _nouveau && _nomFoyer.text.trim().isEmpty) {
      setState(() => _erreur = 'Donne un nom au nouveau foyer (ex. « Famille de Tom »).');
      return;
    }
    // Plafond : vide = le plafond habituel ; sinon un nombre (0 = sans limite).
    final saisi = _plafond.text.replaceAll(',', '.').trim();
    final plafond = saisi.isEmpty ? null : double.tryParse(saisi);
    if (saisi.isNotEmpty && (plafond == null || plafond < 0)) {
      setState(() => _erreur = 'Le plafond doit être un nombre (ex. 1.50).');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final r = await Serveur.ecrireMembre({
        'email': email,
        'prenom': prenom,
        'role': _role,
        'classe': _classe,
        'plafond': plafond,
        if (_foyer == _nouveau) 'nouveauFoyer': _nomFoyer.text.trim() else 'foyer': _foyer,
      });
      if (!mounted) return;
      final String message;
      if (r['nouveau'] != true) {
        message = '✅ Fiche de $prenom enregistrée.';
      } else if (r['mailEnvoye'] == true) {
        message = '✅ $prenom est invité(e) : un mail lui explique comment créer son compte.';
      } else {
        message = '✅ $prenom peut créer son compte. Le mail d\'invitation n\'est pas parti : préviens-le/la toi-même.';
      }
      Navigator.of(context).pop(message);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = e.toString();
          _envoi = false;
        });
      }
    }
  }

  Future<void> _retirer() async {
    final prenom = _prenom.text.trim().isEmpty ? _email.text : _prenom.text.trim();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Retirer $prenom ?'),
        content: const Text(
          'Cette personne ne pourra plus se connecter, et elle est déconnectée tout de suite. '
          'Ses conversations restent sur le serveur : en la réinvitant avec la même adresse, elle les retrouvera.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _envoi = true);
    try {
      await Serveur.retirerMembre(_email.text.trim().toLowerCase());
      if (mounted) Navigator.of(context).pop('✅ $prenom n\'a plus accès à Nanoune AI.');
    } catch (e) {
      if (mounted) {
        setState(() {
          _erreur = e.toString();
          _envoi = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    const bord = OutlineInputBorder();
    return Padding(
      // La fiche remonte au-dessus du clavier.
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).viewPadding.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_existant ? 'Modifier la fiche' : 'Inviter quelqu\'un', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 14),
          TextField(
            controller: _email,
            enabled: !_existant, // l'adresse identifie le compte : pour la changer, retirer puis réinviter
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Adresse mail', border: bord),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _prenom,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Prénom', border: bord),
          ),
          const SizedBox(height: 12),
          if (_admin)
            Text('Parent — ce compte gère la famille.', style: TextStyle(color: sv.inkMuted))
          else
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'enfant', label: Text('Enfant'), icon: Icon(Icons.face_outlined)),
                ButtonSegment(value: 'parent', label: Text('Parent'), icon: Icon(Icons.supervisor_account_outlined)),
              ],
              selected: {_role},
              onSelectionChanged: (v) => setState(() => _role = v.first),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _foyer,
            decoration: const InputDecoration(labelText: 'Foyer', border: bord),
            items: [
              for (final f in widget.foyers) DropdownMenuItem(value: f['id'].toString(), child: Text(f['nom'].toString())),
              const DropdownMenuItem(value: _nouveau, child: Text('Nouveau foyer…')),
            ],
            onChanged: (v) => setState(() => _foyer = v ?? _foyer),
          ),
          if (_foyer == _nouveau) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _nomFoyer,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nom du nouveau foyer', hintText: 'ex. Famille de Tom', border: bord),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _classe,
            decoration: const InputDecoration(labelText: 'Classe', border: bord),
            items: [for (final c in classesConnues) DropdownMenuItem(value: c, child: Text(c.isEmpty ? 'Non précisée' : c))],
            onChanged: (v) => setState(() => _classe = v ?? ''),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _plafond,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Dépense maximale par jour (\$)',
              helperText: 'Vide = ${widget.plafondDefaut.toStringAsFixed(2)} \$ (le plafond habituel) · 0 = sans limite',
              border: bord,
            ),
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 10),
            Text('⚠️ $_erreur', style: TextStyle(color: sv.danger)),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _envoi ? null : _enregistrer,
            style: FilledButton.styleFrom(backgroundColor: sv.teal, padding: const EdgeInsets.all(14)),
            child: Text(_envoi ? 'Un instant…' : (_existant ? 'Enregistrer' : 'Envoyer l\'invitation')),
          ),
          if (_existant && !_admin) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _envoi ? null : _retirer,
              icon: Icon(Icons.person_remove_outlined, color: sv.danger),
              label: Text('Retirer l\'accès', style: TextStyle(color: sv.danger)),
            ),
          ],
        ]),
      ),
    );
  }
}
