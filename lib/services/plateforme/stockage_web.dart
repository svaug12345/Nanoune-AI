import 'dart:convert';
import 'dart:typed_data';

import 'stockage_base.dart';

/// Version web : tout en mémoire. Au chargement de la page, la synchronisation
/// récupère les conversations, projets et cours depuis le serveur.
class StockageMemoire implements Stockage {
  final _donnees = <String, Uint8List>{};

  @override
  Future<void> init() async {}

  @override
  Future<String?> lireTexte(String chemin) async {
    final o = _donnees[chemin];
    return o == null ? null : utf8.decode(o);
  }

  @override
  Future<void> ecrireTexte(String chemin, String texte) async => _donnees[chemin] = utf8.encode(texte);

  @override
  Future<void> ajouterTexte(String chemin, String texte) async {
    // Le journal local ne sert à rien sur le web (il part vers la Sheet) : on garde juste la file d'attente.
    final avant = await lireTexte(chemin) ?? '';
    _donnees[chemin] = utf8.encode(avant + texte);
  }

  @override
  Future<Uint8List?> lireOctets(String chemin) async => _donnees[chemin];

  @override
  Future<void> ecrireOctets(String chemin, Uint8List octets) async => _donnees[chemin] = octets;

  @override
  Future<void> supprimer(String chemin) async => _donnees.remove(chemin);

  @override
  Future<List<String>> lister(String dossier) async => [
        for (final k in _donnees.keys)
          if (k.startsWith('$dossier/') && !k.substring(dossier.length + 1).contains('/')) k.substring(dossier.length + 1)
      ];

  @override
  Future<Uint8List?> lireCheminAbsolu(String chemin) async => null;

  @override
  Future<String?> fichierTemporaire(String nom, Uint8List octets) async => null;
}

Stockage creerStockage() => StockageMemoire();
