# Nanoune AI — le prof particulier IA de Nanon

Appli Android (Flutter) pour prendre ses cours en photo, poser ses questions et réviser, à l'écrit avec **Claude** et à l'oral avec un **agent vocal ElevenLabs**.

## Ce que fait l'appli

L'écran principal ressemble à l'appli Claude : une conversation, un menu latéral (☰) avec les rubriques et les conversations récentes, et la même zone de saisie que Claude (sans choix du modèle : toujours Claude Opus 5.5) : **[+]** pour ajouter, **🎙️** pour parler au prof, **↑** pour envoyer.

Le **[+]** ouvre : Appareil photo, Photos, Fichiers (PDF, textes, images), Projet (ranger la conversation dans un projet) et Mes cours.

| Rubrique | Fonction |
|---|---|
| 💬 **Conversation** | Questions écrites et photos d'exercices, avec Claude. Bouton micro pour parler à voix haute avec l'agent ElevenLabs. |
| 📁 **Projets** | Comme dans Claude : des conversations regroupées, avec des **instructions** et des **fichiers** que l'IA a toujours sous les yeux (exposé, oral du brevet, chapitre…). |
| 📚 **Mes cours** | Photographier les pages d'un cours. Claude les retranscrit, trouve le titre et la matière, et fait un résumé. |
| 🧠 **Réviser** | Choisir des cours, puis : interrogation orale, explication, fiche, quiz, flashcards ou pièges fréquents. |
| 🎓 **Brevet** | Épreuves écrites (sujet blanc noté, exercice type, questions flash, méthode, interro orale) et **simulation de l'oral** avec un jury vocal, qui finit par un retour et une note estimée sur 20. |

## Le programme en mémoire

`assets/programme/` contient le programme officiel de 3e (français, maths, histoire-géo-EMC, sciences, autres matières) et les règles du brevet 2027 (écrits et oral), rédigés à partir des textes officiels en décembre 2026. Les points incertains y sont marqués « à vérifier ».

- À l'écrit, Claude reçoit tout le programme dans chaque conversation (mis en cache 1 h pour limiter le coût).
- À l'oral, l'agent reçoit le document utile à la séance (la matière interrogée, les règles de l'oral, ou les règles du brevet).

## Les logs

Chaque échange (écrit, vocal, nouveau cours) part dans une **Google Sheet** que tu peux consulter. L'installation est décrite dans [`google-sheet/Code.gs`](google-sheet/Code.gs).

- Sans réseau, les échanges attendent sur le téléphone et repartent au prochain lancement.
- Une copie complète reste aussi sur le téléphone (`journal.jsonl`).
- Les conversations vocales sont également visibles dans ElevenLabs (Agents > Conversations).

## Les clés : rien dans le dépôt

Le dépôt est public : **aucune clé n'y est**. La clé Claude se saisit dans l'appli (⚙️) et reste chiffrée sur le téléphone. L'ID de l'agent et l'URL de la Sheet peuvent être intégrés à l'APK à la compilation (fichier `config/defaults.json`, exclu de Git) : Nanon n'a alors rien à régler. Ils restent modifiables dans ⚙️ > Réglages avancés.

- **Clé API Claude** : https://console.anthropic.com > API Keys (une clé dédiée à l'appli, avec une limite de dépense).
- **ID de l'agent ElevenLabs** (`agent_…`) : aucune clé ElevenLabs n'est nécessaire, l'agent est « public ». Ne publie pas cet ID : quelqu'un qui l'aurait pourrait l'utiliser avec ton crédit.
- **URL du script Google Sheet**.

## Compiler l'APK

```
flutter pub get
flutter build apk --release --split-per-abi --target-platform android-arm64 --dart-define-from-file=config/defaults.json
```

`config/defaults.json` (non versionné) contient `{"AGENT_ID": "agent_…", "SHEET_URL": "https://script.google.com/macros/s/…/exec?cle=…"}`.

L'APK se trouve dans `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Une APK compilée ainsi contient l'ID de l'agent et l'URL de la Sheet : ne la publie pas en public. Les APK des releases GitHub sont compilées sans ce fichier : les deux valeurs se saisissent dans ⚙️.

**Signature** : l'APK est signée avec `android/nanoun-release.jks`, en suivant `android/key.properties`. Ces deux fichiers sont exclus de Git et doivent être **sauvegardés en lieu sûr**. Sans eux, une nouvelle version ne pourra pas s'installer par-dessus l'ancienne : il faudrait désinstaller, et donc perdre les cours enregistrés.

## Structure

```
lib/
  main.dart                  démarrage, thème
  services/claude.dart       appels à l'API Claude (streaming, lecture des cours)
  services/prompts.dart      consignes du prof et façons de réviser
  services/sheet_logger.dart envoi des logs vers la Google Sheet
  services/store.dart        cours, conversations, projets et fichiers stockés sur le téléphone
  services/fichiers.dart     choix de fichiers (canal Android) et envoi à Claude (PDF, texte, image)
  screens/projets_screen.dart projets : instructions, fichiers, conversations
  screens/voice_screen.dart  mode vocal (agent ElevenLabs)
  screens/brevet_screen.dart rubrique Brevet (écrits, oral)
  services/programme.dart    programme de 3e embarqué
  widgets/app_drawer.dart    menu latéral
  theme/sv_theme.dart        charte SV (couleurs, polices), thème sombre
  widgets/matrix.dart        effets Matrix : pluie de caractères, texte qui se déchiffre
  widgets/splash.dart        écran de lancement
assets/icon/                 logo et icône (régénérer : dart run flutter_launcher_icons)
google-sheet/Code.gs         script à coller dans la Google Sheet
version-web/                 première version (appli web + serveur Node)
```
