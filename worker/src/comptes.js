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
 * - limites   : compteurs anti-abus (essais de mot de passe, nombre de mails envoyés).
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

export class Comptes {
  constructor(state) {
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
    `);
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
      return rep({ email: s.email });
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
      if (!c || !ok) {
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
      if (!existe || !this.mailPermis(d.email)) return rep({}); // rien à envoyer, et on ne dit pas pourquoi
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

    return rep({ erreur: 'action inconnue' }, 404);
  }
}
