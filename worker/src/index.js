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
 * Sécurité : chaque requête porte l'en-tête « X-Code ». Chaque code mène à un profil
 * (une personne), qui a son propre coffre (ses conversations, projets, fichiers) et
 * son propre plafond de dépense :
 *   - CODE_ACCES  → profil « nanon » (le code d'origine, ses données ne bougent pas) ;
 *   - CODES       → codes supplémentaires, en JSON : {"code-de-papa": "seb", "code-de-gaby": "gaby"}.
 *
 * Secrets (posés par le robot GitHub, voir .github/workflows/worker.yml) :
 *   ANTHROPIC_API_KEY, CODE_ACCES, CODES, ELEVENLABS_AGENT_ID, SHEET_URL
 * Variables (wrangler.toml) :
 *   PLAFOND_JOUR  plafond par défaut, en dollars par jour et par personne (0 = aucun)
 *   PLAFONDS      plafonds particuliers en JSON, ex. {"seb": 3}
 */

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
  'Access-Control-Allow-Headers': 'content-type, x-code, anthropic-version, anthropic-beta',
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

    // Code d'accès → profil de la personne (null si le code est inconnu).
    const profil = profilDuCode(request.headers.get('x-code'), env);
    if (!profil) return json({ erreur: 'Code d\'accès incorrect.' }, 401);

    // Un « coffre » par personne : le nom du profil désigne toujours le même coffre.
    const coffre = env.COFFRE.get(env.COFFRE.idFromName(profil));
    const plafond = plafondDe(profil, env);

    if (url.pathname === '/claude' && request.method === 'POST') return relaisClaude(request, env, ctx, coffre, plafond);
    if (url.pathname === '/log' && request.method === 'POST') return relaisJournal(request, env);
    if (url.pathname === '/config') {
      const etat = await (await coffre.fetch('https://coffre/conso')).json();
      return json({
        profil,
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

/** Profil associé à un code d'accès, ou null. */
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

/** Plafond de dépense par jour d'un profil (dollars, 0 = aucun). */
function plafondDe(profil, env) {
  try {
    const p = JSON.parse(env.PLAFONDS || '{}');
    if (p[profil] !== undefined) return Number(p[profil]) || 0;
  } catch (_) {}
  return Number(env.PLAFOND_JOUR || 0);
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
 * Tout est dans un try/catch : si l'envoi plante (adresse invalide, Google injoignable…),
 * on renvoie quand même une réponse AVEC les en-têtes CORS. Sans ça, Cloudflare renvoie
 * sa propre page d'erreur sans CORS et le navigateur n'affiche qu'un « Failed to fetch »
 * qui ne dit rien de la vraie cause.
 */
async function relaisJournal(request, env) {
  const adresse = (env.SHEET_URL || '').trim(); // un espace ou un retour à la ligne collé par erreur
  if (!adresse) return json({ ok: false, erreur: 'Journal non configuré (secret SHEET_URL vide)' });
  try {
    const r = await fetch(adresse, {
      method: 'POST',
      headers: { 'content-type': 'text/plain;charset=utf-8' },
      body: await request.text(),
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
