import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/sv_theme.dart';
import 'matrix.dart';

/// Écran de lancement : pluie Matrix, logo, nom qui se déchiffre.
/// Un appui passe directement à la suite.
class Splash extends StatefulWidget {
  final Widget Function() next;
  const Splash({super.key, required this.next});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final AnimationController _logo =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  bool _parti = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2600), _suite);
  }

  void _suite() {
    if (_parti || !mounted) return;
    _parti = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, _, _) => widget.next(),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _logo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.sv;
    return Scaffold(
      backgroundColor: sv.surface,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _suite,
        child: Stack(children: [
          const Positioned.fill(child: MatrixRain(opacity: 0.55)),
          // Halo sombre au centre pour que le logo ressorte sur la pluie.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(radius: 0.75, colors: [sv.surface, sv.surface.withValues(alpha: 0)]),
              ),
            ),
          ),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ScaleTransition(
                scale: CurvedAnimation(parent: _logo, curve: Curves.easeOutBack),
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [BoxShadow(color: sv.accent.withValues(alpha: 0.35), blurRadius: 40)],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: Image.asset('assets/logo.png'),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              GlitchText(
                'NANOUNE AI',
                duree: const Duration(milliseconds: 1300),
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: sv.ink,
                  shadows: [Shadow(color: sv.accent, blurRadius: 14)],
                ),
              ),
              const SizedBox(height: 10),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('> prête à réviser', style: GoogleFonts.jetBrainsMono(fontSize: 14, color: sv.accent)),
                const SizedBox(width: 4),
                BlinkCursor(color: sv.accent, height: 16),
              ]),
            ]),
          ),
          // Le geste SV : seul, d'une seule couleur, sans texte à côté (charte).
          Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: Center(child: Image.asset('assets/sv-mark.png', width: 40, color: sv.inkMuted)),
          ),
        ]),
      ),
    );
  }
}
