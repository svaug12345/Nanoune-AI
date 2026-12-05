// NanounAI — interface (aucune dépendance externe)
"use strict";

const $ = (s) => document.querySelector(s);
const state = {
  convId: null,
  coursIds: [],
  pending: [], // images (dataURL) à envoyer avec le prochain message
  coursPending: [], // photos d'un cours à analyser
  coursCache: [],
  busy: false,
};

// ---------------- API ----------------
const pass = () => localStorage.getItem("nanoun-pass") || "";
async function api(url, opts = {}) {
  const res = await fetch(url, {
    ...opts,
    headers: { "Content-Type": "application/json", "x-app-password": pass(), ...(opts.headers || {}) },
  });
  if (res.status === 401) {
    showLogin();
    throw new Error("Mot de passe requis");
  }
  if (!res.ok) throw new Error((await res.json().catch(() => ({}))).error || "Erreur " + res.status);
  return res;
}
const getJson = async (url) => (await api(url)).json();

function showLogin() {
  $("#login").classList.remove("hidden");
  $("#login-pass").focus();
}
$("#login-form").addEventListener("submit", (e) => {
  e.preventDefault();
  localStorage.setItem("nanoun-pass", $("#login-pass").value);
  $("#login").classList.add("hidden");
  init();
});

function toast(msg, ms = 3000) {
  const t = $("#toast");
  t.textContent = msg;
  t.classList.remove("hidden");
  clearTimeout(toast.t);
  toast.t = setTimeout(() => t.classList.add("hidden"), ms);
}

// ---------------- Markdown minimal ----------------
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
function inline(s) {
  return s
    .replace(/`([^`]+)`/g, "<code>$1</code>")
    .replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
    .replace(/(^|[^*])\*([^*\n]+)\*/g, "$1<i>$2</i>")
    .replace(/(^|\W)_([^_\n]+)_(?=\W|$)/g, "$1<i>$2</i>");
}
function md(src) {
  const lines = esc(src || "").split("\n");
  let html = "", list = null, code = false;
  const close = () => { if (list) { html += `</${list}>`; list = null; } };
  for (const line of lines) {
    if (line.trim().startsWith("```")) { close(); html += code ? "</pre>" : "<pre>"; code = !code; continue; }
    if (code) { html += line + "\n"; continue; }
    let m;
    if ((m = /^(#{1,4})\s+(.*)/.exec(line))) { close(); html += `<h3>${inline(m[2])}</h3>`; }
    else if ((m = /^\s*[-*•]\s+(.*)/.exec(line))) { if (list !== "ul") { close(); html += "<ul>"; list = "ul"; } html += `<li>${inline(m[1])}</li>`; }
    else if ((m = /^\s*\d+[.)]\s+(.*)/.exec(line))) { if (list !== "ol") { close(); html += "<ol>"; list = "ol"; } html += `<li>${inline(m[1])}</li>`; }
    else if ((m = /^&gt;\s?(.*)/.exec(line))) { close(); html += `<blockquote>${inline(m[1])}</blockquote>`; }
    else if (/^\s*(---|\*\*\*)\s*$/.test(line)) { close(); html += "<hr>"; }
    else if (!line.trim()) { close(); }
    else { close(); html += `<p>${inline(line)}</p>`; }
  }
  close();
  if (code) html += "</pre>";
  return html;
}
const plain = (s) =>
  s.replace(/```[\s\S]*?```/g, " ").replace(/[#*_`>|~]/g, "").replace(/^\s*[-•]\s+/gm, "").replace(/\[(.*?)\]\(.*?\)/g, "$1")
   .replace(/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/gu, "");

// ---------------- Navigation ----------------
function goto(name) {
  document.querySelectorAll(".view").forEach((v) => v.classList.toggle("active", v.id === "view-" + name));
  document.querySelectorAll(".tabbar button").forEach((b) => b.classList.toggle("active", b.dataset.goto === name));
  if (name === "cours") renderCours();
  if (name === "reviser") renderReviser();
  if (name === "historique") renderHistorique();
}
document.querySelectorAll("[data-goto]").forEach((b) => b.addEventListener("click", () => goto(b.dataset.goto)));

// ---------------- Photos (redimensionnées dans le téléphone avant envoi) ----------------
function resizeImage(file, max = 2000) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => {
      const r = Math.min(1, max / Math.max(img.width, img.height));
      const c = document.createElement("canvas");
      c.width = Math.round(img.width * r);
      c.height = Math.round(img.height * r);
      c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
      URL.revokeObjectURL(img.src);
      resolve(c.toDataURL("image/jpeg", 0.85));
    };
    img.onerror = () => reject(new Error("Photo illisible"));
    img.src = URL.createObjectURL(file);
  });
}
async function addFiles(input, target, render) {
  for (const f of input.files) {
    try { target.push(await resizeImage(f)); } catch (e) { toast(e.message); }
  }
  input.value = "";
  render();
}
function thumbs(container, list, render) {
  container.innerHTML = "";
  list.forEach((src, i) => {
    const d = document.createElement("div");
    d.className = "thumb";
    d.innerHTML = `<img src="${src}" alt=""><button type="button" aria-label="Retirer">✕</button>`;
    d.querySelector("button").onclick = () => { list.splice(i, 1); render(); };
    container.appendChild(d);
  });
}

