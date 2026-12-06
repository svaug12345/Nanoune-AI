import 'package:flutter/material.dart';

/// Largeur maximale du contenu des écrans sur ordinateur (comme Claude : une colonne
/// centrée, lisible, au lieu de lignes étirées sur toute la largeur de l'écran).
const double largeurColonne = 780;

/// Centre son contenu et limite sa largeur à [largeur].
/// Sur téléphone (écran plus étroit), rien ne change : le contenu prend toute la place.
class Colonne extends StatelessWidget {
  final Widget child;
  final double largeur;
  const Colonne({super.key, required this.child, this.largeur = largeurColonne});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: largeur), child: child),
      );
}
