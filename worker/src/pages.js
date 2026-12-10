/**
 * Nanoune AI — les mails (envoyés par Resend) et la petite page web du lien
 * « mot de passe oublié ». Cette page est servie directement par le relais :
 * elle marche donc pareil depuis le téléphone et depuis l'ordinateur.
 */
import { DUREE_CODE, DUREE_LIEN, MDP_MIN } from './comptes.js';

// Adresse de l'API d'envoi de mails. (Les tests la remplacent par un faux service local.)
const RESEND_URL = 'https://api.resend.com/emails';

/** Remplace les caractères spéciaux pour afficher un texte dans une page sans risque. */
const echapper = (t) => String(t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

/**
 * Envoie un mail avec Resend. Renvoie null si c'est parti, sinon la raison de l'échec.
 * La clé (secret RESEND_API_KEY) n'apparaît jamais dans les réponses ni dans les journaux.
 */
export async function envoyerMail(env, destinataire, sujet, texte, html) {
  if (!env.RESEND_API_KEY) return 'secret RESEND_API_KEY absent';
  try {
    const r = await fetch(RESEND_URL, {
      method: 'POST',
      headers: { authorization: `Bearer ${env.RESEND_API_KEY}`, 'content-type': 'application/json' },
      body: JSON.stringify({
        from: env.EXPEDITEUR || 'Nanoune AI <noreply@baiji.fr>',
        to: [destinataire],
        subject: sujet,
        text: texte,
        html,
      }),
    });
    if (r.ok) return null;
    return `Resend a répondu ${r.status} : ${(await r.text()).slice(0, 200)}`;
  } catch (e) {
    return `Resend injoignable : ${e.message}`;
  }
}

/** Habillage commun des mails (sobre : beaucoup de messageries bloquent images et styles). */
const gabaritMail = (contenu) => `<!doctype html><html lang="fr"><body style="margin:0;padding:24px;background:#f3f7f7;font-family:Arial,Helvetica,sans-serif;color:#15292b">
<div style="max-width:480px;margin:auto;background:#ffffff;border-radius:14px;padding:28px">
<p style="font-size:20px;font-weight:bold;color:#1f8f88;margin:0 0 16px">Nanoune AI</p>
${contenu}
<p style="font-size:12px;color:#6b7f81;margin:24px 0 0">Si tu n'as rien demandé, ignore ce message : rien ne changera.</p>
</div></body></html>`;

/** Mail du code de confirmation (création de compte). */
export function mailCode(code) {
  const minutes = Math.round(DUREE_CODE / 60);
  return {
    sujet: `${code} : ton code Nanoune AI`,
    texte: `Bonjour,\n\nTon code pour créer ton compte Nanoune AI : ${code}\n\nIl est valable ${minutes} minutes. Tape-le dans l'appli.\n\nSi tu n'as rien demandé, ignore ce message.`,
    html: gabaritMail(`<p>Bonjour,</p><p>Voici ton code pour créer ton compte :</p>
<p style="font-size:32px;font-weight:bold;letter-spacing:6px;margin:16px 0">${echapper(code)}</p>
<p>Il est valable ${minutes} minutes. Tape-le dans l'appli.</p>`),
  };
}

/** Mail du lien « mot de passe oublié ». */
export function mailLien(lien) {
  const minutes = Math.round(DUREE_LIEN / 60);
  return {
    sujet: 'Nanoune AI : choisir un nouveau mot de passe',
    texte: `Bonjour,\n\nPour choisir un nouveau mot de passe Nanoune AI, ouvre ce lien :\n${lien}\n\nIl est valable ${minutes} minutes et ne marche qu'une fois.\n\nSi tu n'as rien demandé, ignore ce message : ton mot de passe ne change pas.`,
    html: gabaritMail(`<p>Bonjour,</p><p>Pour choisir un nouveau mot de passe, appuie sur ce bouton :</p>
<p style="margin:20px 0"><a href="${echapper(lien)}" style="background:#1f8f88;color:#ffffff;text-decoration:none;padding:12px 20px;border-radius:10px;font-weight:bold;display:inline-block">Nouveau mot de passe</a></p>
<p>Le lien est valable ${minutes} minutes et ne marche qu'une fois.</p>`),
  };
}

/** Mail d'invitation, envoyé quand l'administrateur ajoute quelqu'un dans « Famille ». */
export function mailInvitation(prenom, appli) {
  const bonjour = prenom ? `Bonjour ${prenom},` : 'Bonjour,';
  return {
    sujet: 'Tu es invité(e) sur Nanoune AI',
    texte: `${bonjour}\n\nTu peux maintenant utiliser Nanoune AI, le prof particulier de la famille.\n\n` +
      `Ouvre ${appli} (ou l'appli Android), touche « Créer un compte » et utilise cette adresse mail : ` +
      'un code te sera envoyé pour vérifier que c\'est bien la tienne.\n\nSi tu ne t\'attendais pas à ce message, ignore-le.',
    html: gabaritMail(`<p>${echapper(bonjour)}</p><p>Tu peux maintenant utiliser Nanoune AI, le prof particulier de la famille.</p>
<p style="margin:20px 0"><a href="${echapper(appli)}" style="background:#1f8f88;color:#ffffff;text-decoration:none;padding:12px 20px;border-radius:10px;font-weight:bold;display:inline-block">Ouvrir Nanoune AI</a></p>
<p>Touche « Créer un compte » et utilise cette adresse mail : un code te sera envoyé pour vérifier que c'est bien la tienne.</p>`),
  };
}

// ---------------------------------------------------------------------------
// Page web du lien de réinitialisation
// ---------------------------------------------------------------------------

/**
 * Renvoie une page HTML. Les en-têtes interdisent tout script et toute ressource
 * extérieure, la mise en cache, et l'envoi de l'adresse (qui contient le jeton)
 * à un autre site.
 */
function page(titre, contenu, status = 200) {
  const html = `<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow"><title>${echapper(titre)} — Nanoune AI</title>
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#0E1A1C;color:#E6F1F1;font-family:system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif}
main{width:100%;max-width:380px;padding:28px;margin:16px;border-radius:20px;border:1px solid rgba(60,194,184,.3);background:#13272A}
h1{font-size:22px;margin:0 0 6px}p{color:#9DB3B5;line-height:1.5}
label{display:block;margin:16px 0 6px;font-size:14px;color:#9DB3B5}
input{width:100%;box-sizing:border-box;padding:14px;font-size:16px;border-radius:10px;border:1px solid #2c4a4d;background:#0E1A1C;color:#E6F1F1}
button,a.bouton{display:block;width:100%;box-sizing:border-box;margin-top:22px;padding:15px;font-size:16px;font-weight:700;text-align:center;text-decoration:none;border:0;border-radius:10px;background:#3CC2B8;color:#06201f}
.erreur{color:#ffb4a8}
</style></head><body><main><h1>${echapper(titre)}</h1>${contenu}</main></body></html>`;
  return new Response(html, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'referrer-policy': 'no-referrer',
      'x-frame-options': 'DENY',
      'x-content-type-options': 'nosniff',
      'content-security-policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
    },
  });
}

