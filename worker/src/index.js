/**
 * Nanoune AI — serveur (Cloudflare Worker + Durable Object).
 *
 * Rôle :
 * 1. Relais vers l'API Claude : la clé API reste ici (secret Cloudflare), jamais dans
 *    l'appli ni dans la page web. On applique aussi le plafond de dépense par jour,
 *    commun au téléphone et au web.
 * 2. Stockage synchronisé : conversations, projets, cours (documents JSON) et médias
 *    (photos, PDF…) dans un Durable Object « Coffre » qui a sa propre base SQLite.
 * 3. Relais du journal vers la Google Sheet (l'adresse du script reste secrète).
 *
 * 4. Comptes (1.10.0) : création de compte, connexion par adresse mail + mot de passe,
 *    mot de passe oublié. Voir comptes.js (stockage, hachage) et pages.js (mails, page du lien).
 *
 * Sécurité : chaque requête dit qui elle est, de l'une de ces deux façons :
 *   - « Authorization: Bearer <jeton> » : la session ouverte en se connectant à son compte
 *     (adresse mail + mot de passe). C'est la nouvelle façon de faire ;
 *   - « X-Code: <code> » : l'ancien code d'accès. Il continue de marcher tant que la
 *     variable CODE_ACCES_ACTIF vaut "oui" (wrangler.toml), pour ne bloquer personne
 *     pendant la transition.
 * Dans les deux cas on arrive à un « coffre » (les conversations, projets, fichiers d'une
 * personne) et à un plafond de dépense par jour :
 *   - ADRESSES_AUTORISEES → les adresses mail qui ont le droit d'avoir un compte, et le
 *     coffre de chacune : « adresse=coffre, adresse=coffre ». Exemple (fictif) :
 *     « lea@exemple.fr=nanon, papa@exemple.fr=seb ». Sans « =coffre », un coffre neuf est créé.
 *   - CODE_ACCES  → coffre « nanon » (le code d'origine) ;
 *   - CODES       → codes supplémentaires, en JSON : {"code-de-papa": "seb"}.
 *
 * Secrets posés par le robot GitHub (.github/workflows/worker.yml) :
 *   ANTHROPIC_API_KEY, CODE_ACCES, CODES, ELEVENLABS_AGENT_ID, SHEET_URL
 * Secrets posés à la main dans Cloudflare (ils restent en place à chaque déploiement) :
 *   RESEND_API_KEY       clé du service d'envoi de mails (Resend)
 *   ADRESSES_AUTORISEES  la liste ci-dessus (secret et non variable : le dépôt est public,
 *                        les adresses de la famille n'ont pas à s'y trouver)
 * Variables (wrangler.toml) :
 *   PLAFOND_JOUR      plafond par défaut, en dollars par jour et par compte (0 = aucun)
 *   PLAFONDS          plafonds particuliers en JSON, par adresse mail ou par coffre
 *   CODE_ACCES_ACTIF  "oui" tant que l'ancien code d'accès doit marcher, "non" ensuite
 *   EXPEDITEUR        l'expéditeur des mails
 *   URL_APPLI         adresse de la version web (bouton à la fin du changement de mot de passe)
 */
import { Comptes, MDP_MIN, MDP_MAX } from './comptes.js';
import { envoyerMail, mailCode, mailLien, pageFormulaire, pageLienMort, pageReussite } from './pages.js';

// Cloudflare a besoin que les deux Durable Objects soient exportés depuis ce fichier.
export { Comptes };

// Tarifs en dollars par million de jetons [entrée, sortie]. Le cache : écriture 5 min 1,25×,
// écriture 1 h 2×, lecture 0,1× du prix d'entrée.
const TARIFS = {
  opus: [4, 20],
  sonnet: [2, 10],
  haiku: [0.5, 2.5],
  fable: [8, 40],
};

