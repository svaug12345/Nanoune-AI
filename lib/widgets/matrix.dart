// =============================================================================
// matrix.dart — Les petits effets « Matrix » de l'appli
// -----------------------------------------------------------------------------
// MatrixRain   : la pluie de caractères qui tombe (fond animé).
// GlitchText   : un texte qui se « déchiffre » lettre par lettre.
// Couleurs prises dans la charte SV (sarcelle / accent), jamais de vert fluo.
// =============================================================================

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/sv_theme.dart';

const _glyphes = 'ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789NANOUE+=*<>';
final _rnd = Random();
String _glyphe() => _glyphes[_rnd.nextInt(_glyphes.length)];

/// Pluie de caractères. `opacity` règle la discrétion (0.15 = fond léger).
class MatrixRain extends StatefulWidget {
  final double opacity;
  final double fontSize;
  final double speed; // lignes par seconde, en moyenne
  const MatrixRain({super.key, this.opacity = 1, this.fontSize = 16, this.speed = 14});

  @override
  State<MatrixRain> createState() => _MatrixRainState();
}

class _Colonne {
  double tete; // position de la tête, en lignes
  double vitesse;
  int longueur;
  List<String> car = [];
  _Colonne(this.tete, this.vitesse, this.longueur);
}

class _MatrixRainState extends State<MatrixRain> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);
  final _colonnes = <_Colonne>[];
  Duration _avant = Duration.zero;
  Size _taille = Size.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration t) {
    final dt = (t - _avant).inMicroseconds / 1e6;
    _avant = t;
    if (_taille == Size.zero || dt <= 0 || dt > 0.5) return;
    final lignes = _taille.height / widget.fontSize;
    for (final c in _colonnes) {
      final avant = c.tete.floor();
      c.tete += c.vitesse * dt;
      if (c.tete.floor() != avant) {
        c.car.insert(0, _glyphe());
        if (c.car.length > c.longueur) c.car.removeLast();
      }
      if (_rnd.nextDouble() < 0.04 && c.car.length > 2) {
        c.car[1 + _rnd.nextInt(c.car.length - 1)] = _glyphe(); // un caractère « clignote »
      }
      if (c.tete - c.longueur > lignes) _reset(c, haut: true);
    }
    _repaint.value++;
  }

  void _reset(_Colonne c, {bool haut = false}) {
    c.tete = haut ? -_rnd.nextDouble() * 20 : _rnd.nextDouble() * _taille.height / widget.fontSize;
    c.vitesse = widget.speed * (0.5 + _rnd.nextDouble());
    c.longueur = 6 + _rnd.nextInt(18);
    c.car = [_glyphe()];
  }

  void _preparer(Size s) {
    if (s == _taille) return;
    _taille = s;
    final n = (s.width / widget.fontSize).ceil();
    _colonnes.clear();
    for (var i = 0; i < n; i++) {
      final c = _Colonne(0, 0, 0);
      _reset(c);
      _colonnes.add(c);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return IgnorePointer(
      child: RepaintBoundary(
        child: LayoutBuilder(builder: (_, box) {
          _preparer(box.biggest);
          return CustomPaint(
            size: box.biggest,
            painter: _RainPainter(_colonnes, widget.fontSize, sv.teal, sv.accent, widget.opacity, _repaint),
          );
        }),
      ),
    );
  }
}

class _RainPainter extends CustomPainter {
  final List<_Colonne> colonnes;
  final double fs, opacity;
  final Color corps, tete;
  // Les TextPainter coûtent cher : on les garde en cache (glyphe + niveau d'opacité).
  final _cache = <String, TextPainter>{};

  _RainPainter(this.colonnes, this.fs, this.corps, this.tete, this.opacity, Listenable repaint) : super(repaint: repaint);

  TextPainter _tp(String g, int niveau) => _cache.putIfAbsent('$g$niveau', () {
        final couleur = niveau == 10
            ? Color.lerp(tete, Colors.white, 0.55)!
            : corps.withValues(alpha: niveau / 10);
        return TextPainter(
          text: TextSpan(
            text: g,
            style: TextStyle(fontSize: fs * 0.9, color: couleur.withValues(alpha: couleur.a * opacity), fontFamily: 'monospace', height: 1),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      });

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < colonnes.length; i++) {
      final c = colonnes[i];
      final x = i * fs;
      final head = c.tete.floor();
      for (var k = 0; k < c.car.length; k++) {
        final y = (head - k) * fs;
        if (y < -fs || y > size.height) continue;
        final niveau = k == 0 ? 10 : max(1, (9 * (1 - k / c.longueur)).round());
        _tp(c.car[k], niveau).paint(canvas, Offset(x, y));
      }
    }
  }

  @override
  bool shouldRepaint(_RainPainter old) => old.opacity != opacity || old.corps != corps;
}

/// Texte qui se déchiffre : des caractères aléatoires se figent un à un.
class GlitchText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Duration duree;
  final TextAlign textAlign;
  const GlitchText(this.text,
      {super.key, this.style, this.duree = const Duration(milliseconds: 900), this.textAlign = TextAlign.start});

  @override
  State<GlitchText> createState() => _GlitchTextState();
}

class _GlitchTextState extends State<GlitchText> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: widget.duree)
    ..addListener(() => setState(() {}))
    ..forward();

  @override
  void didUpdateWidget(GlitchText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _a.forward(from: 0);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.text;
    final fige = (_a.value * t.length).floor();
    final b = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      b.write(i < fige || t[i] == ' ' ? t[i] : _glyphe());
    }
    return Text(b.toString(), style: widget.style, textAlign: widget.textAlign, maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}

/// Curseur qui clignote (pour l'effet « terminal »).
class BlinkCursor extends StatefulWidget {
  final Color color;
  final double height;
  const BlinkCursor({super.key, required this.color, this.height = 18});
  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor> with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, _) => Opacity(
          opacity: _a.value < 0.5 ? 1 : 0,
          child: Container(width: widget.height * 0.5, height: widget.height, color: widget.color),
        ),
      );
}
