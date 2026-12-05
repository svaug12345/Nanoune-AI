/**
 * NanounAI — réception des logs dans une Google Sheet.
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
 * 5. Colle cette URL dans l'appli : ⚙️ Réglages > « URL du script », puis « Tester l'envoi ».
 */

const SECRET = ''; // ex. 'nanon-2026' ; laisse vide pour ne pas vérifier

const COLONNES = ['Date', 'Prénom', 'Type', 'Conversation', 'Cours', 'Question', 'Réponse', 'Tokens entrée', 'Tokens sortie'];

function doPost(e) {
  if (SECRET && (!e.parameter || e.parameter.cle !== SECRET)) {
    return ContentService.createTextOutput('refusé');
  }
  const data = JSON.parse(e.postData.contents);
  const sheet = feuille_();
  const rows = (data.rows || []).map(function (r) {
    return [
      new Date(r.date),
      r.prenom || '',
      r.type || '',
      r.conversation || '',
      r.cours || '',
      r.question || '',
      r.reponse || '',
      r.tokens_entree || '',
      r.tokens_sortie || '',
    ];
  });
  if (rows.length) {
    sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, COLONNES.length).setValues(rows);
  }
  return ContentService.createTextOutput('ok');
}

function feuille_() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  let sheet = ss.getSheetByName('Journal');
  if (!sheet) {
    sheet = ss.insertSheet('Journal', 0);
    sheet.appendRow(COLONNES);
    sheet.setFrozenRows(1);
    sheet.getRange(1, 1, 1, COLONNES.length).setFontWeight('bold').setBackground('#ebe8ff');
    sheet.setColumnWidth(6, 300);
    sheet.setColumnWidth(7, 500);
    sheet.getRange('A:A').setNumberFormat('dd/mm/yyyy hh:mm');
    sheet.getRange('F:G').setWrap(true);
  }
  return sheet;
}
