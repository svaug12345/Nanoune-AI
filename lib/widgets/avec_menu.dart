import 'package:flutter/material.dart';

import 'app_drawer.dart';

// 1.8.1 — Sur ordinateur, les rubriques (Projets, Mes cours, Brevet, Langues…)
// s'ouvrent À DROITE du menu, qui reste visible (comme dans Claude), au lieu
// de prendre tout l'écran. Sur téléphone, rien ne change : page plein écran.

/// Menu de gauche affiché ou replié (bouton en haut à gauche de la discussion).
/// Partagé par toutes les pages pour qu'elles restent cohérentes.
final menuVisible = ValueNotifier<bool>(true);

/// Grand écran (ordinateur, tablette en paysage) : le menu est permanent.
bool ecranLarge(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Met [child] à droite du menu permanent, sur grand écran.
class AvecMenu extends StatelessWidget {
  final Widget child;
  const AvecMenu({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: menuVisible,
        builder: (context, visible, _) {
          if (!ecranLarge(context) || !visible) return child;
          return Row(children: [const AppDrawer(permanent: true), Expanded(child: child)]);
        },
      );
}

/// Ouvre [page] : sur grand écran, à droite du menu et sans animation de glissement
/// (seule la partie droite semble changer) ; sur téléphone, comme avant.
Future<T?> pousser<T>(BuildContext context, Widget page) {
  final route = ecranLarge(context)
      ? PageRouteBuilder<T>(
          pageBuilder: (_, _, _) => AvecMenu(child: page),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        )
      : MaterialPageRoute<T>(builder: (_) => page);
  return Navigator.of(context).push(route);
}