// ---------------- Chat ----------------
const msgs = $("#messages");
const input = $("#input");

function renderPending() {
  thumbs($("#pending"), state.pending, renderPending);
  $("#pending").classList.toggle("hidden", !state.pending.length);
}
$("#chat-photo").onchange = (e) => addFiles(e.target, state.pending, renderPending);
$("#chat-gallery").onchange = (e) => addFiles(e.target, state.pending, renderPending);

input.addEventListener("input", () => {
  input.style.height = "auto";
  input.style.height = Math.min(input.scrollHeight, 140) + "px";
});
input.addEventListener("keydown", (e) => {
  if (e.key === "Enter" && !e.shiftKey && window.matchMedia("(pointer:fine)").matches) {
    e.preventDefault();
    $("#composer").requestSubmit();
  }
});

function clearWelcome() { msgs.querySelector(".welcome")?.remove(); }
function scrollDown() { msgs.scrollTop = msgs.scrollHeight; }

function addMsg(role, text, images = []) {
  clearWelcome();
  const d = document.createElement("div");
  d.className = "msg " + role;
  if (role === "user") {
    images.forEach((src) => { const i = document.createElement("img"); i.src = src; d.appendChild(i); });
    if (text) d.appendChild(document.createTextNode(text));
  } else if (role === "ai") {
    d.classList.add("md");
    d.innerHTML = text ? md(text) : '<span class="typing"></span>';
  } else d.textContent = text;
  msgs.appendChild(d);
  scrollDown();
  return d;
}
function addSpeakButton(el, text) {
  const b = document.createElement("button");
  b.className = "speak";
  b.title = "Lire à voix haute";
  b.textContent = "🔊";
  b.onclick = () => { speechSynthesis.cancel(); speakQueue([plain(text)]); };
  el.appendChild(b);
}

function setContext(coursIds) {
  state.coursIds = coursIds;
  const bar = $("#context-bar");
  const names = coursIds.map((id) => state.coursCache.find((c) => c.id === id)).filter(Boolean);
  bar.innerHTML = names.length ? "📖 " + names.map((c) => `<span class="chip">${esc(c.titre)}</span>`).join("") : "";
  bar.classList.toggle("hidden", !names.length);
}

function newConversation(coursIds = []) {
  stopVoice();
  state.convId = null;
  setContext(coursIds);
  msgs.innerHTML = `<div class="welcome"><div class="big">${coursIds.length ? "📖" : "👋"}</div><p>${
    coursIds.length ? "C'est parti ! Pose-moi tes questions sur ce cours." : "Nouvelle conversation. Pose-moi ta question !"
  }</p></div>`;
}
$("#btn-new").onclick = () => newConversation();

/**
 * Envoie un message et lit la réponse en streaming.
 * onDelta(texte) est appelé au fil de l'eau (utilisé par le mode vocal).
 */
