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

## Version web et synchronisation (1.7.0)

- **Version web** : https://baiji.fr/Nanoune-AI/ (publiée par le robot `.github/workflows/web.yml` sur GitHub Pages). Nanon se connecte avec **son compte** (adresse mail + mot de passe), une fois par appareil.
- **Serveur** (`worker/`, Cloudflare Worker + Durable Object SQLite, déployé par `.github/workflows/worker.yml`) :
  - garde la clé Claude (jamais dans l'appli ni dans la page web) ;
  - stocke conversations, projets, cours, photos et fichiers, pour les retrouver sur tous les appareils ;
  - applique le **plafond de dépense par jour**, commun au téléphone et au web (`PLAFOND_JOUR` dans `worker/wrangler.toml`) ;
  - relaie le journal vers la Google Sheet.
- **Synchronisation** (`lib/services/synchro.dart`) : chaque modification est envoyée au serveur ; au démarrage, à l'ouverture du menu et toutes les 2 minutes, l'appli récupère ce qui a changé ailleurs. Sans réseau, tout reste en file d'attente.
- Sans compte ni code d'accès, une appli Android déjà réglée avec une clé Claude continue de fonctionner comme avant (données sur le téléphone seulement).
- Secrets GitHub du serveur : `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `ANTHROPIC_API_KEY`, `CODE_ACCES`, `CODES`, `ELEVENLABS_AGENT_ID`, `SHEET_URL`.

## Connexion par compte (1.10.0)

Chacun se connecte avec **son adresse mail et un mot de passe**, sur le téléphone comme sur le web. Tout est géré par le serveur (`worker/`) :

- **Créer un compte** : seules les personnes invitées le peuvent (voir « Famille » plus bas). Un code à 6 chiffres est envoyé par mail (service Resend, expéditeur `noreply@baiji.fr`) pour vérifier que l'adresse appartient bien à la personne.
- **Mot de passe oublié** : un lien arrive par mail, valable 15 minutes, utilisable une seule fois. Il ouvre une page du serveur où l'on choisit le nouveau mot de passe ; tous les appareils sont alors déconnectés.
- **Stockage** : les comptes sont dans un Durable Object Cloudflare « Comptes » avec sa base SQLite (`worker/src/comptes.js`). Les mots de passe sont hachés avec **scrypt** (jamais en clair) ; les jetons de session et de lien ne sont gardés que sous forme d'empreinte.
- **Session** : un jeton aléatoire, gardé chiffré sur l'appareil, valable 30 jours (prolongé tant qu'on se sert de l'appli).
- **Freins** : 8 mauvais mots de passe par quart d'heure et par adresse, 4 mails par heure et par adresse, 40 mails par jour en tout.
- **Journal et plafond** : chaque ligne du journal porte l'adresse du compte (colonne « Compte », écrite par le serveur) et l'appareil (« android » ou « web ») ; le plafond de dépense par jour s'applique par compte.
- **Ancien code d'accès** : il marche encore tant que `CODE_ACCES_ACTIF = "oui"` dans `worker/wrangler.toml` (bouton « J'ai un code d'accès » sur l'écran de connexion).

Réglages à poser à la main dans Cloudflare (Workers > nanoune-ai > Settings > Variables and Secrets), en type « Secret » :

| Secret | Contenu |
|---|---|
| `RESEND_API_KEY` | la clé API Resend (envoi des mails) |
| `ADMINISTRATEUR` | (1.11.0) l'adresse mail du compte qui gère la famille : le seul à voir l'écran « Famille » |
| `ADRESSES_AUTORISEES` | (ancien) `adresse=coffre, adresse=coffre`. Lu une seule fois, au premier démarrage de la 1.11.0, pour remplir la liste des membres ; ensuite il ne sert plus. |

## Famille : parents et enfants (1.11.0)

- **Qui peut se connecter** : les personnes de la liste des membres, gardée par le serveur (table `membres` de `worker/src/comptes.js`). Elle se gère **depuis l'appli**, écran « Famille » (menu latéral), réservé au compte `ADMINISTRATEUR` : inviter (un mail part), changer le rôle, la classe, le plafond de dépense, retirer l'accès. Plus besoin de passer par Cloudflare.
- **Foyers** : chaque personne appartient à un foyer. Un parent ne voit que les enfants de **son** foyer ; les foyers ne se voient pas entre eux.
- **Parent** : il garde son propre espace (ses conversations) et trouve dans le menu « Mes enfants ». L'espace d'un enfant s'ouvre en **lecture seule** : discussions, cours, projets. Le serveur refuse toute écriture et tout appel à Claude faits avec l'en-tête `X-Enfant` : même une appli modifiée ne peut rien déclencher. Rien n'est copié sur l'appareil du parent, et rien ne le signale dans l'appli de l'enfant.
- **Contextes** : le parent écrit des indications pour le prof (onglet « Contexte » de l'espace de l'enfant) ; elles restent sur le serveur et ne sont **jamais envoyées à l'appli de l'enfant**. L'enfant écrit « À propos de moi » dans ses réglages ; son parent peut le lire. Le serveur ajoute les deux aux consignes envoyées à Claude, avec l'ordre de ne pas citer les indications des parents.
- **Classe** : indiquée par le parent ou à l'invitation. Le prof s'y adapte ; « Brevet » et « Programme de 3e » ne sont proposés qu'aux élèves de 3e (ou tant que la classe n'est pas précisée).
- **Plafond** : par compte, réglé dans l'écran « Famille » (vide = le plafond habituel `PLAFOND_JOUR`, 0 = sans limite).
- **Ancien code d'accès** : ni rôle ni famille ; il ouvre seulement son coffre, comme avant.

Tests (sans rien appeler de réel) : `outils_test/test_comptes.py` (le serveur) et `outils_test/scenario.py` (l'appli web dans un navigateur), lancés par `.github/workflows/test-web.yml`.

## Le programme en mémoire

`assets/programme/` contient le programme officiel de 3e et les règles du brevet 2027 (écrits et oral), rédigés à partir des textes officiels en décembre 2026. Les points incertains y sont marqués « à vérifier ».

Pour limiter la dépense, ces documents ne sont **plus envoyés dans chaque conversation** (c'était environ 80 000 jetons, soit 0,65 $ par conversation) :

- Conversation normale : rien n'est joint ; un résumé de 5 lignes des changements du brevet 2027 est dans les consignes.
- Rubrique **Brevet**, épreuve écrite : règles du brevet + programme de la matière choisie.
- Préparation de l'oral (écrit) : règles de l'oral.
- Mode vocal : l'agent ElevenLabs reçoit le document utile à la séance (coût ElevenLabs, pas Claude).

Le cache dure 5 minutes (écriture à 1,25× le prix, relecture à 0,1×).

## Plafond de dépense

⚙️ > Connexions (parent) > **Plafond de dépense par jour** (1,50 $ par défaut, 0 = aucun). Une fois atteint, l'appli refuse les questions écrites jusqu'au lendemain : ça protège la limite mensuelle de l'espace de travail Claude. Le coût est une estimation calculée sur le téléphone (tarif Opus 5.5) ; la vraie facture est dans la Console Claude.

## Les logs

Chaque échange (écrit, vocal, nouveau cours) part dans une **Google Sheet** que tu peux consulter. L'installation et la mise à jour sont décrites dans [`google-sheet/Code.gs`](google-sheet/Code.gs).

- Onglet **Journal** : une ligne par échange, avec les jetons (entrée, sortie, cache écrit, cache lu), le **coût estimé**, le modèle, ce qui a été joint (projet, documents, cours, nombre de messages) et le cumul du jour.
- Onglet **Synthèse** : dépense par jour, par type d'échange et les 15 échanges les plus chers.
- Sans réseau, les échanges attendent sur le téléphone et repartent au prochain lancement.
- Une copie complète reste aussi sur le téléphone (`journal.jsonl`).
- Les conversations vocales sont également visibles dans ElevenLabs (Agents > Conversations).

## Les clés : rien dans le dépôt

Le dépôt est public : **aucune clé n'y est**. La clé Claude se saisit dans l'appli (⚙️) et reste chiffrée sur le téléphone. L'ID de l'agent et l'URL de la Sheet peuvent être intégrés à l'APK à la compilation (fichier `config/defaults.json`, exclu de Git) : Nanon n'a alors rien à régler. Ils restent modifiables dans ⚙️ > Réglages avancés.

- **Clé API Claude** : https://console.anthropic.com > API Keys (une clé dédiée à l'appli, avec une limite de dépense).
- **ID de l'agent ElevenLabs** (`agent_…`) : aucune clé ElevenLabs n'est nécessaire, l'agent est « public ». Ne publie pas cet ID : quelqu'un qui l'aurait pourrait l'utiliser avec ton crédit.
- **URL du script Google Sheet**.

## Compiler et publier (sans PC)

Le robot GitHub [`.github/workflows/publier.yml`](.github/workflows/publier.yml) compile l'APK signée et publie la release `vX.Y.Z` avec `NanouneAI.apk`. L'appli la propose ensuite toute seule.

- **Automatique** : dès que `pubspec.yaml` change sur `main` (ex. fusion d'une PR qui monte la version).
- **À la main** : appli GitHub > Actions > « Publier Nanoune AI » > Run workflow.
- Les notes de version viennent de [`CHANGELOG.md`](CHANGELOG.md) (section de la version).
- Secrets à créer une fois (Settings > Secrets and variables > Actions) : `KEYSTORE_BASE64` (la clé `android/nanoun-release.jks` en base64), `STOREPASSWORD`, `KEYALIAS`, `KEYPASSWORD` (valeurs de `android/key.properties`).

Les APK des releases sont compilées sans `config/defaults.json` : l'ID de l'agent et l'URL de la Sheet se saisissent dans ⚙️.

**Compiler sur le PC (si besoin)** :

```
flutter pub get
flutter build apk --release --split-per-abi --target-platform android-arm64 --dart-define-from-file=config/defaults.json
```

Une APK compilée avec `config/defaults.json` contient l'ID de l'agent et l'URL de la Sheet : ne la publie pas en public.

**Signature** : `android/nanoun-release.jks` et `android/key.properties` sont exclus de Git et doivent être **sauvegardés en lieu sûr**. Sans eux, une nouvelle version ne pourra pas s'installer par-dessus l'ancienne : il faudrait désinstaller, et donc perdre les cours enregistrés.

## Structure

```
lib/
  main.dart                  démarrage, thème
  services/claude.dart       appels à l'API Claude (streaming, lecture des cours)
  services/prompts.dart      consignes du prof et façons de réviser
  services/sheet_logger.dart envoi des logs vers la Google Sheet
  services/store.dart        cours, conversations, projets et fichiers stockés sur le téléphone
  services/serveur.dart      appels au serveur (worker/)
  services/compte.dart       ouverture et fermeture de session sur l'appareil
  screens/connexion_screen.dart  écran de connexion (compte, création, mot de passe oublié)
  screens/enfant_screen.dart  espace d'un enfant vu par son parent (lecture seule) et contexte
  screens/famille_screen.dart écran « Famille » : inviter, rôles, classes, plafonds
  services/synchro.dart      synchronisation téléphone / web
  services/medias.dart       photos et fichiers (références « m:… »)
  services/plateforme/       stockage et client HTTP (téléphone ou navigateur)
  services/conso.dart        coût estimé de chaque appel, plafond de dépense par jour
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
worker/src/index.js          serveur : relais Claude, journal, coffres, routes /compte/…
worker/src/comptes.js        comptes, membres et foyers, mots de passe hachés, sessions, liens à usage unique
worker/src/pages.js          mails (Resend) et page « nouveau mot de passe »
outils_test/                 faux services et tests (serveur et appli web)
version-web/                 première version (appli web + serveur Node)
```
