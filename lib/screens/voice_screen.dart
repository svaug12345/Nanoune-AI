import 'package:elevenlabs_agents/elevenlabs_agents.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/programme.dart';
import '../services/prompts.dart';
import '../services/settings.dart';
import '../services/sheet_logger.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';
import '../widgets/matrix.dart';
import '../widgets/messages.dart';

/// Conversation à voix haute avec l'agent ElevenLabs (cerveau : Claude).
class VoiceScreen extends StatefulWidget {
  final List<Cours> cours;
  final String? consigne; // ex. « interroge-la à l'oral »
  final String? contexte; // texte donné à l'agent à la place des cours (ex. oral du brevet)
  final String? titreSession;
  final String? accroche;
  final String? langue; // code de langue d'écoute au départ (en, de, es) ; français sinon
  const VoiceScreen(
      {super.key, this.cours = const [], this.consigne, this.contexte, this.titreSession, this.accroche, this.langue});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _Ligne {
  final bool user;
  final String text;
  _Ligne(this.user, this.text);
}

class _VoiceScreenState extends State<VoiceScreen> with SingleTickerProviderStateMixin {
  late final ConversationClient client;
  late final AnimationController pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  final lignes = <_Ligne>[];
  final scroll = ScrollController();
  String? erreur;
  String? derniereQuestion;
  String? enDirect; // ce que Nanon est en train de dire
  final debut = DateTime.now();
  bool _sauve = false;
  bool _demarrage = true; // avant la première connexion

  String get titre {
    if (widget.titreSession != null) return widget.titreSession!;
    if (widget.cours.isEmpty) return 'Discussion à l\'oral';
    return '${widget.consigne != null ? 'Interro orale' : 'Oral'} : ${widget.cours.map((c) => c.titre).join(', ')}';
  }

  @override
  void initState() {
    super.initState();
    client = ConversationClient(
      callbacks: ConversationCallbacks(
        onMessage: ({required message, required source}) => _onMessage(message, source == Role.user),
        // Ce que dit Nanon arrive par ces deux événements : en direct, puis la phrase finale.
        onTentativeUserTranscript: ({required transcript, required eventId}) {
          if (mounted && transcript.trim().isNotEmpty) {
            setState(() => enDirect = transcript);
            _suivre();
          }
        },
        onUserTranscript: ({required transcript, required eventId}) => _onMessage(transcript, true),
        onError: (message, [context]) {
          if (mounted) setState(() => erreur = message);
        },
      ),
    )..addListener(() {
        if (mounted) setState(() {});
      });
    _start();
  }

  Future<void> _start() async {
    final s = Settings.instance;
    if (s.agentId.isEmpty) {
      setState(() => erreur = 'Ajoute l\'ID de l\'agent ElevenLabs dans les réglages ⚙️.');
      return;
    }
    if (!(await Permission.microphone.request()).isGranted) {
      setState(() => erreur = 'Autorise le micro pour parler avec ton prof.');
      return;
    }
    var cours = widget.contexte ??
        (widget.cours.isEmpty
            ? 'Aucun cours choisi : discussion libre sur ses devoirs et ses questions.\n\nRÈGLES DU BREVET 2027 :\n${Programme.get('brevet')}'
            : coursTexte(widget.cours));
    if (cours.length > 60000) cours = '${cours.substring(0, 60000)}\n[…cours tronqué]';
    final sujet = widget.cours.map((c) => '« ${c.titre} »').join(' et ');
    try {
      await client.startSession(
        agentId: s.agentId,
        userId: s.prenom,
        overrides: widget.langue == null ? null : ConversationOverrides(agent: AgentOverrides(language: widget.langue)),
        dynamicVariables: {
          'prenom': s.prenom,
          // 1.11.0 : la classe et « À propos de moi ». Les indications des parents, elles,
          // ne quittent jamais le serveur : le mode vocal ne les connaît donc pas.
          'profil': [if (s.classe.isNotEmpty) 'en ${s.classe}', if (s.profil.isNotEmpty) s.profil].join(' — ').isEmpty
              ? 'non précisé'
              : [if (s.classe.isNotEmpty) 'en ${s.classe}', if (s.profil.isNotEmpty) s.profil].join(' — '),
          'cours': cours,
          'consigne': widget.consigne ??
              (widget.cours.isEmpty
                  ? 'Discussion libre : réponds à ses questions et aide-la dans son travail.'
                  : 'Réponds à ses questions sur ce cours et aide-la à le comprendre.'),
          'accroche': widget.accroche ??
              (widget.consigne != null
                  ? 'Salut ${s.prenom} ! On révise $sujet à l\'oral. Dis-moi quand tu es prête, et je te pose la première question.'
                  : widget.cours.isNotEmpty
                      ? 'Coucou ${s.prenom} ! Qu\'est-ce que tu veux savoir sur $sujet ?'
                      : 'Coucou ${s.prenom} ! Je t\'écoute, de quoi tu veux parler ?'),
        },
      );
    } catch (e) {
      if (mounted) setState(() => erreur = 'Connexion à l\'agent impossible : $e');
    } finally {
      if (mounted) setState(() => _demarrage = false);
    }
  }