function tarif(modele) {
  for (const [cle, prix] of Object.entries(TARIFS)) {
    if ((modele || '').includes(cle)) return prix;
  }
  return TARIFS.opus; // par prudence, le plus courant
}

/** Coût estimé d'un appel à partir du champ usage renvoyé par l'API. */
function cout(usage, modele) {
  if (!usage) return 0;
  const [entree, sortie] = tarif(modele);
  const n = (v) => Number(v) || 0;
  const detail = usage.cache_creation;
  const ecriture = detail
    ? n(detail.ephemeral_5m_input_tokens) * entree * 1.25 + n(detail.ephemeral_1h_input_tokens) * entree * 2
    : n(usage.cache_creation_input_tokens) * entree * 1.25;
  return (n(usage.input_tokens) * entree + ecriture + n(usage.cache_read_input_tokens) * entree * 0.1 +
    n(usage.output_tokens) * sortie) / 1e6;
}

// En-têtes CORS : la page web (baiji.fr ou github.io) appelle ce serveur depuis le navigateur.
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'content-type, authorization, x-code, anthropic-version, anthropic-beta',
  'Access-Control-Expose-Headers': 'x-depense-jour',
  'Access-Control-Max-Age': '86400',
};

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { 'content-type': 'application/json; charset=utf-8', ...CORS } });

export default {
  async fetch(request, env, ctx) {
    if (request.method === 'OPTIONS') return new Response(null, { headers: CORS });

    const url = new URL(request.url);
    if (url.pathname === '/' || url.pathname === '/ping') return json({ ok: true, service: 'Nanoune AI' });

    // Comptes : création, connexion, mot de passe oublié (pas besoin d'être déjà connecté).
    if (url.pathname.startsWith('/compte/')) {
      try {
        return await routesCompte(request, env, ctx, url);
      } catch (e) {
        // Demande mal formée ou panne : on répond proprement (avec les en-têtes CORS),
        // sans détail technique.
        console.error('Erreur /compte :', e.message);
        return json({ erreur: 'Demande refusée. Réessaie dans un moment.' }, 500);
      }
    }

    // Qui fait la demande ? (session d'un compte, ou ancien code d'accès)
    const qui = await identifier(request, env);
    if (!qui) {
      // « session: true » dit à l'appli de renvoyer vers l'écran de connexion.
      return request.headers.get('authorization')
        ? json({ erreur: 'Session expirée. Reconnecte-toi.', session: true }, 401)
        : json({ erreur: 'Code d\'accès incorrect.' }, 401);
    }

    // Un « coffre » par personne : le même nom désigne toujours le même coffre.
    // La dépense du jour est comptée dans le coffre : comme un compte = un coffre,
    // le plafond s'applique bien par compte, téléphone et web confondus.
    const coffre = env.COFFRE.get(env.COFFRE.idFromName(qui.profil));
    const plafond = plafondDe(qui, env);

    if (url.pathname === '/claude' && request.method === 'POST') return relaisClaude(request, env, ctx, coffre, plafond);
    if (url.pathname === '/log' && request.method === 'POST') return relaisJournal(request, env, qui);
    if (url.pathname === '/config') {
      const etat = await (await coffre.fetch('https://coffre/conso')).json();
      return json({
        profil: qui.profil,
        compte: qui.compte, // l'adresse mail du compte ('' avec l'ancien code d'accès)
        prenom: qui.prenom,
        agentId: env.ELEVENLABS_AGENT_ID || '',
        plafond,
        depenseJour: etat.cout || 0,
      });
    }
    // Tout le reste (données et médias) est géré par le coffre.
    const r = await coffre.fetch(request);
    const h = new Headers(r.headers);
    for (const [k, v] of Object.entries(CORS)) h.set(k, v);
    return new Response(r.body, { status: r.status, headers: h });
  },
};

