/**
 * Nanoune AI — les comptes (connexion par adresse mail + mot de passe).
 *
 * Tout ce fichier tourne dans un Durable Object « Comptes » : un petit programme
 * Cloudflare qui possède sa propre base SQLite (le même moteur que D1) et qui traite
 * les demandes une par une. C'est ce « une par une » qui garantit qu'un lien de
 * réinitialisation ne peut servir qu'une seule fois, même si on clique deux fois.
 *
 * Ce qui est stocké (jamais de mot de passe ni de jeton en clair) :
 * - comptes   : adresse mail + empreinte du mot de passe (scrypt, voir plus bas) ;
 * - attentes  : comptes en cours de création, en attente du code reçu par mail ;
 * - sessions  : empreinte du jeton de session + date d'expiration ;
 * - reinits   : empreinte du jeton du lien « mot de passe oublié » + date d'expiration ;
 * - limites   : compteurs anti-abus (essais de mot de passe, nombre de mails envoyés) ;
 * - membres   : (1.11.0) qui a le droit d'avoir un compte, avec son rôle (parent ou
 *               enfant), son foyer, son coffre, sa classe, son plafond et les « contextes »
 *               (ce que le parent et l'enfant disent de l'enfant au prof) ;
 * - foyers    : (1.11.0) les foyers de la famille. Un parent ne voit que les enfants du sien.
 *
 * Le Worker (index.js) appelle ce Durable Object avec de petites requêtes internes
 * « POST /action » ; lui seul peut le joindre, il n'est pas exposé sur Internet.
 */
import { scrypt, randomBytes, timingSafeEqual, createHash, randomInt } from 'node:crypto';

// ---------------------------------------------------------------------------
// Réglages (durées en secondes). Modifiables ici, puis redéployer le relais.
// ---------------------------------------------------------------------------
export const DUREE_SESSION = 30 * 24 * 3600; // une session dure 30 jours…
const SEUIL_PROLONGATION = 15 * 24 * 3600; //  …et repart pour 30 jours si on s'en sert dans les 15 derniers
export const DUREE_LIEN = 15 * 60; //            lien « mot de passe oublié » : 15 minutes, un seul usage
export const DUREE_CODE = 15 * 60; //            code de confirmation à la création du compte : 15 minutes
const ESSAIS_CODE = 5; //                        erreurs permises sur le code de confirmation
const ESSAIS_CONNEXION = 8; //                   mauvais mots de passe permis par adresse…
const FENETRE_CONNEXION = 15 * 60; //            …par quart d'heure
const MAILS_PAR_ADRESSE = 4; //                  mails envoyés à une même adresse…
const FENETRE_MAILS = 3600; //                   …par heure
const MAILS_PAR_JOUR = 40; //                    tous mails confondus (l'offre gratuite Resend en permet 100)
const DEMANDES_PAR_IP = 40; //                   demandes « compte » par appareil (adresse IP)…
const FENETRE_IP = 10 * 60; //                   …par 10 minutes
export const MDP_MIN = 8; //                     longueur minimale d'un mot de passe
export const MDP_MAX = 200;
export const CONTEXTE_MAX = 4000; //             longueur maximale d'un « contexte » (caractères)
// Les classes proposées dans l'appli ('' = non précisée).
export const CLASSES = ['', 'CP', 'CE1', 'CE2', 'CM1', 'CM2', '6e', '5e', '4e', '3e', '2de', '1re', 'Terminale', 'Adulte'];

// Paramètres de scrypt (recommandation OWASP : N=2^15, r=8, p=3). Environ 0,2 s de
// calcul et 32 Mo de mémoire par vérification : négligeable pour nous, très coûteux
// pour quelqu'un qui voudrait essayer des millions de mots de passe.
const SCRYPT = { N: 32768, r: 8, p: 3 };

const maintenant = () => Math.floor(Date.now() / 1000);

/** Empreinte SHA-256 (hexadécimal) : sert pour les jetons, qui sont déjà longs et aléatoires. */
const sha256 = (texte) => createHash('sha256').update(texte).digest('hex');