async function send(text, { images = [], voix = false, onDelta } = {}) {
  if (state.busy) return null;
  state.busy = true;
  $("#btn-send").disabled = true;
  addMsg("user", text, images);
  const bubble = addMsg("ai", "");
  let full = "";
  const ctrl = new AbortController();
  state.abort = ctrl;
  try {
    const res = await api("/api/chat", {
      method: "POST",
      signal: ctrl.signal,
      body: JSON.stringify({ conversationId: state.convId, text, images, coursIds: state.coursIds, voix }),
    });
    const reader = res.body.getReader();
    const dec = new TextDecoder();
    let buf = "";
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      buf += dec.decode(value, { stream: true });
      let i;
      while ((i = buf.indexOf("\n\n")) >= 0) {
        const line = buf.slice(0, i).replace(/^data: /, "");
        buf = buf.slice(i + 2);
        if (!line.trim()) continue;
        const ev = JSON.parse(line);
        if (ev.type === "start" || ev.type === "done") state.convId = ev.conversationId;
        else if (ev.type === "delta") {
          full += ev.text;
          bubble.innerHTML = md(full);
          scrollDown();
          onDelta?.(ev.text);
        } else if (ev.type === "error") throw new Error(ev.error);
      }
    }
    if (full) addSpeakButton(bubble, full);
    return full;
  } catch (e) {
    if (e.name === "AbortError") { if (!full) bubble.remove(); return null; }
    if (!full) bubble.remove();
    addMsg("err", "⚠️ " + e.message);
    return null;
  } finally {
    state.busy = false;
    state.abort = null;
    $("#btn-send").disabled = false;
  }
}

$("#composer").addEventListener("submit", (e) => {
  e.preventDefault();
  const text = input.value.trim();
  if (!text && !state.pending.length) return;
  const images = state.pending.splice(0);
  renderPending();
  input.value = "";
  input.style.height = "auto";
  send(text, { images });
});

// ---------------- Reconnaissance vocale (dictée) ----------------
const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
function makeRecognizer() {
  if (!SR) return null;
  const r = new SR();
  r.lang = "fr-FR";
  r.interimResults = true;
  r.continuous = false;
  r.maxAlternatives = 1;
  return r;
}
let dictation = null;
$("#btn-dictate").onclick = () => {
  if (!SR) return toast("La dictée n'est pas disponible sur ce navigateur (essaie Chrome ou Safari).");
  if (dictation) { dictation.stop(); return; }
  const base = input.value ? input.value.trim() + " " : "";
  dictation = makeRecognizer();
  dictation.onresult = (e) => {
    input.value = base + Array.from(e.results).map((r) => r[0].transcript).join("");
    input.dispatchEvent(new Event("input"));
  };
  dictation.onend = () => { dictation = null; $("#btn-dictate").classList.remove("rec"); };
  dictation.onerror = (e) => e.error === "not-allowed" && toast("Autorise le micro pour dicter.");
  $("#btn-dictate").classList.add("rec");
  dictation.start();
};

// ---------------- Synthèse vocale ----------------
let voice = null;
function pickVoice() {
  const vs = speechSynthesis.getVoices().filter((v) => v.lang?.toLowerCase().startsWith("fr"));
  const score = (v) =>
    (/natural|neural|premium|enhanced|google|amélie|audrey|denise|marie|thomas/i.test(v.name) ? 2 : 0) + (v.lang === "fr-FR" ? 1 : 0);
  voice = vs.sort((a, b) => score(b) - score(a))[0] || null;
}
if ("speechSynthesis" in window) { pickVoice(); speechSynthesis.onvoiceschanged = pickVoice; }

let speaking = 0;
function speakQueue(parts, onAllDone) {
  for (const p of parts) {
    const t = p.trim();
    if (!t) continue;
    const u = new SpeechSynthesisUtterance(t);
    u.lang = "fr-FR";
    if (voice) u.voice = voice;
    u.rate = 1.05;
    speaking++;
    u.onend = u.onerror = () => { speaking--; if (speaking <= 0) { speaking = 0; onAllDone?.(); } };
    speechSynthesis.speak(u);
  }
}

// ---------------- Mode vocal (conversation à voix haute) ----------------
const V = { on: false, rec: null, phase: "idle", streamDone: false, buffer: "" };
const orb = $("#voice-orb");
function setPhase(p) {
  V.phase = p;
  orb.className = "orb " + p;
  $("#voice-status").textContent = { listening: "Je t'écoute…", thinking: "Je réfléchis…", speaking: "Je parle…", idle: "En pause" }[p];
  $("#voice-hint").textContent =
    p === "speaking" ? "Touche la bulle pour m'interrompre." : p === "idle" ? "Touche la bulle pour parler." : p === "listening" ? "Parle, je t'écoute." : "";
}

