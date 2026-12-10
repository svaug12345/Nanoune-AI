/**
 * Nanoune AI — réception des logs dans une Google Sheet (version 1.10.0).
 *
 * Installation (5 minutes) :
 * 1. Crée une Google Sheet (ex. « NanounAI – Journal »).
 * 2. Menu Extensions > Apps Script, efface le contenu et colle ce fichier.
 * 3. Remplace SECRET ci-dessous par un mot de passe de ton choix (facultatif mais conseillé),
 *    et mets le même à la fin de l'URL dans l'appli : …/exec?cle=TON_SECRET
 * 4. Déployer > Nouveau déploiement > type « Application Web » :
 *      - Exécuter en tant que : Moi
 *      - Qui a accès : Tout le monde
 *    Autorise l'accès quand Google le demande, puis copie l'URL qui finit par /exec.
 * 5. Colle cette URL dans l'appli : ⚙️ Réglages > « Adresse du script », puis « Tester l'envoi ».
 *
 * MISE À JOUR d'un script déjà installé (l'URL ne change pas) :
 *   colle ce fichier à la place de l'ancien, puis Déployer > Gérer les déploiements >
 *   ✏️ (modifier) > Version : « Nouvelle version » > Déployer.
 *   Les anciennes lignes restent ; les nouvelles colonnes s'ajoutent à droite.
 *
 * NOUVEAU en 1.10.0 — chaque ligne est rattachée au COMPTE :
 * - colonne « Compte »   : l'adresse mail du compte. C'est le serveur qui l'écrit, d'après
 *   la session de la personne (l'appli ne peut pas se tromper ni tricher). Tant que
 *   l'ancien code d'accès sert encore, on y lit par exemple « nanon (code d'accès) ».
 * - colonne « Appareil » : « android » (l'appli du téléphone) ou « web ».
 * - onglet « Synthèse »  : un nouveau tableau « Dépense par jour et par compte ».
 * Les lignes d'avant la 1.10.0 gardent ces deux colonnes vides.
 *
 * Deux onglets :
 * - « Journal »  : une ligne par échange (question, réponse, jetons, coût estimé).
 * - « Synthèse » : dépense par jour, par type d'échange et les 15 échanges les plus chers.
 */

const SECRET = ''; // ex. 'nanon-2026' ; laisse vide pour ne pas vérifier

// Identifiant de la Sheet (dans son adresse : /spreadsheets/d/<ID>/edit).
// On l'ouvre par son ID pour que le script marche aussi s'il n'est pas « lié » à la Sheet
// (projet créé directement sur script.google.com).
const SHEET_ID = '1IOfOVdo9ZZ-7h8oGbM0BJckKuZIOIhIRXlcdgs6ocuU';

function classeur_() {
  return SpreadsheetApp.openById(SHEET_ID);
}

// Les 9 premières colonnes sont celles des versions précédentes (on ne les déplace pas,
// pour que les anciennes lignes restent alignées). Les suivantes servent au suivi des coûts.
const COLONNES = [
  'Date', 'Prénom', 'Type', 'Conversation', 'Cours', 'Question', 'Réponse',
  'Tokens entrée', 'Tokens sortie',
  'Cache écrit', 'Cache lu', 'Coût $ (estimé)', 'Modèle', 'Contexte envoyé', 'Pièces jointes', 'Cumul du jour $',
  // 1.10.0 : à qui appartient la ligne (colonne Q) et d'où elle vient (colonne R).
  'Compte', 'Appareil',
];

function doPost(e) {
  if (SECRET && (!e.parameter || e.parameter.cle !== SECRET)) {
    return ContentService.createTextOutput('refusé');
  }
  const data = JSON.parse(e.postData.contents);
  const sheet = feuille_();
  const v = function (x) { return x === undefined || x === null ? '' : x; };
  const rows = (data.rows || []).map(function (r) {
    return [
      new Date(r.date),
      v(r.prenom), v(r.type), v(r.conversation), v(r.cours), v(r.question), v(r.reponse),
      v(r.tokens_entree), v(r.tokens_sortie),
      v(r.cache_ecrit), v(r.cache_lu), v(r.cout_usd), v(r.modele), v(r.contexte), v(r.pieces), v(r.cout_jour_usd),
      v(r.compte), v(r.appareil),
    ];
  });
  if (rows.length) {
    sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, COLONNES.length).setValues(rows);
  }
  return ContentService.createTextOutput('ok');
}

/**
 * À lancer une fois à la main (menu en haut : « installer », puis ▶ Exécuter) :
 * crée les onglets Journal et Synthèse. Les fonctions qui finissent par _ n'apparaissent
 * pas dans ce menu, d'où cette petite fonction.
 */
