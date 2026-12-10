# Rapport — une vraie connexion pour Nanoune AI (9 décembre 2026)

**Pull request : https://github.com/svaug12345/Nanoune-AI/pull/22**
Branche : `connexion-2026-12-09`. Rien n'a été poussé sur `main`, rien n'a été déployé, aucun compte n'a été créé, le relais en ligne et le robot de publication n'ont pas été touchés.

## 1. Ce qui a été fait

L'appli passe en **version 1.10.0**. Le code d'accès est remplacé par un compte (adresse mail + mot de passe), sur le téléphone comme sur le web, et tout est vérifié par le relais Cloudflare.

| Ta demande | Ce qui est livré |
|---|---|
| 1. Compte et connexion par mail + mot de passe | Nouvel écran de connexion, le même sur Android et sur le web. À la création, un **code à 6 chiffres** part par mail : il prouve que l'adresse appartient bien à la personne (sans lui, quelqu'un qui connaît l'adresse de Nanon aurait pu créer le compte à sa place). |
| 2. Mot de passe oublié | Lien par mail (Resend, expéditeur `Nanoune AI <noreply@baiji.fr>`), valable **15 minutes**, utilisable **une seule fois**. Il ouvre une petite page du relais où l'on choisit le nouveau mot de passe ; tous les appareils du compte sont alors déconnectés. |
| 3. Tout géré par le relais | Comptes stockés chez Cloudflare (voir le choix ci-dessous). Mots de passe hachés avec **scrypt** (sel aléatoire par compte), jamais en clair. Session par **jeton aléatoire de 256 bits**, dont seule l'empreinte est gardée, valable **30 jours** (prolongée tant qu'on se sert de l'appli). |
| 4. Adresses autorisées | Liste dans un secret Cloudflare `ADRESSES_AUTORISEES`, modifiable depuis le téléphone, effet immédiat sans redéploiement. Majuscules indifférentes. Retirer une adresse coupe aussi son accès. |
| 5. L'ancien code continue de marcher | Oui : les appareils déjà connectés avec le code ne voient aucun changement, et l'écran de connexion garde un bouton « J'ai un code d'accès ». Tu le couperas quand tu voudras (variable `CODE_ACCES_ACTIF`). |
| 6. Journal et plafond par compte | Le **relais** écrit l'adresse mail du compte sur chaque ligne (nouvelle colonne « Compte »), l'appli ajoute « android » ou « web » (colonne « Appareil »). Le plafond journalier est compté par compte, téléphone et web confondus. Script Apps Script adapté (`google-sheet/Code.gs`). |
| 7. Commentaires et version | Code commenté en français ; version `1.10.0+28` ; `CHANGELOG.md` et `README.md` à jour. |

En plus, pour la sécurité : 8 mauvais mots de passe par quart d'heure et par adresse, 4 mails par heure et par adresse, 40 mails par jour en tout, 40 demandes de connexion par 10 minutes et par appareil ; le même message d'erreur que l'adresse ait un compte ou non.

### Fichiers principaux

- `worker/src/comptes.js` : comptes, hachage, sessions, liens à usage unique (nouveau).
- `worker/src/pages.js` : mails et page « nouveau mot de passe » (nouveau).
- `worker/src/index.js`, `worker/wrangler.toml` : branchement dans le relais.
- `lib/screens/connexion_screen.dart`, `lib/services/compte.dart` : écran et logique côté appli (nouveaux).
- `lib/screens/settings_screen.dart` : compte affiché, bouton « Se déconnecter ».
- `google-sheet/Code.gs` : colonnes « Compte » et « Appareil », tableau « Dépense par jour et par compte ».
- `outils_test/` : faux services et tests.

### Choix du stockage : ni KV ni D1, mais la base déjà présente dans le relais

Tu demandais de choisir entre KV et D1. Entre les deux, **D1** est le bon choix : KV met jusqu'à une minute à propager une écriture, ce qui ne permet pas de garantir qu'un lien ne sert qu'une fois.

J'ai finalement utilisé un **Durable Object avec sa base SQLite**, c'est-à-dire exactement ce que le relais utilise déjà pour les conversations (le « coffre »). C'est le même moteur que D1, avec trois avantages pour toi :

