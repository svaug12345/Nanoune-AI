# Nanoune AI — le prof particulier IA de Nanon

Appli Android (Flutter) pour prendre ses cours en photo, poser ses questions et réviser, à l'écrit avec **Claude** et à l'oral avec un **agent vocal ElevenLabs**.

## Ce que fait l'appli

| Onglet | Fonction |
|---|---|
| 💬 **Discuter** | Questions écrites et photos d'exercices, avec Claude (API Anthropic). |
| 🎙️ **Parler** (bouton) | Conversation à voix haute avec l'agent ElevenLabs « Prof de Nanon », dont le cerveau est Claude Sonnet 5.5. |
| 📚 **Mes cours** | Photographier les pages d'un cours. Claude les retranscrit, trouve le titre et la matière, et fait un résumé. |
| 🧠 **Réviser** | Choisir des cours, puis : interrogation orale, explication, fiche, quiz, flashcards ou pièges fréquents. |
| 🕘 **Historique** | Reprendre une conversation écrite ou relire une conversation vocale. |

## Les logs

Chaque échange (écrit, vocal, nouveau cours) part dans une **Google Sheet** que tu peux consulter. L'installation est décrite dans [`google-sheet/Code.gs`](google-sheet/Code.gs).

- Sans réseau, les échanges attendent sur le téléphone et repartent au prochain lancement.
- Une copie complète reste aussi sur le téléphone (`journal.jsonl`).
- Les conversations vocales sont également visibles dans ElevenLabs (Agents > Conversations).

## Les clés : rien dans le dépôt

Le dépôt est public : **aucune clé n'y est**. Tout se règle dans l'appli (⚙️), et les valeurs sont stockées chiffrées sur le téléphone :

- **Clé API Claude** : https://console.anthropic.com > API Keys (une clé dédiée à l'appli, avec une limite de dépense).
- **ID de l'agent ElevenLabs** (`agent_…`) : aucune clé ElevenLabs n'est nécessaire, l'agent est « public ». Ne publie pas cet ID : quelqu'un qui l'aurait pourrait l'utiliser avec ton crédit.
- **URL du script Google Sheet**.

## Compiler l'APK

```
flutter pub get
flutter build apk --release
```

L'APK se trouve dans `build/app/outputs/flutter-apk/app-release.apk`.

**Signature** : l'APK est signée avec `android/nanoun-release.jks`, en suivant `android/key.properties`. Ces deux fichiers sont exclus de Git et doivent être **sauvegardés en lieu sûr**. Sans eux, une nouvelle version ne pourra pas s'installer par-dessus l'ancienne : il faudrait désinstaller, et donc perdre les cours enregistrés.

## Structure

```
lib/
  main.dart                  navigation (4 onglets)
  services/claude.dart       appels à l'API Claude (streaming, lecture des cours)
  services/prompts.dart      consignes du prof et façons de réviser
  services/sheet_logger.dart envoi des logs vers la Google Sheet
  services/store.dart        cours et conversations stockés sur le téléphone
  screens/voice_screen.dart  mode vocal (agent ElevenLabs)
  theme/sv_theme.dart        charte SV (couleurs, polices), thème sombre
  widgets/matrix.dart        effets Matrix : pluie de caractères, texte qui se déchiffre
  widgets/splash.dart        écran de lancement
assets/icon/                 logo et icône (régénérer : dart run flutter_launcher_icons)
google-sheet/Code.gs         script à coller dans la Google Sheet
version-web/                 première version (appli web + serveur Node)
```
