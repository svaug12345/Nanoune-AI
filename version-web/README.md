# NanounAI — le prof particulier IA de Nanon

Appli web (utilisable sur téléphone, installable sur l'écran d'accueil) qui fonctionne avec une clé API Claude.

## Ce qu'elle fait

| Onglet | Fonction |
|---|---|
| 💬 **Discuter** | Questions écrites, dictée 🎤, photos d'exercices 📷. Chaque réponse peut être lue à voix haute 🔊. |
| 🎧 **Parler** (bouton) | Conversation vocale continue, comme dans l'appli Claude : elle parle, l'IA répond à voix haute, puis réécoute. Toucher la bulle pour interrompre. |
| 📚 **Mes cours** | Prendre en photo les pages d'un cours. Claude les retranscrit, trouve le titre et la matière, et fait un résumé. Le cours est enregistré. |
| 🧠 **Réviser** | Choisir un ou plusieurs cours, puis : explication, fiche de révision, quiz, flashcards, pièges fréquents, ou **interrogation à l'oral**. |
| 🕘 **Historique** | Reprendre une ancienne conversation. |

## Où sont les logs ?

- `logs/AAAA-MM-JJ.md` : tous les échanges du jour, lisibles (heure, question, réponse, 🎙️ si c'était à l'oral).
- `logs/echanges.jsonl` : les mêmes échanges en JSON, avec le nombre de tokens consommés.
- `data/conversations/` : les conversations complètes (pour les reprendre).
- `data/cours/` : les cours retranscrits et leurs photos.

## Installation (sur le PC)

1. Installer Node.js 20 ou plus récent (déjà fait sur ce PC).
2. Copier `.env.example` en `.env`, puis remplir :
   - `ANTHROPIC_API_KEY` : clé créée sur https://console.anthropic.com (API Keys)
   - `APP_PASSWORD` : un mot de passe pour l'appli
   - `PROFIL` : sa classe et ce qu'elle aime, pour que le prof s'adapte
3. Lancer :
   ```
   npm install
   npm start
   ```
4. Ouvrir http://localhost:3000

## L'utiliser sur son téléphone

Sur un téléphone, le navigateur n'autorise le micro qu'en **HTTPS**. Deux solutions :

- **En ligne (recommandé)** : déployer le dossier sur un hébergeur Node (Render, Railway, Fly.io…), en indiquant les variables du `.env` dans ses réglages. Attention : sur les offres gratuites, le disque peut être effacé à chaque redémarrage. Il faut alors ajouter un disque persistant pour `data/` et `logs/`.
- **Depuis le PC de la maison** : `npx cloudflared tunnel --url http://localhost:3000` donne une adresse https temporaire.

Ensuite, sur le téléphone : ouvrir l'adresse, puis « Ajouter à l'écran d'accueil ».
Le mode vocal fonctionne avec **Chrome sur Android** et **Safari sur iPhone**.

## Coût

Modèle par défaut : `claude-opus-5-5` (4 $ par million de tokens en entrée, 20 $ en sortie). Pour réduire la facture, mettre
`CLAUDE_MODEL=claude-sonnet-5-5` dans `.env` (2 $ / 10 $). Les photos coûtent plus que le texte : un cours enregistré est
ensuite utilisé sous forme de texte, ce qui coûte moins cher que de renvoyer les photos.
La consommation réelle est visible dans `logs/echanges.jsonl` (champ `usage`) et sur console.anthropic.com.