/** Coffre (« profil ») associé à un ancien code d'accès, ou null. */
function profilDuCode(code, env) {
  if (!code) return null;
  if (env.CODE_ACCES && code === env.CODE_ACCES) return 'nanon';
  try {
    const codes = JSON.parse(env.CODES || '{}');
    const p = codes[code];
    // Nom de profil simple (lettres, chiffres, tirets) : il sert à nommer le coffre.
    if (typeof p === 'string' && /^[a-z0-9-]{1,30}$/.test(p)) return p;
  } catch (_) { /* CODES mal formé : seuls les codes valides passent */ }
  return null;
}

/**
 * Les adresses autorisées à avoir un compte, avec le coffre de chacune.
 * Format du secret ADRESSES_AUTORISEES : « adresse=coffre », séparés par des virgules,
 * des points-virgules ou des retours à la ligne. Pas de guillemets (pratique au téléphone).
 * Majuscules et minuscules ne comptent pas. Sans « =coffre », le coffre porte un nom
 * tiré de l'adresse. Deux adresses ne peuvent pas partager un coffre (sinon elles
 * partageraient aussi le plafond de dépense) : la deuxième est ignorée.
 */
function adressesAutorisees(env) {
  const liste = new Map();
  const pris = new Set();
  for (const morceau of String(env.ADRESSES_AUTORISEES || '').split(/[,;\n]+/)) {
    const [adresse, nom] = morceau.split('=').map((x) => x.trim().toLowerCase());
    if (!adresse || !adresse.includes('@')) continue;
    const coffre = nom || `m-${adresse.replace(/[^a-z0-9]+/g, '-')}`.slice(0, 60);
    if (!/^[a-z0-9-]{1,60}$/.test(coffre) || pris.has(coffre) || liste.has(adresse)) continue;
    pris.add(coffre);
    liste.set(adresse, coffre);
  }
  return liste;
}

/** Met une adresse mail sous sa forme de référence : sans espaces, en minuscules. */
const normaliser = (email) => String(email || '').trim().toLowerCase();

/** Le Durable Object des comptes (un seul pour tout le monde). */
const objetComptes = (env) => env.COMPTES.get(env.COMPTES.idFromName('comptes'));

/** Appelle une action du Durable Object des comptes : renvoie { status, data }. */
async function appelComptes(env, action, data) {
  const r = await objetComptes(env).fetch(`https://comptes/${action}`, { method: 'POST', body: JSON.stringify(data) });
  return { status: r.status, data: await r.json() };
}

/**
 * Identifie l'auteur d'une requête : { profil (nom du coffre), compte (adresse mail), prenom }.
 * Renvoie null si rien n'est valable.
 */
async function identifier(request, env) {
  const auth = request.headers.get('authorization') || '';
  if (auth.toLowerCase().startsWith('bearer ')) {
    const { status, data } = await appelComptes(env, 'session', { jeton: auth.slice(7).trim() });
    if (status !== 200) return null;
    // L'adresse doit toujours être dans la liste : la retirer coupe l'accès tout de suite.
    const profil = adressesAutorisees(env).get(data.email);
    if (!profil) return null;
    // Prénom affiché : le nom du coffre (« nanon ») ou, à défaut, le début de l'adresse.
    const prenom = profil.startsWith('m-') ? data.email.split(/[@._+-]/)[0] : profil;
    return { profil, compte: data.email, prenom };
  }
  // Ancien code d'accès, tant qu'il n'est pas coupé.
  if ((env.CODE_ACCES_ACTIF || 'oui').toLowerCase() === 'non') return null;
  const profil = profilDuCode(request.headers.get('x-code'), env);
  return profil ? { profil, compte: '', prenom: profil } : null;
}

/** Plafond de dépense par jour (dollars, 0 = aucun) : par adresse mail, sinon par coffre, sinon PLAFOND_JOUR. */
function plafondDe(qui, env) {
  try {
    const p = JSON.parse(env.PLAFONDS || '{}');
    for (const cle of [qui.compte, qui.profil]) {
      if (cle && p[cle] !== undefined) return Number(p[cle]) || 0;
    }
  } catch (_) {}
  return Number(env.PLAFOND_JOUR || 0);
}

