import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'stockage_base.dart';

/// Version téléphone : des fichiers dans le dossier privé de l'appli.
class StockageFichiers implements Stockage {
  late Directory _racine;

  File _f(String chemin) => File('${_racine.path}/$chemin');

  @override
  Future<void> init() async {
    _racine = await getApplicationDocumentsDirectory();
  }

  @override
  Future<String?> lireTexte(String chemin) async {
    final f = _f(chemin);
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> ecrireTexte(String chemin, String texte) async {
    final f = _f(chemin);
    await f.parent.create(recursive: true);
    // Écriture dans un fichier temporaire puis renommage : un fichier n'est jamais à moitié écrit.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(texte);
    await tmp.rename(f.path);
  }

  @override
  Future<void> ajouterTexte(String chemin, String texte) async {
    final f = _f(chemin);
    await f.parent.create(recursive: true);
    await f.writeAsString(texte, mode: FileMode.append);
  }

  @override
  Future<Uint8List?> lireOctets(String chemin) async {
    final f = _f(chemin);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> ecrireOctets(String chemin, Uint8List octets) async {
    final f = _f(chemin);
    await f.parent.create(recursive: true);
    await f.writeAsBytes(octets);
  }

  @override
  Future<void> supprimer(String chemin) async {
    final f = _f(chemin);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<String>> lister(String dossier) async {
    final d = Directory('${_racine.path}/$dossier');
    if (!await d.exists()) return [];
    return d.listSync().whereType<File>().map((f) => f.uri.pathSegments.last).toList();
  }

  @override
  Future<Uint8List?> lireCheminAbsolu(String chemin) async {
    final f = File(chemin);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<String?> fichierTemporaire(String nom, Uint8List octets) async {
    final d = await getTemporaryDirectory();
    final f = File('${d.path}/${nom.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '_')}');
    await f.writeAsBytes(octets);
    return f.path;
  }
}

Stockage creerStockage() => StockageFichiers();