  void _onMessage(String text, bool user) {
    text = text.trim();
    if (text.isEmpty) return;
    // La même phrase peut arriver par deux événements : on ne l'affiche qu'une fois.
    if (user && lignes.isNotEmpty && lignes.last.user && lignes.last.text == text) return;
    setState(() {
      lignes.add(_Ligne(user, text));
      if (user) enDirect = null;
    });
    _suivre();
    if (user) {
      derniereQuestion = derniereQuestion == null ? text : '$derniereQuestion $text';
    } else {
      SheetLogger.log(
        type: 'vocal',
        conversation: titre,
        cours: widget.cours.map((c) => c.titre).join(', '),
        question: derniereQuestion ?? '',
        reponse: text,
      );
      derniereQuestion = null;
    }
  }

  void _suivre() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients && scroll.position.pixels >= scroll.position.maxScrollExtent - 400) {
        scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _sauver() async {
    if (_sauve || !lignes.any((l) => l.user)) return; // rien d'enregistré si elle n'a pas parlé
    _sauve = true;
    await Store.saveConversation(Conversation(
      id: newId(),
      date: debut,
      maj: DateTime.now(),
      titre: titre,
      coursIds: widget.cours.map((c) => c.id).toList(),
      vocal: true,
      messages: [for (final l in lignes) Msg(role: l.user ? 'user' : 'assistant', text: l.text)],
    ));
  }

  Future<void> _terminer() async {
    if (client.status == ConversationStatus.connected) await client.endSession();
    await _sauver();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _sauver();
    if (client.status != ConversationStatus.disconnected) client.endSession();
    client.dispose();
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    final status = client.status;
    final parle = status == ConversationStatus.connected && client.isSpeaking;
    final texteStatut = erreur != null
        ? 'Oups…'
        : switch (status) {
            ConversationStatus.connecting => 'Connexion…',
            ConversationStatus.connected => client.isMuted ? 'Micro coupé' : (parle ? 'Je parle…' : 'Je t\'écoute…'),
            ConversationStatus.disconnecting => 'Au revoir…',
            ConversationStatus.disconnected => _demarrage ? 'Connexion…' : 'Terminé',
          };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _terminer();
      },
      child: Scaffold(
        backgroundColor: sv.surface,
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.close), onPressed: _terminer),
          title: Text(titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          centerTitle: true,
        ),
        body: Stack(children: [
          // Pluie Matrix discrète, un peu plus vive quand le prof parle.
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: parle ? 0.16 : 0.07,
              duration: const Duration(milliseconds: 500),
              child: const MatrixRain(fontSize: 15, speed: 10),
            ),
          ),
          SafeArea(
            top: false,
            child: Column(children: [
              // Bandeau : orbe qui respire + état.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(children: [
                  AnimatedBuilder(
                    animation: pulse,
                    builder: (_, _) {
                      final k = status != ConversationStatus.connected ? 1.0 : (parle ? 1.0 + 0.14 * pulse.value : 1.0 + 0.04 * pulse.value);
                      return Transform.scale(
                        scale: k,
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              center: const Alignment(-0.3, -0.4),
                              colors: [const Color(0xFFE9FFFC), sv.accent, sv.teal, sv.tealDeep],
                              stops: const [0, 0.3, 0.65, 1],
                            ),
                            boxShadow: [BoxShadow(color: sv.accent.withValues(alpha: 0.5), blurRadius: 24 * k)],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: GlitchText(texteStatut,
                        duree: const Duration(milliseconds: 450), style: svScore(context, size: 18).copyWith(color: sv.ink)),
                  ),
                ]),
              ),
              Divider(color: sv.line),
              Expanded(
                child: lignes.isEmpty && enDirect == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            erreur ?? 'Parle normalement, comme avec un prof.\nLa conversation s\'affiche ici.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: erreur != null ? sv.danger : sv.inkMuted, fontSize: 15, height: 1.5),
                          ),
                        ),
                      )
                    : ListView(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        children: [
                          for (final l in lignes) l.user ? MessageUser(text: l.text) : MessageIA(text: l.text),
                          if (enDirect != null) Opacity(opacity: 0.55, child: MessageUser(text: '$enDirect…')),
                          if (erreur != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(erreur!, style: TextStyle(color: sv.danger)),
                            ),
                        ],
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: BoxDecoration(
                  color: sv.surfaceRaised,
                  border: Border(top: BorderSide(color: sv.line)),
                ),
                child: Row(children: [
                  IconButton.filledTonal(
                    iconSize: 28,
                    tooltip: client.isMuted ? 'Rallumer le micro' : 'Couper le micro',
                    onPressed: status == ConversationStatus.connected ? () => client.toggleMute() : null,
                    icon: Icon(client.isMuted ? Icons.mic_off : Icons.mic),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: sv.danger, foregroundColor: sv.onTeal),
                      onPressed: _terminer,
                      icon: const Icon(Icons.call_end),
                      label: const Text('TERMINER'),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