/**
 * Les routes « /compte/… » : tout ce qui concerne la connexion.
 *
 *   POST /compte/creer          { email, motDePasse }  → envoie un code à 6 chiffres par mail
 *   POST /compte/confirmer      { email, code }        → crée le compte, renvoie une session
 *   POST /compte/connexion      { email, motDePasse }  → renvoie une session { jeton, expire, email }
 *   POST /compte/deconnexion    (avec le jeton)        → ferme la session
 *   POST /compte/oubli          { email }              → envoie le lien par mail
 *   GET  /compte/reinitialiser?jeton=…                 → la page du lien
 *   POST /compte/reinitialiser  (formulaire de la page) → change le mot de passe
 */
async function routesCompte(request, env, ctx, url) {
  const route = url.pathname.slice('/compte/'.length);

  // ---- La page ouverte en touchant le lien du mail ----
  // L'afficher ne « consomme » pas le lien (certaines messageries ouvrent les liens
  // toutes seules pour les vérifier) : il n'est consommé qu'en validant le formulaire.
  if (route === 'reinitialiser' && request.method === 'GET') {
    const jeton = url.searchParams.get('jeton') || '';
    const { data } = await appelComptes(env, 'lien', { jeton });
    return data.valide ? pageFormulaire(jeton) : pageLienMort();
  }
  if (request.method !== 'POST') return json({ erreur: 'introuvable' }, 404);

  // Frein par appareil (adresse IP) sur toutes ces routes.
  const ip = request.headers.get('cf-connecting-ip') || 'inconnue';
  if ((await appelComptes(env, 'ip', { ip })).data.trop) {
    return json({ erreur: 'Trop de demandes. Réessaie dans quelques minutes.' }, 429);
  }

  // ---- Le formulaire de la page du lien ----
  if (route === 'reinitialiser') {
    const f = await request.formData();
    const jeton = String(f.get('jeton') || '');
    const mdp = String(f.get('motDePasse') || '');
    if (!(await appelComptes(env, 'lien', { jeton })).data.valide) return pageLienMort();
    const souci = mdp !== String(f.get('confirmation') || '') ? 'Les deux mots de passe ne sont pas identiques.' : soucisMotDePasse(mdp);
    if (souci) return pageFormulaire(jeton, souci); // le lien reste valable pour réessayer
    const { status } = await appelComptes(env, 'reinitialiser', { jeton, motDePasse: mdp });
    return status === 200 ? pageReussite(env) : pageLienMort();
  }

  if (route === 'deconnexion') {
    const auth = request.headers.get('authorization') || '';
    await appelComptes(env, 'deconnexion', { jeton: auth.slice(7).trim() });
    return json({ ok: true });
  }

  let d;
  try {
    d = await request.json();
  } catch (_) {
    d = null;
  }
  if (!d || typeof d !== 'object') return json({ erreur: 'Demande illisible.' }, 400);
  const email = normaliser(d.email);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) {
    return json({ erreur: 'Cette adresse mail n\'a pas l\'air valable.' }, 400);
  }
  const autorisee = adressesAutorisees(env).has(email);

  if (route === 'creer') {
    // Seules les adresses de la liste peuvent créer un compte.
    if (!autorisee) return json({ erreur: 'Cette adresse n\'est pas autorisée à créer un compte.' }, 403);
    const souci = soucisMotDePasse(String(d.motDePasse || ''), email);
    if (souci) return json({ erreur: souci }, 400);
    if (!env.RESEND_API_KEY) return json({ erreur: 'L\'envoi de mails n\'est pas encore réglé sur le serveur.' }, 503);
    const { status, data } = await appelComptes(env, 'creer', { email, motDePasse: String(d.motDePasse) });
    if (status !== 200) return json(data, status);
    const m = mailCode(data.code);
    const echec = await envoyerMail(env, email, m.sujet, m.texte, m.html);
    if (echec) {
      console.error('Mail non envoyé :', echec); // visible dans les journaux Cloudflare
      return json({ erreur: 'Le mail n\'a pas pu être envoyé. Réessaie dans un moment.' }, 502);
    }
    return json({ ok: true });
  }

  if (route === 'confirmer') {
    if (!autorisee) return json({ erreur: 'Cette adresse n\'est pas autorisée à créer un compte.' }, 403);
    const { status, data } = await appelComptes(env, 'confirmer', { email, code: String(d.code || '') });
    return json(data, status);
  }

  if (route === 'connexion') {
    const { status, data } = await appelComptes(env, 'connexion', { email, motDePasse: String(d.motDePasse || '').slice(0, MDP_MAX) });
    // Compte existant mais adresse retirée de la liste : même réponse qu'un mauvais mot de passe.
    if (status === 200 && !autorisee) {
      await appelComptes(env, 'deconnexion', { jeton: data.jeton });
      return json({ erreur: 'Adresse mail ou mot de passe incorrect.' }, 401);
    }
    return json(data, status);
  }

  if (route === 'oubli') {
    if (!env.RESEND_API_KEY) return json({ erreur: 'L\'envoi de mails n\'est pas encore réglé sur le serveur.' }, 503);
    // Toujours la même réponse, que le compte existe ou non (on ne révèle rien).
    // Le mail part « en arrière-plan » : la réponse arrive aussi vite dans les deux cas.
    if (autorisee) {
      ctx.waitUntil((async () => {
        const { data } = await appelComptes(env, 'oubli', { email });
        if (!data.jeton) return;
        const m = mailLien(`${url.origin}/compte/reinitialiser?jeton=${data.jeton}`);
        const echec = await envoyerMail(env, email, m.sujet, m.texte, m.html);
        if (echec) console.error('Mail non envoyé :', echec);
      })());
    }
    return json({ ok: true });
  }

  return json({ erreur: 'introuvable' }, 404);
}