/** Jeton aléatoire de 32 octets (256 bits), en texte utilisable dans une adresse web. */
const nouveauJeton = () => randomBytes(32).toString('base64url');

function scryptAsync(motDePasse, sel, params) {
  return new Promise((ok, ko) => {
    scrypt(motDePasse.normalize('NFKC'), sel, 32, { ...params, maxmem: 64 * 1024 * 1024 }, (e, cle) => (e ? ko(e) : ok(cle)));
  });
}

/**
 * Empreinte d'un mot de passe : « scrypt$N$r$p$sel$empreinte ».
 * Le sel (16 octets aléatoires, différent pour chaque compte) empêche de comparer
 * deux comptes entre eux ; les paramètres sont gardés avec l'empreinte pour pouvoir
 * les durcir plus tard sans casser les comptes existants.
 */
async function hacher(motDePasse) {
  const sel = randomBytes(16);
  const cle = await scryptAsync(motDePasse, sel, SCRYPT);
  return ['scrypt', SCRYPT.N, SCRYPT.r, SCRYPT.p, sel.toString('base64'), cle.toString('base64')].join('$');
}

/** Vérifie un mot de passe contre une empreinte (comparaison à temps constant). */
async function verifier(motDePasse, empreinte) {
  const [algo, N, r, p, sel, attendu] = String(empreinte).split('$');
  if (algo !== 'scrypt') return false;
  const cle = await scryptAsync(motDePasse, Buffer.from(sel, 'base64'), { N: Number(N), r: Number(r), p: Number(p) });
  const ref = Buffer.from(attendu, 'base64');
  return cle.length === ref.length && timingSafeEqual(cle, ref);
}

// Empreinte bidon : quand l'adresse n'a pas de compte, on fait quand même le calcul,
// pour que la réponse prenne le même temps (sinon on pourrait deviner qui a un compte).
let empreinteBidon = null;

const rep = (data, status = 200) => Response.json(data, { status });

/** Met une adresse mail sous sa forme de référence : sans espaces, en minuscules. */
export const normaliser = (email) => String(email || '').trim().toLowerCase();

/** Nom de coffre tiré d'une adresse (quand on n'en impose pas un). */
const coffreDe = (email) => `m-${email.replace(/[^a-z0-9]+/g, '-')}`.slice(0, 60);

/**
 * Lit l'ancien secret ADRESSES_AUTORISEES (« adresse=coffre, adresse=coffre »).
 * Depuis la 1.11.0 il ne sert plus qu'UNE fois, pour remplir la table « membres » au
 * premier démarrage : ensuite, tout se règle dans l'écran « Famille » de l'appli.
 */
export function lireAnciennesAdresses(texte) {
  const liste = new Map();
  const pris = new Set();
  for (const morceau of String(texte || '').split(/[,;\n]+/)) {
    const [adresse, nom] = morceau.split('=').map((x) => x.trim().toLowerCase());
    if (!adresse || !adresse.includes('@')) continue;
    const coffre = nom || coffreDe(adresse);
    if (!/^[a-z0-9-]{1,60}$/.test(coffre) || pris.has(coffre) || liste.has(adresse)) continue;
    pris.add(coffre);
    liste.set(adresse, coffre);
  }
  return liste;
}

/** Ce qu'on a le droit de dire d'un membre à l'appli (jamais le contexte du parent). */
/** « nanon » → « Nanon » (prénom affiché, tiré du nom du coffre ou de l'adresse). */
const majuscule = (t) => (t ? t[0].toUpperCase() + t.slice(1) : t);

const fiche = (m) => ({
  email: m.email, role: m.role, foyer: m.foyer, prenom: m.prenom, classe: m.classe,
  plafond: m.plafond, admin: !!m.admin,
});

