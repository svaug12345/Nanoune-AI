import 'package:flutter/material.dart';

import '../main.dart';
import '../services/compte.dart';
import '../services/serveur.dart';
import '../services/settings.dart';
import '../theme/sv_theme.dart';

/// Ce que l'écran affiche à un instant donné.
enum _Etape {
  connexion, // adresse mail + mot de passe
  creation, // création d'un compte : adresse, mot de passe (deux fois)
  code, // le code à 6 chiffres reçu par mail, qui termine la création
  oubli, // « mot de passe oublié » : on demande l'adresse
  oubliEnvoye, // le mail est parti : on explique la suite
  codeAcces, // l'ancien code d'accès (tant qu'il marche encore)
}

/// Écran de connexion (1.10.0) : adresse mail + mot de passe, création de compte,
/// mot de passe oublié. Le même écran sert sur le téléphone et sur le web.
///
/// Rien de sensible n'est décidé ici : c'est le serveur (dossier worker/) qui vérifie
/// le mot de passe, l'adresse autorisée, le code reçu par mail… L'écran ne fait
/// qu'envoyer ce qui est tapé et afficher la réponse.
class ConnexionScreen extends StatefulWidget {
  /// Message affiché en haut (ex. « Ta session a expiré »).
  final String? message;

  /// Ouvrir directement sur « Créer un compte » (depuis les réglages).
  final bool creation;

  const ConnexionScreen({super.key, this.message, this.creation = false});

  @override
  State<ConnexionScreen> createState() => _ConnexionScreenState();
}

class _ConnexionScreenState extends State<ConnexionScreen> {
  final s = Settings.instance;
  late var etape = widget.creation ? _Etape.creation : _Etape.connexion;
  // L'adresse du dernier compte utilisé est proposée d'office.
  late final email = TextEditingController(text: s.email);
  final motDePasse = TextEditingController();
  final encore = TextEditingController(); // le mot de passe tapé une 2e fois (création)
  final code = TextEditingController(); // code à 6 chiffres reçu par mail
  final codeAcces = TextEditingController();

  bool occupe = false; // une demande est en cours : le bouton montre une roue
  bool voir = false; // afficher le mot de passe en clair
  String? erreur; // message d'erreur (en rouge)
  late String? info = widget.message; // message d'information

  @override
  void dispose() {
    for (final c in [email, motDePasse, encore, code, codeAcces]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _email => email.text.trim();

  void _aller(_Etape e) => setState(() {
        etape = e;
        erreur = null;
        info = null;
      });

  /// Lance une demande au serveur en montrant la roue, et affiche l'erreur éventuelle.
  Future<void> _faire(Future<void> Function() action) async {
    if (occupe) return;
    setState(() {
      occupe = true;
      erreur = null;
    });
    try {
      await action();
    } on ServeurException catch (e) {
      if (mounted) setState(() => erreur = e.message);
    } catch (e) {
      if (mounted) setState(() => erreur = 'Quelque chose n\'a pas marché. Réessaie.');
    } finally {
      if (mounted) setState(() => occupe = false);
    }
  }

  /// Vérifications faites sur place avant d'appeler le serveur (qui revérifie tout).
  bool _adresseOk() {
    if (_email.contains('@') && _email.contains('.')) return true;
    setState(() => erreur = 'Tape ton adresse mail.');
    return false;
  }

  /// La session est ouverte : on entre dans l'appli.
  Future<void> _entrer(Map<String, dynamic> session) async {
    await Compte.ouvrir(session);
    navKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeShell()), (_) => false);
  }

  Future<void> _seConnecter() async {
    if (!_adresseOk()) return;
    await _faire(() async => _entrer(await Serveur.connexion(_email, motDePasse.text)));
  }

  Future<void> _creer() async {
    if (!_adresseOk()) return;
    if (motDePasse.text.length < 8) {
      setState(() => erreur = 'Le mot de passe doit faire au moins 8 caractères.');
      return;
    }
    if (motDePasse.text != encore.text) {
      setState(() => erreur = 'Les deux mots de passe ne sont pas identiques.');
      return;
    }
    await _faire(() async {
      await Serveur.creerCompte(_email, motDePasse.text);
      if (!mounted) return;
      code.clear();
      setState(() {
        etape = _Etape.code;
        info = 'Un code à 6 chiffres vient d\'être envoyé à $_email. Il est valable 15 minutes.';
      });
    });
  }

  Future<void> _confirmer() => _faire(() async => _entrer(await Serveur.confirmerCompte(_email, code.text.trim())));

  Future<void> _oubli() async {
    if (!_adresseOk()) return;
    await _faire(() async {
      await Serveur.motDePasseOublie(_email);
      if (mounted) _aller(_Etape.oubliEnvoye);
    });
  }