/** Message si le mot de passe ne convient pas, sinon null. */
function soucisMotDePasse(mdp, email = '') {
  if (mdp.length < MDP_MIN) return `Le mot de passe doit faire au moins ${MDP_MIN} caractères.`;
  if (mdp.length > MDP_MAX) return 'Ce mot de passe est trop long.';
  if (email && mdp.toLowerCase() === email) return 'Le mot de passe ne doit pas être ton adresse mail.';
  return null;
}

/** Envoie la requête à l'API Claude avec la clé du serveur, et compte ce qu'elle coûte. */
async function relaisClaude(request, env, ctx, coffre, plafond) {
  const etat = await (await coffre.fetch('https://coffre/conso')).json();
  if (plafond > 0 && etat.cout >= plafond) {
    return json({
      erreur: `Limite du jour atteinte (${etat.cout.toFixed(2)} $ sur ${plafond.toFixed(2)} $). On reprend demain ! ` +
        'En attendant, le mode vocal 🎙️ marche toujours.',
    }, 429);
  }

  const corps = await request.text();
  let modele = '';
  try {
    modele = JSON.parse(corps).model || '';
  } catch (_) { /* corps invalide : l'API répondra l'erreur */ }

  const rep = await fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-api-key': env.ANTHROPIC_API_KEY,
      // Version et options de l'API choisies par l'appli (ex. repli automatique de modèle).
      'anthropic-version': request.headers.get('anthropic-version') || '2023-06-01',
      ...(request.headers.get('anthropic-beta') ? { 'anthropic-beta': request.headers.get('anthropic-beta') } : {}),
    },
    body: corps,
  });

  const entetes = new Headers({ ...CORS, 'content-type': rep.headers.get('content-type') || 'application/json' });
  entetes.set('x-depense-jour', String(etat.cout || 0));

  const enFlux = (rep.headers.get('content-type') || '').includes('text/event-stream');
  if (!rep.ok || !rep.body) {
    return new Response(rep.body, { status: rep.status, headers: entetes });
  }

  if (!enFlux) {
    // Réponse d'un bloc (ex. lecture d'un cours) : on lit l'usage puis on renvoie tel quel.
    const texte = await rep.text();
    try {
      const j = JSON.parse(texte);
      ctx.waitUntil(ajouterConso(coffre, cout(j.usage, j.model || modele)));
    } catch (_) { /* rien à compter */ }
    return new Response(texte, { status: rep.status, headers: entetes });
  }

  // Réponse en flux (le texte s'affiche au fur et à mesure) : on la duplique,
  // une copie part vers l'appli, l'autre est lue ici pour trouver l'usage.
  const [versAppli, versCompteur] = rep.body.tee();
  ctx.waitUntil(compterFlux(versCompteur, modele, coffre));
  return new Response(versAppli, { status: rep.status, headers: entetes });
}

