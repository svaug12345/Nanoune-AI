// NanounAI — serveur : appelle Claude, garde les cours, les conversations et les logs.
import "dotenv/config";
import express from "express";
import Anthropic from "@anthropic-ai/sdk";
import fs from "node:fs/promises";
import { existsSync, mkdirSync } from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const DATA = path.join(here, "data");
const DIR_COURS = path.join(DATA, "cours");
const DIR_CONV = path.join(DATA, "conversations");
const DIR_LOGS = path.join(here, "logs");
for (const d of [DIR_COURS, DIR_CONV, DIR_LOGS]) mkdirSync(d, { recursive: true });

const PORT = Number(process.env.PORT || 3000);
const MODEL = process.env.CLAUDE_MODEL || "claude-opus-5-5";
const APP_PASSWORD = process.env.APP_PASSWORD || "";
const PRENOM = process.env.PRENOM || "Nanon";
const PROFIL = process.env.PROFIL || "";

if (!process.env.ANTHROPIC_API_KEY) {
  console.warn("⚠️  ANTHROPIC_API_KEY absente : copie .env.example en .env et mets ta clé.");
}
const client = new Anthropic();

// Filet de sécurité : si le modèle refuse une demande, l'API relance sur un autre modèle.
const BETAS = ["server-side-fallback-2026-07-01"];

// ---------- utilitaires ----------
const newId = () => new Date().toISOString().slice(0, 10) + "_" + crypto.randomBytes(4).toString("hex");
const safeId = (id) => (/^[\w-]+$/.test(id || "") ? id : null);
const readJson = async (f) => JSON.parse(await fs.readFile(f, "utf8"));
const writeJson = (f, o) => fs.writeFile(f, JSON.stringify(o, null, 2), "utf8");

function dataUrlToBlock(dataUrl) {
  const m = /^data:(image\/(?:jpeg|png|webp|gif));base64,(.+)$/.exec(dataUrl || "");
  if (!m) throw new Error("Image invalide");
  return { type: "image", source: { type: "base64", media_type: m[1], data: m[2] } };
}

function textOf(content) {
  if (typeof content === "string") return content;
  return content
    .map((b) => (b.type === "text" ? b.text : b.type === "image" ? "[photo]" : ""))
    .filter(Boolean)
    .join("\n");
}

// Log lisible : un fichier Markdown par jour + un JSONL (une ligne par échange).
async function logExchange({ conv, userText, nbPhotos, reply, usage, voix }) {
  const now = new Date();
  const heure = now.toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
  const md =
    `\n### ${heure} — ${conv.titre}${voix ? " 🎙️" : ""}\n` +
    `**${PRENOM}** : ${userText || ""}${nbPhotos ? ` _(+${nbPhotos} photo${nbPhotos > 1 ? "s" : ""})_` : ""}\n\n` +
    `**Prof IA** : ${reply}\n`;
  const jour = now.toISOString().slice(0, 10);
  await fs.appendFile(path.join(DIR_LOGS, `${jour}.md`), md, "utf8");
  await fs.appendFile(
    path.join(DIR_LOGS, "echanges.jsonl"),
    JSON.stringify({ date: now.toISOString(), conversation: conv.id, voix, question: userText, photos: nbPhotos, reponse: reply, usage }) + "\n",
    "utf8"
  );
}

// ---------- prompt ----------
function systemPrompt(cours) {
  const base = `Tu es le prof particulier de ${PRENOM}, bienveillant, patient et motivant. Tu l'aides à comprendre ses cours et à les réviser.
${PROFIL ? `À propos de ${PRENOM} : ${PROFIL}\n` : ""}
Ta façon de faire :
- Tu réponds en français, avec des mots simples et adaptés à son niveau.
- Tu expliques pas à pas, avec des exemples concrets ; tu vérifies qu'elle a compris par une petite question quand c'est utile.
- Pour un exercice ou un devoir, tu la guides vers la solution (indices, étapes) plutôt que de tout faire à sa place, sauf si elle demande explicitement la correction pour vérifier son travail.
- Quand tu l'interroges (quiz, interrogation orale), tu poses UNE question à la fois, tu attends sa réponse, tu corriges avec gentillesse, puis tu passes à la suivante. À la fin, tu fais un petit bilan (points forts, points à revoir).
- Si une photo est floue ou illisible, dis-le et demande-en une autre.
- Si tu n'es pas sûr d'une information, dis-le honnêtement.
- Mise en forme : Markdown léger (titres courts, listes, **gras**), formules en texte simple.`;
  const blocks = [{ type: "text", text: base }];
  if (cours.length) {
    const txt = cours
      .map((c) => `<cours titre="${c.titre}" matiere="${c.matiere}">\n${c.transcription}\n</cours>`)
      .join("\n\n");
    blocks.push({
      type: "text",
      text: `Voici les cours de ${PRENOM} sur lesquels porte cette conversation. Appuie-toi dessus en priorité :\n\n${txt}`,
    });
  }
  return blocks;
}