/** Le formulaire « nouveau mot de passe » (avec un message d'erreur éventuel). */
export function pageFormulaire(jeton, erreur = '') {
  return page('Nouveau mot de passe', `
<p>Choisis ton nouveau mot de passe (au moins ${MDP_MIN} caractères).</p>
${erreur ? `<p class="erreur">${echapper(erreur)}</p>` : ''}
<form method="post" action="/compte/reinitialiser">
<input type="hidden" name="jeton" value="${echapper(jeton)}">
<label for="m1">Nouveau mot de passe</label>
<input id="m1" name="motDePasse" type="password" autocomplete="new-password" minlength="${MDP_MIN}" required autofocus>
<label for="m2">Encore une fois</label>
<input id="m2" name="confirmation" type="password" autocomplete="new-password" minlength="${MDP_MIN}" required>
<button type="submit">Enregistrer</button>
</form>`, erreur ? 400 : 200);
}

/** Lien expiré, déjà utilisé ou inconnu : on ne précise pas lequel. */
export function pageLienMort() {
  return page('Lien expiré', `
<p>Ce lien a expiré ou a déjà servi.</p>
<p>Retourne dans Nanoune AI et touche « Mot de passe oublié » pour en recevoir un nouveau.</p>`, 410);
}

export function pageReussite(env) {
  const appli = env.URL_APPLI || 'https://baiji.fr/Nanoune-AI/';
  return page('C\'est fait !', `
<p>Ton mot de passe est changé. Par sécurité, tous tes appareils ont été déconnectés.</p>
<p>Retourne dans l'appli Nanoune AI et connecte-toi avec ton nouveau mot de passe.</p>
<a class="bouton" href="${echapper(appli)}">Ouvrir la version web</a>`);
}