/** Lit le flux SSE de Claude pour récupérer l'usage (message_start + message_delta). */
async function compterFlux(flux, modele, coffre) {
  const lecteur = flux.pipeThrough(new TextDecoderStream()).getReader();
  const usage = {};
  let reste = '';
  for (;;) {
    const { value, done } = await lecteur.read();
    if (done) break;
    reste += value;
    const lignes = reste.split('\n');
    reste = lignes.pop();
    for (const l of lignes) {
      if (!l.startsWith('data:')) continue;
      try {
        const ev = JSON.parse(l.slice(5));
        if (ev.type === 'message_start') {
          Object.assign(usage, ev.message?.usage || {});
          modele = ev.message?.model || modele;
        } else if (ev.type === 'message_delta' && ev.usage) {
          Object.assign(usage, ev.usage);
        }
      } catch (_) { /* ligne incomplète */ }
    }
  }
  await ajouterConso(coffre, cout(usage, modele));
}

function ajouterConso(coffre, montant) {
  return coffre.fetch('https://coffre/conso', { method: 'POST', body: JSON.stringify({ cout: montant }) });
}

/**
 * Transmet les lignes du journal à la Google Sheet (Apps Script).
 *
 * Chaque ligne est rattachée au compte : c'est le serveur qui écrit l'adresse mail
 * (colonne « Compte »), d'après la session. L'appli ne peut donc pas se tromper de
 * compte ni se faire passer pour un autre.
 *
 * Tout est dans un try/catch : si l'envoi plante (adresse invalide, Google injoignable…),
 * on renvoie quand même une réponse AVEC les en-têtes CORS. Sans ça, Cloudflare renvoie
 * sa propre page d'erreur sans CORS et le navigateur n'affiche qu'un « Failed to fetch »
 * qui ne dit rien de la vraie cause.
 */
async function relaisJournal(request, env, qui) {
  const adresse = (env.SHEET_URL || '').trim(); // un espace ou un retour à la ligne collé par erreur
  if (!adresse) return json({ ok: false, erreur: 'Journal non configuré (secret SHEET_URL vide)' });
  try {
    const corps = JSON.parse(await request.text());
    // Avec l'ancien code d'accès il n'y a pas d'adresse : on note le coffre, pour s'y retrouver.
    const compte = qui.compte || `${qui.profil} (code d'accès)`;
    corps.rows = (corps.rows || []).map((ligne) => ({ ...ligne, compte }));
    const r = await fetch(adresse, {
      method: 'POST',
      headers: { 'content-type': 'text/plain;charset=utf-8' },
      body: JSON.stringify(corps),
      redirect: 'follow',
    });
    const texte = await r.text();
    const ok = r.ok && texte.trim() === 'ok';
    return json({
      ok,
      // Le début de la réponse de Google : en cas d'échec, c'est elle qui dit pourquoi.
      reponse: ok ? 'ok' : `HTTP ${r.status} — ${texte.slice(0, 150)}`,
      ...(ok ? {} : { adresse: formeAdresse(adresse) }),
    });
  } catch (e) {
    return json({ ok: false, erreur: `envoi impossible : ${e.message}`, adresse: formeAdresse(adresse) });
  }
}