function startVoice(firstMessage) {
  if (!SR) return toast("Le mode vocal a besoin de Chrome (Android) ou Safari (iPhone).");
  V.on = true;
  $("#voice-overlay").classList.remove("hidden");
  $("#voice-you").textContent = "";
  $("#voice-ai").textContent = "";
  // Débloque la synthèse vocale sur iOS (doit partir d'un geste de l'utilisateur).
  speechSynthesis.cancel();
  speechSynthesis.speak(new SpeechSynthesisUtterance(""));
  if (firstMessage) voiceAsk(firstMessage);
  else listen();
}

function stopVoice() {
  if (!V.on) return;
  V.on = false;
  V.rec?.abort();
  V.rec = null;
  speechSynthesis.cancel();
  $("#voice-overlay").classList.add("hidden");
}

function listen() {
  if (!V.on) return;
  setPhase("listening");
  let finalText = "";
  const rec = makeRecognizer();
  V.rec = rec;
  rec.onresult = (e) => {
    const txt = Array.from(e.results).map((r) => r[0].transcript).join("");
    $("#voice-you").textContent = "« " + txt + " »";
    if (e.results[e.results.length - 1].isFinal) finalText = txt;
  };
  rec.onerror = (e) => {
    if (e.error === "not-allowed") { toast("Autorise le micro pour le mode vocal."); stopVoice(); }
  };
  rec.onend = () => {
    if (V.rec !== rec || !V.on) return;
    V.rec = null;
    if (finalText.trim()) voiceAsk(finalText.trim());
    else setPhase("idle"); // silence : on attend qu'elle touche la bulle
  };
  try { rec.start(); } catch { setPhase("idle"); }
}

