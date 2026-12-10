import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';

/// Une version publiée sur GitHub.
class Version {
  final String numero; // ex. 1.4.0
  final String notes;
  final String apkUrl;
  final int taille;
  const Version(this.numero, this.notes, this.apkUrl, this.taille);
}

/// Mises à jour : on compare avec la dernière release GitHub du projet,
/// puis on télécharge l'APK et on ouvre l'installateur Android.
class MiseAJour {
  static const _api = 'https://api.github.com/repos/svaug12345/Nanoune-AI/releases/latest';
  static const _cleRefus = 'maj_refus'; // "version|date" de la dernière proposition refusée

  static Future<String> versionActuelle() async => (await PackageInfo.fromPlatform()).version;

  /// La dernière version si elle est plus récente que celle installée, sinon null.
  /// Lève une exception si GitHub est injoignable.
  static Future<Version?> chercher() async {
    final r = await http.get(Uri.parse(_api), headers: {'accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('GitHub a répondu ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final numero = (j['tag_name'] as String? ?? '').replaceFirst(RegExp('^v'), '');
    final apk = (j['assets'] as List? ?? []).cast<Map<String, dynamic>>().where((a) => (a['name'] as String).endsWith('.apk'));
    if (numero.isEmpty || apk.isEmpty) return null;
    if (_comparer(numero, await versionActuelle()) <= 0) return null;
    return Version(numero, (j['body'] as String? ?? '').trim(), apk.first['browser_download_url'] as String,
        (apk.first['size'] as num?)?.toInt() ?? 0);
  }

  static int _comparer(String a, String b) {
    List<int> p(String v) => v.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    final x = p(a), y = p(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  /// Au lancement : vérifie sans bruit, et propose la mise à jour si besoin
  /// (au plus une fois par jour pour une version déjà refusée).
  static Future<void> verifierAuLancement(BuildContext context) async {
    try {
      final v = await chercher();
      if (v == null || !context.mounted) return;
      final p = await SharedPreferences.getInstance();
      final refus = (p.getString(_cleRefus) ?? '').split('|');
      if (refus.length == 2 && refus[0] == v.numero) {
        final quand = DateTime.tryParse(refus[1]);
        if (quand != null && DateTime.now().difference(quand).inHours < 24) return;
      }
      if (!context.mounted) return;
      final ok = await proposer(context, v);
      if (!ok) await p.setString(_cleRefus, '${v.numero}|${DateTime.now().toIso8601String()}');
    } catch (_) {
      // Pas de réseau : on réessaiera au prochain lancement.
    }
  }

  /// Affiche la nouvelle version ; renvoie true si l'installation a été lancée.
  static Future<bool> proposer(BuildContext context, Version v) async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Nouvelle version ${v.numero}'),
        content: SingleChildScrollView(
          // 1.11.1 : le détail des nouveautés n'est montré qu'aux parents. Un enfant (ou
          // l'ancien code d'accès) voit seulement qu'une mise à jour est disponible.
          child: Text(v.notes.isEmpty || Settings.instance.role != 'parent'
              ? 'Une nouvelle version de Nanoune AI est disponible.'
              : v.notes),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Plus tard')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Mettre à jour')),
        ],
      ),
    );
    if (oui != true || !context.mounted) return false;
    return installer(context, v);
  }

  /// Télécharge l'APK avec une barre de progression, puis ouvre l'installateur.
  static Future<bool> installer(BuildContext context, Version v) async {
    final progres = ValueNotifier<double?>(null);
    final client = http.Client();
    var annule = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Téléchargement…'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progres,
          builder: (_, x, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: x),
            const SizedBox(height: 10),
            Text(x == null ? 'Connexion…' : '${(x * 100).round()} %'),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () {
                annule = true;
                client.close();
                Navigator.pop(c);
              },
              child: const Text('Annuler')),
        ],
      ),
    );
    try {
      final rep = await client.send(http.Request('GET', Uri.parse(v.apkUrl)));
      if (rep.statusCode != 200) throw Exception('téléchargement refusé (${rep.statusCode})');
      final total = rep.contentLength ?? v.taille;
      final dossier = await getTemporaryDirectory();
      final f = File('${dossier.path}/NanouneAI-${v.numero}.apk');
      final sink = f.openWrite();
      var recu = 0;
      await for (final morceau in rep.stream) {
        sink.add(morceau);
        recu += morceau.length;
        if (total > 0) progres.value = recu / total;
      }
      await sink.close();
      if (annule || !context.mounted) return false;
      Navigator.of(context, rootNavigator: true).pop();
      // Android demande, la première fois, d'autoriser l'appli à installer des applications.
      final r = await OpenFilex.open(f.path, type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) throw Exception(r.message);
      return true;
    } catch (e) {
      if (annule || !context.mounted) return false;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⚠️ Mise à jour impossible : $e')));
      return false;
    } finally {
      client.close();
    }
  }
}