/**
 * Décrit la forme de l'adresse du script sans la dévoiler (elle doit rester secrète) :
 * aide à repérer une adresse de tableur au lieu de celle du script, un /exec manquant…
 */
function formeAdresse(a) {
  const pb = [];
  if (!a.startsWith('https://script.google.com/macros/s/')) pb.push('ne commence pas par https://script.google.com/macros/s/');
  if (!a.split('?')[0].endsWith('/exec')) pb.push('ne finit pas par /exec');
  if (a.includes('docs.google.com')) pb.push('c\'est l\'adresse du tableur, pas du script');
  if (/\s/.test(a)) pb.push('contient un espace');
  return pb.length ? `SHEET_URL ${pb.join(', ')}` : 'forme de SHEET_URL correcte';
}

/**
 * Le coffre : un Durable Object avec sa base SQLite.
 *
 * Tables :
 * - docs   : un document JSON par conversation / projet / cours (+ suppressions)
 * - medias : les photos et fichiers, découpés en morceaux de 1 Mo (limite SQLite de 2 Mo par valeur)
 * - conso  : dépense estimée par jour
 *
 * Synchronisation : chaque écriture reçoit un numéro « rev » croissant. L'appli demande
 * « ce qui a changé depuis rev N » et reçoit les documents modifiés ou supprimés.
 */