async function voiceAsk(text) {
  setPhase("thinking");
  $("#voice-you").textContent = "« " + text + " »";
  $("#voice-ai").textContent = "";
  V.buffer = "";
  V.streamDone = false;
  let shown = "";
  const flushSentences = (force) => {
    // On lit phrase par phrase dès qu'elles arrivent, pour répondre vite.
    const re = /[^.!?…:\n]+[.!?…:\n]+["»)]?\s*/g;
    let m, last = 0, parts = [];
    while ((m = re.exec(V.buffer))) { parts.push(m[0]); last = re.lastIndex; }
    if (force) { parts.push(V.buffer.slice(last)); last = V.buffer.length; }
    V.buffer = V.buffer.slice(last);
    parts = parts.map(plain).filter((p) => p.trim());
    if (parts.length && V.on) {
      setPhase("speaking");
      speakQueue(parts, () => { if (V.streamDone && V.on && V.phase === "speaking") listen(); });
    }
  };
  const full = await send(text, {
    voix: true,
    onDelta: (d) => {
      if (!V.on) return;
      V.buffer += d;
      shown += d;
      $("#voice-ai").textContent = plain(shown);
      flushSentences(false);
    },
  });
  V.streamDone = true;
  if (!V.on) return;
  if (V.phase === "listening") return; // interrompue : on écoute déjà
  if (full === null) { setPhase("idle"); return; }
  flushSentences(true);
  if (!speaking && !speechSynthesis.speaking) listen();
}

orb.onclick = () => {
  if (V.phase === "speaking" || V.phase === "thinking") {
    state.abort?.abort();
    speechSynthesis.cancel();
    speaking = 0;
    listen();
  } else if (V.phase === "idle") listen();
  else if (V.phase === "listening") V.rec?.stop();
};
$("#voice-end").onclick = stopVoice;
$("#btn-voice").onclick = () => startVoice();

// ---------------- Mes cours ----------------
const MATIERE_EMOJI = { math: "📐", fran: "📖", hist: "🏛️", géo: "🌍", geo: "🌍", svt: "🌱", phys: "⚗️", chim: "⚗️", angl: "🇬🇧", espa: "🇪🇸", allem: "🇩🇪", tech: "⚙️", musi: "🎵", art: "🎨", philo: "💭", éco: "📊", eco: "📊", latin: "🏺", emc: "⚖️" };
const emoji = (m = "") => Object.entries(MATIERE_EMOJI).find(([k]) => m.toLowerCase().includes(k))?.[1] || "📘";

async function loadCours() {
  state.coursCache = await getJson("/api/cours");
  return state.coursCache;
}

function renderCoursPending() {
  thumbs($("#cours-pending"), state.coursPending, renderCoursPending);
  $("#btn-analyse").disabled = !state.coursPending.length;
  $("#btn-analyse").textContent = state.coursPending.length
    ? `Analyser le cours (${state.coursPending.length} photo${state.coursPending.length > 1 ? "s" : ""})`
    : "Analyser le cours";
}
$("#cours-photo").onchange = (e) => addFiles(e.target, state.coursPending, renderCoursPending);
$("#cours-gallery").onchange = (e) => addFiles(e.target, state.coursPending, renderCoursPending);

$("#btn-analyse").onclick = async () => {
  const btn = $("#btn-analyse");
  btn.disabled = true;
  $("#cours-status").textContent = "⏳ Je lis ton cours… (ça peut prendre une minute)";
  try {
    const c = await (await api("/api/cours", {
      method: "POST",
      body: JSON.stringify({ images: state.coursPending, note: $("#cours-note").value }),
    })).json();
    state.coursPending = [];
    $("#cours-note").value = "";
    renderCoursPending();
    $("#cours-status").textContent = "";
    toast(`✅ Cours « ${c.titre} » enregistré !`);
    await renderCours();
    openCours(c.id);
  } catch (e) {
    $("#cours-status").textContent = "⚠️ " + e.message;
    btn.disabled = false;
  }
};

function coursRow(c, { checkbox = false } = {}) {
  const d = document.createElement(checkbox ? "label" : "div");
  d.className = "card cours-item";
  d.innerHTML = `${checkbox ? `<input type="checkbox" value="${c.id}">` : ""}<div class="badge">${emoji(c.matiere)}</div>
    <div><div class="t">${esc(c.titre)}</div><div class="s">${esc(c.matiere)} · ${new Date(c.date).toLocaleDateString("fr-FR")} — ${esc(c.resume || "")}</div></div>`;
  return d;
}

async function renderCours() {
  const list = $("#cours-list");
  try { await loadCours(); } catch { return; }
  list.innerHTML = state.coursCache.length ? "" : '<div class="empty">Aucun cours pour l\'instant. Prends-en un en photo ! 📸</div>';
  state.coursCache.forEach((c) => {
    const row = coursRow(c);
    row.onclick = () => openCours(c.id);
    list.appendChild(row);
  });
}

const ACTIONS = [
  { key: "question", titre: "💬 Poser une question", sous: "Discuter de ce cours" },
  { key: "explique", titre: "🧑‍🏫 Explique-moi", sous: "Le cours en simple", prompt: "Explique-moi ce cours simplement, comme si je ne l'avais jamais vu, avec des exemples concrets. Termine par une petite question pour vérifier que j'ai compris." },
  { key: "fiche", titre: "📝 Fiche de révision", sous: "L'essentiel à retenir", prompt: "Fais-moi une fiche de révision claire de ce cours : l'essentiel à retenir, les définitions et les dates ou formules clés, et une astuce pour mémoriser si possible." },
  { key: "quiz", titre: "❓ Quiz", sous: "10 questions, une par une", prompt: "Fais-moi un quiz de 10 questions sur ce cours pour vérifier que je le connais. Pose UNE question à la fois (QCM ou réponse courte), attends ma réponse, corrige-moi, puis passe à la suivante. Fais un bilan à la fin." },
  { key: "flash", titre: "🃏 Flashcards", sous: "Notion → réponse", prompt: "Interroge-moi en mode flashcards sur ce cours : donne-moi une notion ou une question, j'essaie de répondre, puis tu me dis si c'est juste et tu me donnes la bonne réponse, et on passe à la suivante." },
  { key: "pieges", titre: "⚠️ Les pièges", sous: "Erreurs fréquentes", prompt: "Quelles sont les erreurs et confusions les plus fréquentes sur ce cours ? Explique-les-moi et donne-moi 3 petits exercices pour m'entraîner à les éviter." },
  { key: "oral", titre: "🎙️ Interroge-moi à l'oral", sous: "Révision à voix haute, comme avec un prof", oral: true, prompt: "Interroge-moi à l'oral sur ce cours : pose-moi une question à la fois, attends ma réponse, corrige-moi gentiment et passe à la suivante." },
];

function renderActions(container, getIds) {
  container.innerHTML = "";
  for (const a of ACTIONS) {
    const b = document.createElement("button");
    b.className = "action" + (a.oral ? " oral" : "");
    b.innerHTML = `<b>${a.titre}</b><span>${a.sous}</span>`;
    b.onclick = () => {
      const ids = getIds();
      if (!ids.length) return toast("Choisis d'abord au moins un cours.");
      runAction(a, ids);
    };
    container.appendChild(b);
  }
}

function runAction(a, ids) {
  newConversation(ids);
  goto("chat");
  const prompt = ids.length > 1 ? a.prompt?.replaceAll("ce cours", "ces cours") : a.prompt;
  if (a.oral) startVoice(prompt);
  else if (prompt) send(prompt);
  else input.focus();
}

async function openCours(id) {
  let c;
  try { c = await getJson("/api/cours/" + id); } catch (e) { return toast(e.message); }
  $("#detail-title").textContent = c.titre;
  renderActions($("#detail-actions"), () => [c.id]);
  $("#detail-photos").innerHTML = Array.from({ length: c.nbPhotos || 0 }, (_, i) =>
    `<a href="/api/cours/${c.id}/photo/${i}" target="_blank"><img loading="lazy" alt="page ${i + 1}" data-src="/api/cours/${c.id}/photo/${i}"></a>`).join("");
  // Les photos passent par l'API (mot de passe) : on les charge via fetch.
  $("#detail-photos").querySelectorAll("img").forEach(async (img) => {
    try { img.src = URL.createObjectURL(await (await api(img.dataset.src)).blob()); } catch {}
  });
  $("#detail-body").innerHTML = `<p class="muted">${esc(c.matiere)} · ${new Date(c.date).toLocaleDateString("fr-FR")}</p>
    <p><b>À retenir :</b> ${esc(c.resume || "")}</p><hr>${md(c.transcription)}`;
  $("#btn-delete-cours").onclick = async () => {
    if (!confirm(`Supprimer le cours « ${c.titre} » ?`)) return;
    await api("/api/cours/" + c.id, { method: "DELETE" });
    toast("Cours supprimé");
    goto("cours");
  };
  document.querySelectorAll(".view").forEach((v) => v.classList.toggle("active", v.id === "view-cours-detail"));
}

// ---------------- Réviser ----------------
async function renderReviser() {
  const list = $("#reviser-list");
  try { await loadCours(); } catch { return; }
  list.innerHTML = state.coursCache.length ? "" : '<div class="empty">Ajoute d\'abord un cours dans « Mes cours » 📸</div>';
  state.coursCache.forEach((c) => list.appendChild(coursRow(c, { checkbox: true })));
  renderActions($("#reviser-actions"), () => Array.from(list.querySelectorAll("input:checked")).map((i) => i.value));
}

// ---------------- Historique ----------------
async function renderHistorique() {
  const list = $("#historique-list");
  let convs;
  try { convs = await getJson("/api/conversations"); } catch { return; }
  list.innerHTML = convs.length ? "" : '<div class="empty">Pas encore de conversation.</div>';
  for (const c of convs) {
    const d = document.createElement("div");
    d.className = "card hist-item";
    d.innerHTML = `<div class="t">${esc(c.titre)}</div><div class="muted">${new Date(c.date).toLocaleString("fr-FR", { dateStyle: "medium", timeStyle: "short" })} · ${c.nb} message${c.nb > 1 ? "s" : ""}</div>`;
    d.onclick = () => openConversation(c.id);
    list.appendChild(d);
  }
}

async function openConversation(id) {
  let c;
  try { c = await getJson("/api/conversations/" + id); } catch (e) { return toast(e.message); }
  if (!state.coursCache.length) await loadCours().catch(() => {});
  state.convId = c.id;
  setContext(c.coursIds || []);
  msgs.innerHTML = "";
  for (const m of c.messages) {
    const el = addMsg(m.role === "user" ? "user" : "ai", m.text);
    if (m.role === "assistant") addSpeakButton(el, m.text);
  }
  goto("chat");
  scrollDown();
}

// ---------------- Démarrage ----------------
async function init() {
  try {
    const cfg = await getJson("/api/config");
    document.querySelectorAll(".prenom").forEach((e) => (e.textContent = cfg.prenom));
    document.title = cfg.prenom + "AI";
    await loadCours();
  } catch {}
}
init();
