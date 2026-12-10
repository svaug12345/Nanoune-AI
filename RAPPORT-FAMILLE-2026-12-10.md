# Rapport — comptes parent et enfant dans Nanoune AI (10 décembre 2026)

**Pull request : https://github.com/svaug12345/Nanoune-AI/pull/23**
Branche : `famille-2026-12-10`. Rien n'a été poussé sur `main`, rien n'a été déployé, aucun compte n'a été créé, le relais en ligne et le robot de publication n'ont pas été touchés.

## 1. Ce qui a été fait

L'appli passe en **version 1.11.0**. Tes huit réponses, et ce qui est livré :

| Ton choix | Ce qui est livré |
|---|---|
| Plusieurs foyers séparés | Chaque personne appartient à un **foyer**. Un parent ne voit que les enfants de son foyer ; le relais refuse tout le reste. |
| Invitations : toi seul, depuis l'appli | Nouvel écran **« Famille »** dans le menu, visible uniquement avec ton compte. « Inviter quelqu'un » : adresse mail, prénom, parent ou enfant, foyer (existant ou nouveau), classe, plafond. La personne reçoit un mail et crée elle-même son mot de passe. **Plus besoin d'aller dans Cloudflare** pour ajouter ou retirer quelqu'un. |
| Le parent voit tout, sans que l'enfant le voie | Menu **« Mes enfants »** chez le parent. L'espace de l'enfant s'ouvre en **lecture seule** : discussions (avec les photos), cours, projets. Aucune zone de saisie. Rien n'apparaît dans l'appli de l'enfant. |
| Le parent ne peut rien déclencher | C'est le **relais** qui l'interdit, pas seulement l'écran : au nom d'un enfant, il n'accepte que des lectures. Écrire, supprimer ou faire parler Claude est refusé (testé). |
| Contexte : le parent lit tout | Onglet **« Contexte »** de l'espace de l'enfant : tes indications pour le prof. Elles restent sur le relais et ne sont **jamais envoyées à l'appli de l'enfant** (testé). L'enfant a un champ **« À propos de moi »** dans ses réglages, que son parent peut lire. Le relais ajoute les deux aux consignes du prof, avec l'ordre de ne pas citer les tiennes. |
| Classe par enfant, version simple | La classe se règle à l'invitation ou dans l'onglet « Contexte ». Le prof s'y adapte. **« Brevet » et « Programme de 3e » ne sont proposés qu'aux 3e** (et tant que la classe n'est pas précisée, pour ne rien changer chez Nanon). |
| Plafond par compte, réglé par toi | Dans la fiche de chaque personne (écran « Famille »). Vide = le plafond habituel (1,50 $), 0 = sans limite. L'écran montre la dépense du jour de chacun. |
| Le parent a les deux | Un parent garde son propre espace, comme avant, et bascule sur ses enfants depuis le menu. |

Fichiers principaux : `worker/src/comptes.js` (membres, foyers, contextes), `worker/src/index.js` (lecture seule, `/famille`, `/contexte`), `lib/screens/enfant_screen.dart` et `lib/screens/famille_screen.dart` (nouveaux écrans), `lib/widgets/app_drawer.dart` (menu), `lib/services/prompts.dart` (classe).

## 2. Ce qui a été vérifié

Tout a été testé ici, sur une copie du relais branchée sur de faux services (aucun vrai mail, aucun vrai appel à Claude) :

- **Relais : 81 vérifications réussies** (`outils_test/test_comptes.py`), dont : un parent lit l'espace de son enfant, ne peut ni écrire ni appeler Claude ; un parent d'un autre foyer est refusé ; le contexte du parent n'est jamais renvoyé à l'enfant mais arrive bien dans les consignes du prof ; plafond changé par toi ; personne retirée = déconnectée tout de suite.
- **Appli web dans un navigateur : scénario complet réussi** (`outils_test/scenario.py`) : tout le parcours de la 1.10.0, puis papa se connecte, voit « Mes enfants », ouvre l'espace de Nanon en lecture seule, écrit un contexte, ouvre « Famille » et invite Tom, qui peut alors créer son compte (un inconnu toujours pas).
- `flutter analyze` : aucune nouvelle erreur. `flutter test` : 3 sur 3.

**Pas vérifié ici** : l'appli Android sur un vrai téléphone (les écrans sont les mêmes que sur le web, mais je ne peux pas lancer d'APK), et le relais en ligne (ma session ne peut pas le joindre). Les robots GitHub compileront l'APK sur la pull request.

## 3. Ce que tu dois faire