function installer() {
  feuille_();
  synthese_();
}

/** L'onglet « Journal » : créé s'il n'existe pas, en-têtes complétés sinon. */
function feuille_() {
  const ss = classeur_();
  let sheet = ss.getSheetByName('Journal');
  if (!sheet) {
    sheet = ss.insertSheet('Journal', 0);
    sheet.setFrozenRows(1);
    sheet.setColumnWidth(6, 300);
    sheet.setColumnWidth(7, 500);
    sheet.getRange('A:A').setNumberFormat('dd/mm/yyyy hh:mm');
    sheet.getRange('F:G').setWrap(true);
  }
  // En-têtes (re)écrits à chaque fois : ajoute les nouvelles colonnes aux anciens journaux.
  const entete = sheet.getRange(1, 1, 1, COLONNES.length);
  if (entete.getValues()[0].join('|') !== COLONNES.join('|')) {
    entete.setValues([COLONNES]).setFontWeight('bold').setBackground('#D4ECEA');
    sheet.getRange('L:L').setNumberFormat('0.0000 $');
    sheet.getRange('P:P').setNumberFormat('0.00 $');
    synthese_();
  }
  return sheet;
}

/**
 * L'onglet « Synthèse » : des formules QUERY qui se recalculent toutes seules.
 * Séparateurs « ; » : la Sheet est en français (avec des « , » les formules affichent #ERROR!).
 * IFERROR : tant qu'aucune ligne n'a de coût, QUERY ne sait pas additionner la colonne L.
 * (Tu peux aussi le recréer à la main : sélectionne la fonction synthese_ et clique ▶ Exécuter.)
 */
function synthese_() {
  const ss = classeur_();
  let s = ss.getSheetByName('Synthèse');
  if (!s) s = ss.insertSheet('Synthèse', 1);
  s.clear();
  s.getRange('A1').setValue('Dépense par jour').setFontWeight('bold');
  s.getRange('A2').setFormula(
    '=IFERROR(QUERY(Journal!A:R;"select toDate(A), count(A), sum(L), sum(H), sum(J), sum(K), sum(I) ' +
    'where L is not null group by toDate(A) order by toDate(A) desc ' +
    'label toDate(A) \'Jour\', count(A) \'Échanges\', sum(L) \'Coût $\', sum(H) \'Entrée\', ' +
    'sum(J) \'Cache écrit\', sum(K) \'Cache lu\', sum(I) \'Sortie\'";1);"En attente des premiers coûts (appli 1.6.0)")');

  s.getRange('J1').setValue('Par type d\'échange').setFontWeight('bold');
  s.getRange('J2').setFormula(
    '=IFERROR(QUERY(Journal!A:R;"select C, count(C), sum(L), avg(L) where L is not null group by C order by sum(L) desc ' +
    'label C \'Type\', count(C) \'Échanges\', sum(L) \'Coût $\', avg(L) \'Coût moyen $\'";1);"En attente des premiers coûts")');

  s.getRange('J12').setValue('Les 15 échanges les plus chers').setFontWeight('bold');
  s.getRange('J13').setFormula(
    '=IFERROR(QUERY(Journal!A:R;"select A, C, D, L, J, K, N where L is not null order by L desc limit 15 ' +
    'label A \'Date\', C \'Type\', D \'Conversation\', L \'Coût $\', J \'Cache écrit\', K \'Cache lu\', N \'Contexte\'";1);"En attente des premiers coûts")');

  // 1.10.0 : la dépense de chaque compte, jour par jour (c'est sur ce total que le
  // serveur applique le plafond journalier). Colonne Q du Journal = « Compte ».
  s.getRange('R1').setValue('Dépense par jour et par compte').setFontWeight('bold');
  s.getRange('R2').setFormula(
    '=IFERROR(QUERY(Journal!A:R;"select toDate(A), Q, count(A), sum(L) ' +
    'where L is not null and Q is not null group by toDate(A), Q order by toDate(A) desc, sum(L) desc ' +
    'label toDate(A) \'Jour\', Q \'Compte\', count(A) \'Échanges\', sum(L) \'Coût $\'";1);"En attente des premières lignes avec un compte (appli 1.10.0)")');

  s.getRange('A:A').setNumberFormat('dd/mm/yyyy');
  s.getRange('R:R').setNumberFormat('dd/mm/yyyy');
  s.getRange('U:U').setNumberFormat('0.00 $');
  s.getRange('J14:J').setNumberFormat('dd/mm/yyyy hh:mm');
  s.getRange('C:C').setNumberFormat('0.00 $');
  s.getRange('M:M').setNumberFormat('0.000 $');
  s.setFrozenRows(1);
}
