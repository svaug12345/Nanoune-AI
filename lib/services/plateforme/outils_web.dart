import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Écoute les Ctrl+V de la page : si le presse-papiers contient une image ou un fichier
/// (capture d'écran, image copiée…), [recu] le reçoit. Le texte, lui, est collé
/// normalement par la zone de saisie.
web.EventListener? _ecouteur;

void ecouterCollage(void Function(Uint8List octets, String mime, String nom) recu) {
  arreterCollage();
  _ecouteur = ((web.Event e) {
    final fichiers = (e as web.ClipboardEvent).clipboardData?.files;
    if (fichiers == null || fichiers.length == 0) return;
    for (var i = 0; i < fichiers.length; i++) {
      final f = fichiers.item(i);
      if (f == null) continue;
      final nom = f.name.isEmpty ? 'Collage.png' : f.name;
      final type = f.type;
      f.arrayBuffer().toDart.then((b) => recu(b.toDart.asUint8List(), type, nom));
    }
  }).toJS;
  web.document.addEventListener('paste', _ecouteur);
}

void arreterCollage() {
  if (_ecouteur != null) web.document.removeEventListener('paste', _ecouteur);
  _ecouteur = null;
}

/// Retire l'écran de chargement de la page (web/index.html) une fois l'appli prête.
/// 1.8.5 : on demande à la page de le faire en fondu (fonction JavaScript
/// `finChargement`) ; si elle n'existe pas, on le supprime directement.
void retirerChargement() {
  final fin = globalContext['finChargement'];
  if (fin != null) {
    globalContext.callMethod<JSAny?>('finChargement'.toJS);
  } else {
    web.document.getElementById('chargement')?.remove();
  }
}