Deux gestes, faisables depuis le téléphone.

### Geste 1 — dire au relais que c'est toi qui gères la famille (avant ou après la fusion)

1. Ouvre dash.cloudflare.com > **Workers & Pages** > **nanoune-ai** > **Settings** > **Variables and Secrets** > **Add**.
2. Type : **Secret**. Nom : `ADMINISTRATEUR`. Valeur : **ton adresse mail, exactement celle de ton compte Nanoune AI** (celle déjà dans `ADRESSES_AUTORISEES`).
3. **Deploy** (ou **Save and deploy**).

Attention à ne pas te tromper d'adresse : c'est elle qui donne accès à l'écran « Famille ». Une faute de frappe créerait une fiche vide à cette adresse et ne te donnerait rien ; il suffirait alors de corriger le secret.

### Geste 2 — fusionner la pull request

Quand les robots sont verts, fusionne (ou demande-le-moi). Le relais se redéploie tout seul, la version web aussi, et l'APK 1.11.0 est publiée.

### Vérifier que ça marche

1. Ouvre l'appli (web ou téléphone mis à jour) avec ton compte. Dans le menu : **« Mes enfants »** avec Nanon, et **« Famille »**.
2. Touche **Nanon** : ses discussions s'affichent sous le bandeau « Lecture seule ».
3. Onglet **Contexte** : choisis **3e**, écris une indication, **Enregistrer**.
4. **Famille** > **Inviter quelqu'un** avec une autre de tes adresses : tu dois recevoir le mail d'invitation.

Si « Famille » n'apparaît pas : le secret `ADMINISTRATEUR` manque ou ne correspond pas à ton adresse. Ferme et rouvre l'appli après l'avoir corrigé.

## 4. Ce qui change sans que tu fasses rien

- Au premier démarrage, le relais recopie `ADRESSES_AUTORISEES` dans sa liste de membres : **Nanon et toi gardez vos comptes, vos mots de passe et vos conversations**. Tout le monde arrive dans un foyer « Ma famille » ; toi comme parent, les autres comme enfants.
- Ensuite `ADRESSES_AUTORISEES` **ne sert plus** : tout se passe dans l'écran « Famille ». Tu peux laisser le secret en place.
- Une appli pas encore mise à jour (1.10.0) continue de marcher.

## 5. Points à connaître et choix à confirmer

1. **L'enfant n'est pas prévenu que « À propos de moi » est lu par son parent.** J'ai suivi ta réponse (« rien ne le signale »). Si tu préfères la transparence sur ce champ précis, c'est une ligne à ajouter sous le champ.
2. **Le prof ne ment pas.** Si un enfant lui demande si ses parents lui ont donné des indications, il répond que ses parents peuvent lui en donner pour mieux l'aider, sans en dire le contenu, et l'invite à en parler avec eux. S'il demande qui peut lire les échanges, il répond comme avant : ses parents. C'est cohérent avec la consigne déjà en place depuis longtemps (« ne lui promets jamais que la conversation est secrète »).
3. **Le secret du contexte parent repose sur une consigne donnée à l'IA.** Le texte n'arrive jamais dans l'appli de l'enfant, mais l'IA le lit : un enfant insistant pourrait obtenir qu'elle en reformule une partie. Écris-y des indications que tu assumerais si elles étaient répétées.
4. **Mode vocal** : il connaît la classe et « À propos de moi », mais pas tes indications (elles ne quittent pas le relais, et le mode vocal passe par ElevenLabs).
5. **Les consignes du prof sont rédigées au féminin** (« elle ») et les rubriques Brevet restent pensées pour une 3e. Pour un garçon ou une autre classe, le prof s'adapte à la classe, mais le texte de fond n'a pas été réécrit. À faire le jour où un garçon rejoint l'appli.
6. **Toi non plus, tu ne vois pas les enfants des autres foyers** : tu gères leurs fiches et leurs plafonds, pas leurs conversations. Le journal Google Sheet, lui, continue de tout recevoir, tous foyers confondus : à dire aux parents que tu invites.
7. **Retirer quelqu'un** coupe son accès tout de suite ; ses conversations restent sur le relais et reviennent si tu le réinvites avec la même adresse. Il n'y a pas de bouton pour les effacer définitivement.
8. **L'ancien code d'accès** n'a ni rôle ni famille : il ouvre son coffre comme avant.
9. Rappels de la version précédente, toujours à faire : recoller `google-sheet/Code.gs` dans Apps Script, et plus tard passer `CODE_ACCES_ACTIF` à `"non"`.