  /// Ancien code d'accès : même vérification qu'avant la 1.10.0.
  Future<void> _avecCode() => _faire(() async {
        final nouveau = codeAcces.text.trim();
        if (nouveau.isEmpty) throw ServeurException('Tape le code d\'accès.');
        final ancien = s.code;
        s.code = nouveau;
        Map<String, dynamic> c;
        try {
          c = await Serveur.config(); // le serveur refuse si le code est faux
        } catch (_) {
          s.code = ancien;
          rethrow;
        }
        await Compte.ouvrirAvecCode(nouveau, (c['profil'] ?? '').toString());
        navKey.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeShell()), (_) => false);
      });

  // ---- Petits morceaux d'écran ----

  Widget _champAdresse() => TextField(
        controller: email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email, AutofillHints.username],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Adresse mail', border: OutlineInputBorder()),
      );

  Widget _champMotDePasse(TextEditingController c, String label, {bool nouveau = false, VoidCallback? valider}) => TextField(
        controller: c,
        obscureText: !voir,
        autocorrect: false,
        enableSuggestions: false,
        // « newPassword » : le téléphone ou le navigateur propose d'enregistrer le mot de passe.
        autofillHints: [nouveau ? AutofillHints.newPassword : AutofillHints.password],
        textInputAction: valider == null ? TextInputAction.next : TextInputAction.go,
        onSubmitted: valider == null ? null : (_) => valider(),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: voir ? 'Cacher le mot de passe' : 'Voir le mot de passe',
            icon: Icon(voir ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => voir = !voir),
          ),
        ),
      );

  Widget _bouton(String texte, VoidCallback action) => FilledButton(
        onPressed: occupe ? null : action,
        style: FilledButton.styleFrom(backgroundColor: context.sv.teal, padding: const EdgeInsets.all(18)),
        child: occupe
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
            : Text(texte),
      );

  Widget _lien(String texte, _Etape vers) => TextButton(onPressed: occupe ? null : () => _aller(vers), child: Text(texte));

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    const espace = SizedBox(height: 14);

    // Le sous-titre et les champs dépendent de l'étape.
    final (String sousTitre, List<Widget> contenu) = switch (etape) {
      _Etape.connexion => (
          'Connecte-toi pour retrouver tes conversations.',
          [
            _champAdresse(),
            espace,
            _champMotDePasse(motDePasse, 'Mot de passe', valider: _seConnecter),
            espace,
            _bouton('Se connecter', _seConnecter),
            const SizedBox(height: 8),
            _lien('Mot de passe oublié ?', _Etape.oubli),
            _lien('Créer un compte', _Etape.creation),
            _lien('J\'ai un code d\'accès', _Etape.codeAcces),
          ]
        ),
      _Etape.creation => (
          'Crée ton compte avec ton adresse mail. Un code te sera envoyé pour vérifier que c\'est bien la tienne.',
          [
            _champAdresse(),
            espace,
            _champMotDePasse(motDePasse, 'Mot de passe (8 caractères ou plus)', nouveau: true),
            espace,
            _champMotDePasse(encore, 'Encore une fois', nouveau: true, valider: _creer),
            espace,
            _bouton('Créer mon compte', _creer),
            const SizedBox(height: 8),
            _lien('J\'ai déjà un compte', _Etape.connexion),
          ]
        ),
      _Etape.code => (
          'Regarde tes mails (et les indésirables) : tape ici le code reçu.',
          [
            TextField(
              controller: code,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofillHints: const [AutofillHints.oneTimeCode],
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _confirmer(),
              style: const TextStyle(fontSize: 24, letterSpacing: 6),
              decoration: const InputDecoration(labelText: 'Code reçu par mail', border: OutlineInputBorder(), counterText: ''),
            ),
            espace,
            _bouton('Valider', _confirmer),
            const SizedBox(height: 8),
            _lien('Je n\'ai rien reçu : recommencer', _Etape.creation),
          ]
        ),
      _Etape.oubli => (
          'Tape ton adresse mail : tu recevras un lien pour choisir un nouveau mot de passe.',
          [
            _champAdresse(),
            espace,
            _bouton('Envoyer le lien', _oubli),
            const SizedBox(height: 8),
            _lien('Retour', _Etape.connexion),
          ]
        ),
      _Etape.oubliEnvoye => (
          'Si un compte existe pour $_email, un mail vient de partir.\n\n'
              'Ouvre le lien qu\'il contient (il est valable 15 minutes et ne marche qu\'une fois), '
              'choisis ton nouveau mot de passe, puis reviens ici te connecter.',
          [
            _bouton('Retour à la connexion', () => _aller(_Etape.connexion)),
          ]
        ),
      _Etape.codeAcces => (
          'L\'ancien code d\'accès marche encore pour le moment. Pense à créer ton compte !',
          [
            TextField(
              controller: codeAcces,
              autofocus: true,
              obscureText: true,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _avecCode(),
              decoration: const InputDecoration(labelText: 'Code d\'accès', border: OutlineInputBorder()),
            ),
            espace,
            _bouton('Entrer avec le code', _avecCode),
            const SizedBox(height: 8),
            _lien('Retour', _Etape.connexion),
          ]
        ),
    };

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            // AutofillGroup : relie adresse et mot de passe pour le gestionnaire de mots de passe.
            child: AutofillGroup(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.asset('assets/logo.png', width: 64))),
                const SizedBox(height: 20),
                Text('Nanoune AI',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: sv.ink)),
                const SizedBox(height: 8),
                Text(sousTitre, textAlign: TextAlign.center, style: TextStyle(color: sv.inkMuted, fontSize: 15, height: 1.4)),
                const SizedBox(height: 20),
                if (info != null) ...[
                  Text(info!, textAlign: TextAlign.center, style: TextStyle(color: sv.teal, height: 1.4)),
                  espace,
                ],
                if (erreur != null) ...[
                  Text('⚠️ $erreur', textAlign: TextAlign.center, style: TextStyle(color: sv.danger, height: 1.4)),
                  espace,
                ],
                ...contenu,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