export class Coffre {
  constructor(state) {
    this.sql = state.storage.sql;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS docs (
        genre TEXT NOT NULL, id TEXT NOT NULL, rev INTEGER NOT NULL,
        supprime INTEGER NOT NULL DEFAULT 0, corps TEXT,
        PRIMARY KEY (genre, id));
      CREATE INDEX IF NOT EXISTS docs_rev ON docs(rev);
      CREATE TABLE IF NOT EXISTS medias (id TEXT NOT NULL, n INTEGER NOT NULL, data BLOB, PRIMARY KEY (id, n));
      CREATE TABLE IF NOT EXISTS medias_info (id TEXT PRIMARY KEY, mime TEXT, taille INTEGER, morceaux INTEGER);
      CREATE TABLE IF NOT EXISTS conso (jour TEXT PRIMARY KEY, cout REAL NOT NULL);
      CREATE TABLE IF NOT EXISTS compteur (nom TEXT PRIMARY KEY, valeur INTEGER NOT NULL);
    `);
  }

  /** Numéro de révision suivant (pour la synchronisation). */
  rev() {
    this.sql.exec(`INSERT INTO compteur VALUES ('rev', 1) ON CONFLICT(nom) DO UPDATE SET valeur = valeur + 1`);
    return this.sql.exec(`SELECT valeur FROM compteur WHERE nom = 'rev'`).one().valeur;
  }

  async fetch(request) {
    const url = new URL(request.url);
    const parts = url.pathname.split('/').filter(Boolean);
    const m = request.method;

    // ---- Consommation du jour (heure de Paris) ----
    if (parts[0] === 'conso') {
      const jour = new Date().toLocaleDateString('fr-CA', { timeZone: 'Europe/Paris' });
      if (m === 'POST') {
        const { cout } = await request.json();
        this.sql.exec(`INSERT INTO conso VALUES (?, ?) ON CONFLICT(jour) DO UPDATE SET cout = cout + excluded.cout`,
          jour, Number(cout) || 0);
      }
      const r = this.sql.exec(`SELECT cout FROM conso WHERE jour = ?`, jour).toArray();
      return Response.json({ jour, cout: r.length ? r[0].cout : 0 });
    }

    // ---- Changements depuis une révision : GET /changes?depuis=N ----
    if (parts[0] === 'changes' && m === 'GET') {
      const depuis = Number(url.searchParams.get('depuis') || 0);
      const lignes = this.sql.exec(
        `SELECT genre, id, rev, supprime, corps FROM docs WHERE rev > ? ORDER BY rev LIMIT 500`, depuis).toArray();
      const fin = lignes.length ? lignes[lignes.length - 1].rev : depuis;
      return Response.json({
        rev: fin,
        suite: lignes.length === 500, // il en reste : l'appli redemande
        docs: lignes.map((l) => ({ genre: l.genre, id: l.id, supprime: !!l.supprime, doc: l.supprime ? null : JSON.parse(l.corps) })),
      });
    }

    // ---- Documents : PUT / DELETE /data/<genre>/<id> ----
    if (parts[0] === 'data' && parts.length === 3) {
      const [, genre, id] = parts;
      if (!['conversations', 'projets', 'cours'].includes(genre)) return new Response('genre inconnu', { status: 400 });
      if (m === 'PUT') {
        const corps = await request.text();
        if (corps.length > 1900000) return Response.json({ erreur: 'Document trop gros' }, { status: 413 });
        JSON.parse(corps); // refuse un JSON invalide
        const rev = this.rev();
        this.sql.exec(`INSERT INTO docs VALUES (?, ?, ?, 0, ?) ON CONFLICT(genre, id) DO UPDATE SET rev = excluded.rev, supprime = 0, corps = excluded.corps`,
          genre, id, rev, corps);
        return Response.json({ rev });
      }
      if (m === 'DELETE') {
        const rev = this.rev();
        this.sql.exec(`INSERT INTO docs VALUES (?, ?, ?, 1, NULL) ON CONFLICT(genre, id) DO UPDATE SET rev = excluded.rev, supprime = 1, corps = NULL`,
          genre, id, rev);
        return Response.json({ rev });
      }
    }

    // ---- Médias : PUT / GET / DELETE /media/<id> ----
    if (parts[0] === 'media' && parts.length === 2) {
      const id = parts[1];
      if (m === 'PUT') {
        const octets = new Uint8Array(await request.arrayBuffer());
        const TAILLE = 1000000;
        this.sql.exec(`DELETE FROM medias WHERE id = ?`, id);
        let n = 0;
        for (let i = 0; i < octets.length; i += TAILLE, n++) {
          this.sql.exec(`INSERT INTO medias VALUES (?, ?, ?)`, id, n, octets.slice(i, i + TAILLE));
        }
        this.sql.exec(`INSERT OR REPLACE INTO medias_info VALUES (?, ?, ?, ?)`,
          id, request.headers.get('content-type') || 'application/octet-stream', octets.length, n);
        return Response.json({ ok: true, taille: octets.length });
      }
      if (m === 'GET') {
        const info = this.sql.exec(`SELECT mime, taille FROM medias_info WHERE id = ?`, id).toArray();
        if (!info.length) return new Response('introuvable', { status: 404 });
        const morceaux = this.sql.exec(`SELECT data FROM medias WHERE id = ? ORDER BY n`, id).toArray();
        const tout = new Uint8Array(info[0].taille);
        let pos = 0;
        for (const { data } of morceaux) {
          const b = new Uint8Array(data);
          tout.set(b, pos);
          pos += b.length;
        }
        return new Response(tout, { headers: { 'content-type': info[0].mime, 'cache-control': 'private, max-age=31536000, immutable' } });
      }
      if (m === 'DELETE') {
        this.sql.exec(`DELETE FROM medias WHERE id = ?`, id);
        this.sql.exec(`DELETE FROM medias_info WHERE id = ?`, id);
        return Response.json({ ok: true });
      }
    }

    // Liste des médias présents (pour renvoyer ceux qui manquent) : GET /media
    if (parts[0] === 'media' && parts.length === 1 && m === 'GET') {
      return Response.json(this.sql.exec(`SELECT id FROM medias_info`).toArray().map((r) => r.id));
    }

    return new Response('introuvable', { status: 404 });
  }
}