export class Comptes {
  constructor(state, env) {
    this.sql = state.storage.sql;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS comptes (email TEXT PRIMARY KEY, empreinte TEXT NOT NULL, cree INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS attentes (
        email TEXT PRIMARY KEY, empreinte TEXT NOT NULL, code TEXT NOT NULL,
        expire INTEGER NOT NULL, essais INTEGER NOT NULL DEFAULT 0);
      CREATE TABLE IF NOT EXISTS sessions (jeton TEXT PRIMARY KEY, email TEXT NOT NULL, cree INTEGER NOT NULL, expire INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS sessions_email ON sessions(email);
      CREATE TABLE IF NOT EXISTS reinits (jeton TEXT PRIMARY KEY, email TEXT NOT NULL, expire INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS limites (cle TEXT PRIMARY KEY, n INTEGER NOT NULL, debut INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS foyers (id TEXT PRIMARY KEY, nom TEXT NOT NULL);
      CREATE TABLE IF NOT EXISTS membres (
        email TEXT PRIMARY KEY, role TEXT NOT NULL, foyer TEXT NOT NULL, coffre TEXT NOT NULL UNIQUE,
        prenom TEXT NOT NULL DEFAULT '', classe TEXT NOT NULL DEFAULT '', plafond REAL,
        admin INTEGER NOT NULL DEFAULT 0,
        ctx_parent TEXT NOT NULL DEFAULT '', ctx_enfant TEXT NOT NULL DEFAULT '', ajoute INTEGER NOT NULL);
    `);
    this.amorcer(env || {});
  }

  /**
   * Mise en route de la table « membres » (ne fait plus rien une fois en place) :
   * - si elle est vide, on y recopie l'ancien secret ADRESSES_AUTORISEES : chacun garde
   *   son coffre, donc ses conversations. Tout le monde arrive dans un même foyer ;
   * - l'adresse du secret ADMINISTRATEUR devient « parent » et administratrice : c'est
   *   le seul compte qui voit l'écran « Famille » et peut inviter du monde.
   */
  amorcer(env) {
    const t = maintenant();
    if (!this.sql.exec(`SELECT 1 FROM membres LIMIT 1`).toArray().length) {
      for (const [email, coffre] of lireAnciennesAdresses(env.ADRESSES_AUTORISEES)) {
        this.sql.exec(`INSERT OR IGNORE INTO foyers VALUES ('f1', 'Ma famille')`);
        this.sql.exec(`INSERT OR IGNORE INTO membres (email, role, foyer, coffre, prenom, ajoute) VALUES (?, 'enfant', 'f1', ?, ?, ?)`,
          email, coffre, majuscule(coffre.startsWith('m-') ? email.split(/[@._+-]/)[0] : coffre), t);
      }
    }
    const admin = normaliser(env.ADMINISTRATEUR);
    if (!admin.includes('@')) return;
    this.sql.exec(`INSERT OR IGNORE INTO foyers VALUES ('f1', 'Ma famille')`);
    this.sql.exec(`INSERT OR IGNORE INTO membres (email, role, foyer, coffre, prenom, ajoute) VALUES (?, 'parent', 'f1', ?, ?, ?)`,
      admin, coffreDe(admin), majuscule(admin.split(/[@._+-]/)[0]), t);
    this.sql.exec(`UPDATE membres SET role = 'parent', admin = 1 WHERE email = ?`, admin);
    this.sql.exec(`UPDATE membres SET admin = 0 WHERE email != ?`, admin);
  }

  /** La ligne « membres » d'une adresse, ou undefined si elle n'est pas (ou plus) invitée. */
  membre(email) {
    return this.sql.exec(`SELECT * FROM membres WHERE email = ?`, email).toArray()[0];
  }

  /** L'enfant [enfant] si [parent] est bien un parent du même foyer, sinon undefined. */
  enfantDe(parent, enfant) {
    const p = this.membre(parent);
    const e = this.membre(enfant);
    return p && e && p.role === 'parent' && e.role === 'enfant' && p.foyer === e.foyer ? e : undefined;
  }

  // ---- Compteurs anti-abus ----

  /** Nombre d'événements déjà comptés pour cette clé dans la fenêtre en cours. */
  compte(cle, fenetre) {
    const l = this.sql.exec(`SELECT n, debut FROM limites WHERE cle = ?`, cle).toArray()[0];
    return l && l.debut + fenetre > maintenant() ? l.n : 0;
  }

  /** Ajoute un événement au compteur (la fenêtre repart de zéro si elle est finie). */
  noter(cle, fenetre) {
    const t = maintenant();
    const l = this.sql.exec(`SELECT n, debut FROM limites WHERE cle = ?`, cle).toArray()[0];
    if (l && l.debut + fenetre > t) this.sql.exec(`UPDATE limites SET n = n + 1 WHERE cle = ?`, cle);
    else this.sql.exec(`INSERT OR REPLACE INTO limites VALUES (?, 1, ?)`, cle, t);
  }

  /** Peut-on encore envoyer un mail à cette adresse ? Si oui, on le compte tout de suite. */
  mailPermis(email) {
    if (this.compte(`mail:${email}`, FENETRE_MAILS) >= MAILS_PAR_ADRESSE) return false;
    if (this.compte('mails', 86400) >= MAILS_PAR_JOUR) return false;
    this.noter(`mail:${email}`, FENETRE_MAILS);
    this.noter('mails', 86400);
    return true;
  }

  /** Ménage : on efface ce qui a expiré (appelé de temps en temps, c'est rapide). */
  menage() {
    const t = maintenant();
    this.sql.exec(`DELETE FROM sessions WHERE expire < ?`, t);
    this.sql.exec(`DELETE FROM reinits WHERE expire < ?`, t);
    this.sql.exec(`DELETE FROM attentes WHERE expire < ?`, t);
    this.sql.exec(`DELETE FROM limites WHERE debut < ?`, t - 86400);
  }

  /** Ouvre une session : le jeton est renvoyé une seule fois, seule son empreinte est gardée. */
  ouvrirSession(email) {
    const jeton = nouveauJeton();
    const t = maintenant();
    this.sql.exec(`INSERT INTO sessions VALUES (?, ?, ?, ?)`, sha256(jeton), email, t, t + DUREE_SESSION);
    return { jeton, email, expire: t + DUREE_SESSION };
  }

  async fetch(request) {
    const action = new URL(request.url).pathname.slice(1);
    const d = request.method === 'POST' ? await request.json() : {};
    const t = maintenant();

    // ---- Vérification d'une session (à chaque requête de l'appli) ----
    if (action === 'session') {
      const cle = sha256(String(d.jeton || ''));
      const s = this.sql.exec(`SELECT email, expire FROM sessions WHERE jeton = ?`, cle).toArray()[0];
      if (!s || s.expire < t) return rep({ erreur: 'session' }, 401);
      // Session « glissante » : tant qu'on se sert de l'appli, on n'a pas à se reconnecter.
      if (s.expire - t < SEUIL_PROLONGATION) {
        this.sql.exec(`UPDATE sessions SET expire = ? WHERE jeton = ?`, t + DUREE_SESSION, cle);
      }
      // L'adresse doit toujours être invitée : la retirer coupe l'accès tout de suite.
      const m = this.membre(s.email);
      if (!m) return rep({ erreur: 'session' }, 401);
      // Les contextes partent vers le Worker (pour les consignes du prof), jamais vers l'appli.
      return rep({ ...fiche(m), coffre: m.coffre, ctxParent: m.ctx_parent, ctxEnfant: m.ctx_enfant });
    }

    // ---- Limite par appareil : freine un robot qui essaierait des choses en boucle ----
    if (action === 'ip') {
      if (this.compte(`ip:${d.ip}`, FENETRE_IP) >= DEMANDES_PAR_IP) return rep({ trop: true });
      this.noter(`ip:${d.ip}`, FENETRE_IP);
      return rep({ trop: false });
    }

    // ---- Création d'un compte, étape 1 : on garde la demande et on fabrique le code ----
    if (action === 'creer') {
      this.menage();
      // Seules les personnes invitées (table « membres ») peuvent créer un compte.
      if (!this.membre(d.email)) return rep({ erreur: 'Cette adresse n\'est pas autorisée à créer un compte.' }, 403);
      if (this.sql.exec(`SELECT 1 FROM comptes WHERE email = ?`, d.email).toArray().length) {
        return rep({ erreur: 'Un compte existe déjà pour cette adresse. Connecte-toi, ou utilise « Mot de passe oublié ».' }, 409);
      }
      if (!this.mailPermis(d.email)) {
        return rep({ erreur: 'Trop de mails envoyés pour le moment. Réessaie dans une heure.' }, 429);
      }
      // Code à 6 chiffres, tiré au sort par le générateur cryptographique.
      const code = String(randomInt(0, 1000000)).padStart(6, '0');
      this.sql.exec(`INSERT OR REPLACE INTO attentes VALUES (?, ?, ?, ?, 0)`,
        d.email, await hacher(d.motDePasse), sha256(`${d.email}:${code}`), t + DUREE_CODE);
      return rep({ code }); // le Worker l'envoie par mail ; il n'est jamais renvoyé à l'appli
    }

    // ---- Création d'un compte, étape 2 : le code reçu par mail prouve que l'adresse est la bonne ----
    if (action === 'confirmer') {
      if (!this.membre(d.email)) return rep({ erreur: 'Cette adresse n\'est pas autorisée à créer un compte.' }, 403);
      const a = this.sql.exec(`SELECT * FROM attentes WHERE email = ?`, d.email).toArray()[0];
      if (!a || a.expire < t) {
        return rep({ erreur: 'Ce code a expiré. Recommence la création du compte pour en recevoir un nouveau.' }, 410);
      }
      if (a.essais >= ESSAIS_CODE) {
        return rep({ erreur: 'Trop d\'essais. Recommence la création du compte pour recevoir un nouveau code.' }, 429);
      }
      if (a.code !== sha256(`${d.email}:${String(d.code || '').trim()}`)) {
        this.sql.exec(`UPDATE attentes SET essais = essais + 1 WHERE email = ?`, d.email);
        return rep({ erreur: 'Code incorrect. Regarde bien le dernier mail reçu.' }, 401);
      }
      this.sql.exec(`DELETE FROM attentes WHERE email = ?`, d.email);
      this.sql.exec(`INSERT OR REPLACE INTO comptes VALUES (?, ?, ?)`, d.email, a.empreinte, t);
      return rep(this.ouvrirSession(d.email));
    }

    // ---- Connexion ----
    if (action === 'connexion') {
      const cle = `connexion:${d.email}`;
      if (this.compte(cle, FENETRE_CONNEXION) >= ESSAIS_CONNEXION) {
        return rep({ erreur: 'Trop d\'essais. Réessaie dans un quart d\'heure, ou utilise « Mot de passe oublié ».' }, 429);
      }
      const c = this.sql.exec(`SELECT empreinte FROM comptes WHERE email = ?`, d.email).toArray()[0];
      empreinteBidon ??= await hacher('aucun compte');
      const ok = await verifier(d.motDePasse, c ? c.empreinte : empreinteBidon);
      // Compte existant mais invitation retirée : même réponse qu'un mauvais mot de passe.
      if (!c || !ok || !this.membre(d.email)) {
        this.noter(cle, FENETRE_CONNEXION);
        // Même message que l'adresse existe ou non.
        return rep({ erreur: 'Adresse mail ou mot de passe incorrect.' }, 401);
      }
      this.sql.exec(`DELETE FROM limites WHERE cle = ?`, cle);
      this.menage();
      return rep(this.ouvrirSession(d.email));
    }

    // ---- Déconnexion : la session est effacée, le jeton ne vaut plus rien ----
    if (action === 'deconnexion') {
      this.sql.exec(`DELETE FROM sessions WHERE jeton = ?`, sha256(String(d.jeton || '')));
      return rep({ ok: true });
    }

    // ---- Mot de passe oublié : fabrique le jeton du lien (si le compte existe) ----
    if (action === 'oubli') {
      this.menage();
      const existe = this.sql.exec(`SELECT 1 FROM comptes WHERE email = ?`, d.email).toArray().length > 0;
      if (!existe || !this.membre(d.email) || !this.mailPermis(d.email)) return rep({}); // rien à envoyer, et on ne dit pas pourquoi
      const jeton = nouveauJeton();
      // Un seul lien valable à la fois : en demander un nouveau annule le précédent.
      this.sql.exec(`DELETE FROM reinits WHERE email = ?`, d.email);
      this.sql.exec(`INSERT INTO reinits VALUES (?, ?, ?)`, sha256(jeton), d.email, t + DUREE_LIEN);
      return rep({ jeton });
    }

    // ---- Le lien est-il encore bon ? (pour afficher la page, sans le consommer) ----
    if (action === 'lien') {
      const r = this.sql.exec(`SELECT expire FROM reinits WHERE jeton = ?`, sha256(String(d.jeton || ''))).toArray()[0];
      return rep({ valide: !!r && r.expire >= t });
    }

    // ---- Nouveau mot de passe choisi depuis le lien ----
    if (action === 'reinitialiser') {
      const cle = sha256(String(d.jeton || ''));
      const r = this.sql.exec(`SELECT email, expire FROM reinits WHERE jeton = ?`, cle).toArray()[0];
      // Le lien est effacé AVANT tout le reste : il ne peut donc servir qu'une fois.
      this.sql.exec(`DELETE FROM reinits WHERE jeton = ?`, cle);
      if (!r || r.expire < t) return rep({ erreur: 'lien' }, 410);
      this.sql.exec(`UPDATE comptes SET empreinte = ? WHERE email = ?`, await hacher(d.motDePasse), r.email);
      // Par sécurité, tous les appareils sont déconnectés : il faudra le nouveau mot de passe.
      this.sql.exec(`DELETE FROM sessions WHERE email = ?`, r.email);
      this.sql.exec(`DELETE FROM limites WHERE cle = ?`, `connexion:${r.email}`);
      return rep({ ok: true, email: r.email });
    }

    // =====================================================================
    // 1.11.0 — Famille : rôles, foyers, invitations, contextes
    // (le Worker a déjà vérifié QUI demande ; ici on revérifie les liens de parenté)
    // =====================================================================

    // ---- Les enfants d'un parent (même foyer) ----
    if (action === 'enfants') {
      const p = this.membre(d.email);
      if (!p || p.role !== 'parent') return rep({ enfants: [] });
      const liste = this.sql.exec(`SELECT * FROM membres WHERE foyer = ? AND role = 'enfant' ORDER BY prenom`, p.foyer).toArray();
      return rep({ enfants: liste.map((e) => ({ email: e.email, prenom: e.prenom, classe: e.classe })) });
    }

    // ---- Un parent veut regarder son enfant : est-ce bien le sien ? ----
    if (action === 'enfant') {
      const e = this.enfantDe(d.parent, d.enfant);
      return e ? rep({ ...fiche(e), coffre: e.coffre }) : rep({ erreur: 'Ce compte n\'est pas celui d\'un de tes enfants.' }, 403);
    }

    // ---- Lire les contextes ----
    // Un enfant ne reçoit QUE le sien. Un parent reçoit les deux pour son enfant.
    if (action === 'contexte-lire') {
      if (d.enfant) {
        const e = this.enfantDe(d.email, d.enfant);
        if (!e) return rep({ erreur: 'Ce compte n\'est pas celui d\'un de tes enfants.' }, 403);
        return rep({ prenom: e.prenom, classe: e.classe, enfant: e.ctx_enfant, parent: e.ctx_parent });
      }
      const m = this.membre(d.email);
      return rep({ prenom: m.prenom, classe: m.classe, enfant: m.ctx_enfant });
    }

    // ---- Écrire un contexte (et, pour un parent, la classe de son enfant) ----
    if (action === 'contexte-ecrire') {
      const texte = String(d.texte ?? '').slice(0, CONTEXTE_MAX);
      if (d.enfant) {
        if (!this.enfantDe(d.email, d.enfant)) return rep({ erreur: 'Ce compte n\'est pas celui d\'un de tes enfants.' }, 403);
        if (d.texte !== undefined) this.sql.exec(`UPDATE membres SET ctx_parent = ? WHERE email = ?`, texte, d.enfant);
        if (CLASSES.includes(d.classe)) this.sql.exec(`UPDATE membres SET classe = ? WHERE email = ?`, d.classe, d.enfant);
      } else if (d.texte !== undefined) {
        this.sql.exec(`UPDATE membres SET ctx_enfant = ? WHERE email = ?`, texte, d.email);
      }
      return rep({ ok: true });
    }

    // ---- Écran « Famille » (administrateur) : tout le monde, foyer par foyer ----
    if (action === 'famille') {
      this.sql.exec(`DELETE FROM foyers WHERE id NOT IN (SELECT foyer FROM membres)`); // foyers vidés
      const foyers = this.sql.exec(`SELECT * FROM foyers ORDER BY nom`).toArray();
      const membres = this.sql.exec(`SELECT m.*, (SELECT 1 FROM comptes c WHERE c.email = m.email) AS compte FROM membres m ORDER BY role DESC, prenom`).toArray();
      return rep({
        foyers: foyers.map((f) => ({
          ...f,
          membres: membres.filter((m) => m.foyer === f.id).map((m) => ({ ...fiche(m), coffre: m.coffre, compteCree: !!m.compte })),
        })),
      });
    }

    // ---- Inviter quelqu'un, ou modifier sa fiche ----
    if (action === 'membre-ecrire') {
      const role = d.role === 'parent' ? 'parent' : 'enfant';
      const prenom = String(d.prenom || '').trim().slice(0, 40);
      const classe = CLASSES.includes(d.classe) ? d.classe : '';
      const plafond = d.plafond === null || d.plafond === undefined || d.plafond === '' ? null : Math.max(0, Number(d.plafond) || 0);
      // Le foyer : un foyer existant, ou un nouveau dont on donne le nom.
      let foyer = String(d.foyer || '');
      const nouveauFoyer = String(d.nouveauFoyer || '').trim().slice(0, 40);
      if (nouveauFoyer) {
        foyer = `f-${randomBytes(6).toString('hex')}`;
        this.sql.exec(`INSERT INTO foyers VALUES (?, ?)`, foyer, nouveauFoyer);
      } else if (!this.sql.exec(`SELECT 1 FROM foyers WHERE id = ?`, foyer).toArray().length) {
        return rep({ erreur: 'Choisis un foyer.' }, 400);
      }
      const deja = this.membre(d.email);
      if (deja) {
        // L'administrateur reste parent (sinon plus personne ne pourrait gérer la famille).
        this.sql.exec(`UPDATE membres SET role = ?, foyer = ?, prenom = ?, classe = ?, plafond = ? WHERE email = ?`,
          deja.admin ? 'parent' : role, foyer, prenom || deja.prenom, classe, plafond, d.email);
        return rep({ ok: true, nouveau: false });
      }
      // Nouveau venu : son coffre porte un nom tiré de son adresse (s'il revient un jour
      // après avoir été retiré, il retrouvera donc ses conversations).
      this.sql.exec(`INSERT INTO membres (email, role, foyer, coffre, prenom, classe, plafond, ajoute) VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        d.email, role, foyer, coffreDe(d.email), prenom || d.email.split(/[@._+-]/)[0], classe, plafond, t);
      return rep({ ok: true, nouveau: true, mail: this.mailPermis(d.email) });
    }

    // ---- Retirer quelqu'un : plus d'accès, sessions fermées (ses données restent au coffre) ----
    if (action === 'membre-supprimer') {
      const m = this.membre(d.email);
      if (!m) return rep({ ok: true });
      if (m.admin) return rep({ erreur: 'Le compte administrateur ne peut pas être retiré.' }, 400);
      this.sql.exec(`DELETE FROM membres WHERE email = ?`, d.email);
      this.sql.exec(`DELETE FROM sessions WHERE email = ?`, d.email);
      this.sql.exec(`DELETE FROM attentes WHERE email = ?`, d.email);
      this.sql.exec(`DELETE FROM reinits WHERE email = ?`, d.email);
      return rep({ ok: true });
    }

    return rep({ erreur: 'action inconnue' }, 404);
  }
}