const CONSIGNE_VOIX =
  "La conversation passe maintenant en mode vocal : tes réponses seront lues à voix haute. Réponds comme à l'oral : phrases courtes et naturelles, pas de Markdown, pas de listes à puces, pas de symboles, pas d'émojis. Reste bref (quelques phrases), puis laisse-la parler.";
const CONSIGNE_TEXTE = "La conversation repasse en mode écrit : tu peux de nouveau utiliser la mise en forme Markdown.";

// ---------- app ----------
const app = express();
app.use(express.json({ limit: "60mb" }));
app.use(express.static(path.join(here, "public")));

app.use("/api", (req, res, next) => {
  if (!APP_PASSWORD || req.get("x-app-password") === APP_PASSWORD) return next();
  res.status(401).json({ error: "Mot de passe incorrect" });
});

app.get("/api/config", (req, res) => res.json({ prenom: PRENOM }));

// ----- cours -----
async function listCours() {
  const files = (await fs.readdir(DIR_COURS)).filter((f) => f.endsWith(".json"));
  const all = await Promise.all(files.map((f) => readJson(path.join(DIR_COURS, f))));
  return all.sort((a, b) => b.date.localeCompare(a.date));
}

app.get("/api/cours", async (req, res) => {
  res.json((await listCours()).map(({ transcription, ...c }) => c));
});

app.get("/api/cours/:id", async (req, res) => {
  const id = safeId(req.params.id);
  const f = path.join(DIR_COURS, `${id}.json`);
  if (!id || !existsSync(f)) return res.status(404).json({ error: "Cours introuvable" });
  res.json(await readJson(f));
});

app.get("/api/cours/:id/photo/:n", (req, res) => {
  const id = safeId(req.params.id);
  const n = Number(req.params.n);
  if (!id || !Number.isInteger(n)) return res.sendStatus(404);
  res.sendFile(path.join(DIR_COURS, `${id}_${n}.jpg`), (err) => err && res.sendStatus(404));
});

const COURS_SCHEMA = {
  type: "object",
  properties: {
    titre: { type: "string", description: "Titre court du cours" },
    matiere: { type: "string", description: "Matière (Maths, Français, Histoire-Géo, SVT, Anglais...)" },
    transcription: {
      type: "string",
      description: "Transcription fidèle et complète du cours en Markdown, dans l'ordre des photos. Schémas décrits entre crochets.",
    },
    resume: { type: "string", description: "Résumé en 2-3 phrases de ce qu'il faut retenir" },
  },
  required: ["titre", "matiere", "transcription", "resume"],
  additionalProperties: false,
};

app.post("/api/cours", async (req, res) => {
  try {
    const images = req.body.images || [];
    if (!images.length) return res.status(400).json({ error: "Aucune photo" });
    const precision = (req.body.note || "").trim();
    const response = await client.beta.messages.create({
      model: MODEL,
      max_tokens: 16000,
      betas: BETAS,
      fallbacks: "default",
      output_config: { effort: "medium", format: { type: "json_schema", schema: COURS_SCHEMA } },
      messages: [
        {
          role: "user",
          content: [
            ...images.map(dataUrlToBlock),
            {
              type: "text",
              text:
                `Ces photos sont des pages de cours de ${PRENOM} (manuscrites ou imprimées). ` +
                `Recopie fidèlement tout le contenu, sans rien inventer ; si un passage est illisible, écris [illisible].` +
                (precision ? `\nPrécision de ${PRENOM} : ${precision}` : ""),
            },
          ],
        },
      ],
    });
    if (response.stop_reason === "refusal") throw new Error("Claude n'a pas pu lire ces photos.");
    const txt = response.content.find((b) => b.type === "text")?.text;
    const parsed = JSON.parse(txt);
    const id = newId();
    const cours = { id, date: new Date().toISOString(), nbPhotos: images.length, ...parsed };
    await writeJson(path.join(DIR_COURS, `${id}.json`), cours);
    await Promise.all(
      images.map((d, i) => fs.writeFile(path.join(DIR_COURS, `${id}_${i}.jpg`), Buffer.from(d.split(",")[1], "base64")))
    );
    await fs.appendFile(
      path.join(DIR_LOGS, `${cours.date.slice(0, 10)}.md`),
      `\n### 📸 Nouveau cours enregistré : ${cours.titre} (${cours.matiere}, ${images.length} photo(s))\n`,
      "utf8"
    );
    res.json(cours);
  } catch (e) {
    console.error(e);
    res.status(500).json({ error: messageErreur(e) });
  }
});

app.delete("/api/cours/:id", async (req, res) => {
  const id = safeId(req.params.id);
  if (!id) return res.sendStatus(400);
  for (const f of await fs.readdir(DIR_COURS)) {
    if (f === `${id}.json` || f.startsWith(`${id}_`)) await fs.unlink(path.join(DIR_COURS, f));
  }
  res.json({ ok: true });
});

