import 'package:flutter/material.dart';

import '../screens/projets_screen.dart' show choisirProjetPourConversation;
import '../services/chat_controller.dart';
import '../services/store.dart';
import '../theme/sv_theme.dart';

/// Les actions possibles sur une conversation (menu « ⋯ », comme dans Claude).
enum ActionConv { epingler, renommer, projet, archiver, supprimer }

/// Les lignes du menu « ⋯ » d'une conversation.
List<PopupMenuEntry<ActionConv>> entreesMenuConv(BuildContext context, Conversation c) {
  final sv = context.sv;
  PopupMenuItem<ActionConv> ligne(ActionConv a, IconData icone, String texte, {Color? couleur}) => PopupMenuItem(
        value: a,
        height: 44,
        child: Row(children: [
          Icon(icone, size: 19, color: couleur ?? sv.ink),
          const SizedBox(width: 12),
          Text(texte, style: TextStyle(color: couleur)),
        ]),
      );
  return [
    ligne(ActionConv.epingler, c.epingle ? Icons.push_pin : Icons.push_pin_outlined, c.epingle ? 'Désépingler' : 'Épingler'),
    ligne(ActionConv.renommer, Icons.edit_outlined, 'Renommer'),
    if (!c.vocal) ligne(ActionConv.projet, Icons.folder_outlined, c.projetId == null ? 'Ajouter au projet' : 'Changer de projet'),
    ligne(ActionConv.archiver, c.archive ? Icons.unarchive_outlined : Icons.archive_outlined, c.archive ? 'Désarchiver' : 'Archiver'),
    const PopupMenuDivider(),
    ligne(ActionConv.supprimer, Icons.delete_outline, 'Supprimer', couleur: sv.danger),
  ];
}

/// Le même menu, en feuille qui monte du bas (appui long sur téléphone).
Future<void> menuConvEnFeuille(BuildContext context, Conversation c) async {
  final a = await showModalBottomSheet<ActionConv>(
    context: context,
    builder: (f) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(c.titre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final e in entreesMenuConv(f, c))
          if (e is PopupMenuItem<ActionConv>)
            InkWell(onTap: () => Navigator.pop(f, e.value), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), child: e.child))
          else
            const Divider(height: 1),
      ]),
    ),
  );
  if (a != null && context.mounted) await faireActionConv(context, c, a);
}

/// Exécute une action du menu sur la conversation [c].
Future<void> faireActionConv(BuildContext context, Conversation c, ActionConv a) async {
  final ctrl = ChatController.instance;
  // Si c'est la conversation ouverte, on modifie l'objet que la discussion utilise :
  // sinon, le prochain message enregistrerait l'ancienne version (et annulerait le changement).
  final ouverte = ctrl.conv?.id == c.id;
  final cible = ouverte ? ctrl.conv! : c;

  switch (a) {
    case ActionConv.epingler:
      cible.epingle = !cible.epingle;
      if (cible.epingle) cible.archive = false; // épingler une conversation archivée la ressort
      await Store.saveConversation(cible);
    case ActionConv.renommer:
      final nouveau = await _demanderTitre(context, cible.titre);
      if (nouveau == null || nouveau.isEmpty) return;
      cible.titre = nouveau;
      await Store.saveConversation(cible);
    case ActionConv.projet:
      if (!context.mounted) return;
      await choisirProjetPourConversation(context, conv: cible);
    case ActionConv.archiver:
      cible.archive = !cible.archive;
      if (cible.archive) cible.epingle = false;
      await Store.saveConversation(cible);
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(cible.archive ? 'Conversation archivée (dans « Tout l\'historique »)' : 'Conversation désarchivée'),
          duration: const Duration(seconds: 2),
        ));
      }
    case ActionConv.supprimer:
      if (!await _confirmerSuppression(context, cible)) return;
      await Store.deleteConversation(cible);
      if (ouverte) ctrl.nouvelle(); // la discussion ouverte n'existe plus : page vide
  }
  ctrl.actualiser(); // titre en haut de l'écran, menu latéral…
}

Future<String?> _demanderTitre(BuildContext context, String actuel) {
  final champ = TextEditingController(text: actuel);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Renommer la conversation'),
      content: TextField(
        controller: champ,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Nouveau titre'),
        onSubmitted: (v) => Navigator.pop(d, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(d, champ.text.trim()), child: const Text('Renommer')),
      ],
    ),
  );
}

Future<bool> _confirmerSuppression(BuildContext context, Conversation c) async {
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Supprimer la conversation ?'),
      content: Text('« ${c.titre} » sera supprimée sur tous tes appareils. Pour la garder sans l\'avoir sous les yeux, tu peux plutôt l\'archiver.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Annuler')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: d.sv.danger),
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  return ok == true;
}
