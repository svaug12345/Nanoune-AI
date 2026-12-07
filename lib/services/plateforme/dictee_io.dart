import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Canal vers le code Android (android/app/src/main/kotlin/…/MainActivity.kt).
/// Dans un sens : « demarrer » / « arreter ».
/// Dans l'autre, Android nous envoie « texte » (ce qu'il a compris jusqu'ici)
/// puis « fin » (avec un message d'erreur, ou null si tout s'est bien passé).
const _canal = MethodChannel('fr.svaug.nanoun_ai/dictee');

void Function(String texte)? _surTexte;
void Function(String? erreur)? _surFin;
bool _branche = false;

bool dicteePossible() => Platform.isAndroid;

Future<String?> demarrerDictee({
  required void Function(String texte) onTexte,
  required void Function(String? erreur) onFin,
}) async {
  if (!Platform.isAndroid) return 'La dictée n\'est pas disponible ici.';
  // Le micro doit être autorisé (Android le demande la première fois).
  final ok = await Permission.microphone.request();
  if (!ok.isGranted) return 'Autorise le micro pour pouvoir dicter 🎙️';
  _surTexte = onTexte;
  _surFin = onFin;
  if (!_branche) {
    _canal.setMethodCallHandler(_recu);
    _branche = true;
  }
  try {
    await _canal.invokeMethod('demarrer', {'langue': 'fr-FR'});
    return null;
  } on PlatformException catch (e) {
    return e.message ?? 'La dictée n\'a pas pu démarrer.';
  }
}

Future<void> arreterDictee() async {
  if (!Platform.isAndroid) return;
  try {
    await _canal.invokeMethod('arreter');
  } catch (_) {}
}

/// Messages envoyés par Android.
Future<dynamic> _recu(MethodCall appel) async {
  switch (appel.method) {
    case 'texte':
      _surTexte?.call((appel.arguments ?? '') as String);
    case 'fin':
      final fin = _surFin;
      _surTexte = null;
      _surFin = null;
      fin?.call(appel.arguments as String?);
  }
}