// ----- conversations -----
app.get("/api/conversations", async (req, res) => {
  const files = (await fs.readdir(DIR_CONV)).filter((f) => f.endsWith(".json"));
  const all = await Promise.all(files.map((f) => readJson(path.join(DIR_CONV, f))));
  res.json(
    all
      .map((c) => ({ id: c.id, titre: c.titre, date: c.maj || c.date, nb: c.messages.filter((m) => m.role === "user").length }))
      .sort((a, b) => b.date.localeCompare(a.date))
  );
});

app.get("/api/conversations/:id", async (req, res) => {
  const id = safeId(req.params.id);
  const f = path.join(DIR_CONV, `${id}.json`);
  if (!id || !existsSync(f)) return res.status(404).json({ error: "Conversation introuvable" });
  const c = await readJson(f);
  // Version allégée pour l'affichage (sans les images en base64).
  res.json({
    id: c.id,
    titre: c.titre,
    coursIds: c.coursIds,
    messages: c.messages
      .filter((m) => m.role === "user" || m.role === "assistant")
      .map((m) => ({
        role: m.role,
        text: m.role === "user" ? textOf(m.content) : m.content.filter((b) => b.type === "text").map((b) => b.text).join(""),
      })),
  });
});

// ----- chat (réponse en streaming, format SSE) -----
app.post("/api/chat", async (req, res) => {
  res.writeHead(200, { "Content-Type": "text/event-stream", "Cache-Control": "no-cache", Connection: "keep-alive" });
  const send = (obj) => res.write(`data: ${JSON.stringify(obj)}\n\n`);

  try {
    const { text = "", images = [], coursIds = [], voix = false } = req.body;
    let conv;
    const id = safeId(req.body.conversationId);
    const convFile = (cid) => path.join(DIR_CONV, `${cid}.json`);
    if (id && existsSync(convFile(id))) {
      conv = await readJson(convFile(id));
    } else {
      conv = {
        id: newId(),
        date: new Date().toISOString(),
        titre: (text || "Photo").replace(/\s+/g, " ").slice(0, 60),
        coursIds: coursIds.filter(safeId),
        voix: false,
        messages: [],
      };
    }

    const cours = [];
    for (const cid of conv.coursIds) {
      if (existsSync(path.join(DIR_COURS, `${cid}.json`))) cours.push(await readJson(path.join(DIR_COURS, `${cid}.json`)));
    }

    const userContent = [...images.map(dataUrlToBlock)];
    if (text.trim()) userContent.push({ type: "text", text: text.trim() });
    if (!userContent.length) throw new Error("Message vide");
    conv.messages.push({ role: "user", content: userContent });
    // Changement de mode (voix <-> texte) : consigne ajoutée à la suite, l'historique n'est jamais réécrit.
    if (!!voix !== !!conv.voix) {
      conv.messages.push({ role: "system", content: voix ? CONSIGNE_VOIX : CONSIGNE_TEXTE });
      conv.voix = !!voix;
    }
    send({ type: "start", conversationId: conv.id });

    const stream = client.beta.messages.stream({
      model: MODEL,
      max_tokens: 64000,
      betas: BETAS,
      fallbacks: "default",
      cache_control: { type: "ephemeral" },
      output_config: { effort: voix ? "low" : "medium" },
      system: systemPrompt(cours),
      messages: conv.messages,
    });
    stream.on("text", (delta) => send({ type: "delta", text: delta }));
    res.on("close", () => !res.writableEnded && stream.abort());

    const final = await stream.finalMessage();
    if (final.stop_reason === "refusal") {
      send({ type: "delta", text: "\n\n_Je ne peux pas répondre à ça, désolé. Essaie de reformuler ta question._" });
    }
    conv.messages.push({ role: "assistant", content: final.content });
    conv.maj = new Date().toISOString();
    await writeJson(convFile(conv.id), conv);

    const reply = final.content.filter((b) => b.type === "text").map((b) => b.text).join("");
    await logExchange({ conv, userText: text.trim(), nbPhotos: images.length, reply, usage: final.usage, voix });
    send({ type: "done", conversationId: conv.id });
  } catch (e) {
    console.error(e);
    send({ type: "error", error: messageErreur(e) });
  }
  res.end();
});

function messageErreur(e) {
  if (!process.env.ANTHROPIC_API_KEY) return "Clé API Claude manquante : ajoute ANTHROPIC_API_KEY dans le fichier .env puis relance.";
  if (e instanceof Anthropic.AuthenticationError) return "Clé API Claude invalide (vérifie le fichier .env).";
  if (e instanceof Anthropic.RateLimitError) return "Trop de demandes d'un coup, réessaie dans une minute.";
  if (e instanceof Anthropic.BadRequestError) return "Requête refusée par Claude : " + e.message;
  if (e instanceof Anthropic.APIConnectionError) return "Impossible de joindre Claude (connexion internet ?).";
  if (e instanceof Anthropic.APIError) return "Erreur du service Claude (" + (e.status ?? "?") + "), réessaie.";
  return e?.message || "Erreur inconnue";
}

app.listen(PORT, () => {
  console.log(`\n📚 NanounAI est prêt : http://localhost:${PORT}`);
  console.log(`   Modèle : ${MODEL} — logs dans ${DIR_LOGS}\n`);
});