- **aucun stockage à créer** : il se crée tout seul au déploiement (un geste de moins, et pas d'identifiant de base à recopier dans le dépôt public) ;
- les demandes y sont traitées une par une : le lien à usage unique est garanti ;
- le calcul du hachage y dispose de 30 secondes de processeur, contre 10 millisecondes dans un Worker gratuit (scrypt en demande environ 200).

C'est un écart par rapport à ta consigne : si tu préfères D1, dis-le, le changement est limité à `comptes.js`.

## 2. Tests réalisés dans ma session

Rien de réel n'a été appelé : faux Claude, faux Resend (les mails sont interceptés), fausse Google Sheet, relais lancé en local avec `wrangler dev`. Les mêmes tests ont ensuite tourné chez GitHub sur la branche (robot « Test web Nanoune AI ») : verts aussi, comme la compilation web et Android de la pull request.

**Relais** (`outils_test/test_comptes.py`) : **49 vérifications, toutes réussies.**

**Appli web dans un navigateur** (`outils_test/scenario.py`) : **scénario complet réussi** (création de compte, usage normal, réglages, déconnexion, mot de passe oublié, reconnexion, ancien code).

| Vérification demandée | Relais | Navigateur |
|---|---|---|
| Création de compte | ✅ | ✅ |
| Connexion | ✅ | ✅ |
| Mauvais mot de passe | ✅ | ✅ |
| Mot de passe oublié (mail, lien, nouveau mot de passe) | ✅ | ✅ |
| Lien expiré | ✅ (lien réglé à 6 s pour le test) | — |
| Lien déjà utilisé | ✅ | ✅ |
| Adresse non autorisée | ✅ | ✅ |
| Journal rattaché au bon compte | ✅ (deux comptes, téléphone et web) | ✅ |
| Plafond par compte | ✅ (la dépense d'un compte n'apparaît pas chez l'autre) | — |
| Ancien code d'accès toujours valable, mêmes conversations | ✅ | ✅ |
| Session fermée ailleurs → retour à l'écran de connexion | ✅ | ✅ |

**Ce qui n'a pas pu être testé ici :**

- **L'appli Android sur un vrai téléphone.** Le code est commun avec le web, et le robot GitHub a compilé l'APK de test sans erreur sur la pull request, mais personne ne l'a encore ouverte sur un téléphone. À essayer en premier après la mise à jour (geste 5).
- **Un vrai mail Resend** et **le script dans la vraie Google Sheet** (je n'ai pas tes accès). Le script a été exécuté « à sec » pour vérifier sa syntaxe et l'ordre des colonnes, pas dans Google Sheets.
- **Le relais sur Cloudflare** : testé en local avec le même moteur, mais pas en ligne.

## 3. Tes gestes, dans l'ordre

Les gestes 1 à 3 se font **avant** de fusionner. Tant qu'ils ne sont pas faits, rien ne casse : l'ancien code marche, seule la création de compte répond « pas encore réglé ».

### Geste 1 — Créer la clé API Resend (téléphone : oui)

1. Ouvre https://resend.com/api-keys et connecte-toi.
2. « Create API Key » → Name : `nanoune-ai` → Permission : **Sending access** → Domain : `baiji.fr` → « Add ».
3. Copie la clé affichée (elle commence par `re_`). **Elle n'est montrée qu'une fois** : garde l'onglet ouvert jusqu'au geste 2.

Vérifier : la clé `nanoune-ai` apparaît dans la liste.

### Geste 2 — Ajouter les deux secrets dans Cloudflare (téléphone : oui)

1. Ouvre https://dash.cloudflare.com → « Workers & Pages » → `nanoune-ai` → onglet « Settings » → « Variables and Secrets » → « Add ».
2. Premier secret : Type **Secret**, nom `RESEND_API_KEY`, valeur : la clé du geste 1. « Deploy ».
3. Deuxième secret : Type **Secret**, nom `ADRESSES_AUTORISEES`, valeur sur une seule ligne, **sans guillemets** :

   `adresse-de-nanon=nanon, ton-adresse=seb`

   en mettant les deux vraies adresses que tu m'as données. Le mot après le `=` est le nom du **coffre** (là où les conversations sont rangées) : `nanon` est celui de Nanon, elle retrouvera donc tout. Pour toi, mets le nom que tu as donné à ton code dans le secret `CODES` (voir « à décider », point 1). « Deploy ».

Vérifier : les deux noms apparaissent dans la liste, avec la valeur masquée. L'appli de Nanon continue de marcher comme avant.

Pour modifier la liste plus tard : même écran, crayon à côté de `ADRESSES_AUTORISEES`, retaper la liste entière (un secret ne se relit pas).

### Geste 3 — Créer le stockage : rien à faire

Le stockage des comptes se crée tout seul au déploiement (voir le choix expliqué plus haut).

### Geste 4 — Relire puis fusionner la pull request (téléphone : oui)

1. Ouvre la pull request (lien en haut), vérifie que les contrôles sont verts.
2. « Merge pull request ».

La fusion déclenche **trois robots à la fois** : le relais est redéployé, la version web est republiée, et **l'APK 1.10.0 est publiée** (l'appli de Nanon proposera la mise à jour).

Vérifier (2 à 5 minutes après) :
- onglet « Actions » du dépôt : « Serveur Nanoune AI », « Version web Nanoune AI » et « Publier Nanoune AI » sont verts ;
- ouvre `https://nanoune-ai.sebastien-vaug.workers.dev/compte/reinitialiser?jeton=essai` : la page « Lien expiré » s'affiche. C'est la preuve que le nouveau relais est en ligne.

### Geste 5 — Créer ton compte, puis celui de Nanon (téléphone : oui)

1. Ouvre https://baiji.fr/Nanoune-AI/ dans un onglet de navigation privée (pour arriver sur l'écran de connexion) → « Créer un compte ».
2. Tape ton adresse et un mot de passe → un mail arrive avec un code à 6 chiffres → tape-le.
3. Essaie aussi « Mot de passe oublié » une fois, pour voir le mail et le lien.
4. Sur le téléphone de Nanon, après la mise à jour : ⚙️ Réglages → « Créer mon compte ». Elle garde toutes ses conversations.

Vérifier : ⚙️ Réglages affiche « Compte : » suivi de l'adresse. Si le mail n'arrive pas : regarde les indésirables, puis dans Resend l'onglet « Emails » (chaque envoi y est listé avec son état).

### Geste 6 — Mettre à jour le script du journal (ordinateur conseillé)

L'éditeur Apps Script est pénible sur téléphone (il faut demander la « version pour ordinateur » du site). Ce geste **peut attendre** : sans lui le journal continue de fonctionner, il lui manque seulement les deux nouvelles colonnes.

1. Ouvre la Google Sheet du journal → menu « Extensions » → « Apps Script ».
2. Dans le dépôt, ouvre `google-sheet/Code.gs`, copie tout. Dans l'éditeur, sélectionne tout l'ancien code et colle par-dessus.
3. **Si tu avais mis un mot de passe dans la ligne `const SECRET = '';`, remets-le** (le fichier du dépôt la laisse vide). Enregistre (icône disquette).
4. « Déployer » → « Gérer les déploiements » → crayon ✏️ → Version : « Nouvelle version » → « Déployer ». L'adresse du script ne change pas : rien à modifier ailleurs.

Vérifier : dans l'appli, ⚙️ Réglages → « Connexions (parent) » → « Tester l'envoi ». Dans la Sheet, onglet « Journal », la nouvelle ligne a ton adresse dans la colonne **Q « Compte »** et `web` ou `android` dans la colonne **R « Appareil »**. L'onglet « Synthèse » a un nouveau tableau « Dépense par jour et par compte » à partir de la colonne R.

### Geste 7 — Plus tard : couper l'ancien code d'accès (téléphone : oui)

Quand Nanon et toi utilisez vos comptes : dans GitHub, modifie `worker/wrangler.toml`, remplace `CODE_ACCES_ACTIF = "oui"` par `"non"`, et fusionne. Le robot redéploie le relais.

Vérifier : sur l'écran de connexion, « J'ai un code d'accès » répond « Code d'accès incorrect ».

## 4. Ce qui reste à décider par toi

1. **Le nom de ton coffre.** Je ne peux pas lire le secret `CODES`, donc je ne sais pas sous quel nom tes propres conversations sont rangées (j'ai écrit `seb` en exemple). Si tu mets un autre nom que celui de `CODES`, ton compte s'ouvrira sur un coffre vide ; rien n'est perdu, il suffit de corriger `ADRESSES_AUTORISEES`.
2. **Durable Object ou D1** (voir plus haut) : j'ai pris l'option sans geste de ta part.
3. **Quand couper l'ancien code** (geste 7). Tant qu'il marche, il reste une porte d'entrée sans mot de passe personnel.
4. **Les durées** : session 30 jours, lien 15 minutes, code de création 15 minutes, mot de passe de 8 caractères minimum. Elles sont en tête de `worker/src/comptes.js`.
5. **Messages précis à la création de compte.** Le relais dit clairement « adresse non autorisée » ou « un compte existe déjà ». C'est plus simple pour Nanon, mais ça révèle si une adresse est dans la liste. À la connexion et pour le mot de passe oublié, rien n'est révélé.
6. **Pas fait, à voir si tu en as besoin** : changer son mot de passe depuis les réglages (aujourd'hui on passe par « Mot de passe oublié »), supprimer un compte (possible à la main dans Cloudflare), double authentification.
7. **L'ancien dossier `version-web/`** (première version, serveur Node) n'a pas été modifié : il n'est plus publié, tu peux le supprimer un jour.
8. **Le mode « clé Claude dans le téléphone »** (sans relais) existe toujours pour une appli déjà réglée ainsi ; il n'est plus proposé à un nouvel appareil.
9. **Colonne « Compte » pendant la transition** : une ligne envoyée avec l'ancien code y porte `nanon (code d'accès)` au lieu d'une adresse.
