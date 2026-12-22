// The owner's own address, on his own Cloudflare account. Three things come through it: saves from his iPhone's Share
// button, his phone app, and agents in the cloud. It passes messages between them and one Mac. It keeps no pictures and no
// answers, only who may knock, and the saves that wait until the Mac is awake. The Mac still decides everything itself.
import { DurableObject } from "cloudflare:workers";
import icon from "./icon.png";
import phoneIcon from "./phone-icon.png";
import gloock from "../Resources/Fonts/Gloock-Regular.ttf";
import phonePage from "./phone.html";
import thread from "./thread.glsl";

const day = 86_400_000, versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];
const known = { "chatgpt.com": "ChatGPT", "openai.com": "ChatGPT", "claude.ai": "Claude", "claude.com": "Claude", "grok.com": "Grok", "x.ai": "Grok", "google.com": "Gemini" };
const apps = { grokbot: "Grok Bot", grok: "Grok", claude: "Claude", chatgpt: "ChatGPT", cursor: "Cursor", vscode: "VS Code" };

export default {
  fetch(request, env) {
    const { pathname, origin } = new URL(request.url), sign = request.headers.get("authorization") ?? "", box = () => env.BOX.getByName("box").fetch(request);
    // Strangers are answered here, so they never wake the rest.
    if (pathname === "/save" && request.method === "POST") return /^Bearer [\w-]{43}$/.test(sign) ? box() : say(notYours, 401);
    if (pathname === "/mcp" && !/^Bearer xb_/.test(sign)) return stranger(origin);
    if (pathname.startsWith("/.well-known/")) return wellKnown(pathname, origin);
    const file = { "/icon.png": [icon, "image/png"], "/favicon.ico": [icon, "image/png"], "/phone-icon.png": [phoneIcon, "image/png"], "/gloock.ttf": [gloock, "font/ttf"] }[pathname];
    if (file) return new Response(file[0], { headers: { "content-type": file[1], "cache-control": "public, max-age=604800" } });
    if (pathname.startsWith("/phone") && request.method === "GET") return phone(new URL(request.url));
    if (["/phone", "/mac", "/mcp", "/register", "/authorize", "/authorize/wait", "/token"].includes(pathname)) return box();
    return pathname === "/" ? page("XBridge", "This address belongs to one person.") : say("Not here", 404);
  },
};

export class Box extends DurableObject {
  waiting = new Map(); // question to the Mac, or a letter → what to do with its answer
  joins = new Map(); // ticket → an app waiting for the owner's finger

  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS mail(id TEXT PRIMARY KEY, link TEXT, words TEXT, at INTEGER); CREATE TABLE IF NOT EXISTS notes(name TEXT PRIMARY KEY, value TEXT);
      CREATE TABLE IF NOT EXISTS apps(id TEXT PRIMARY KEY, back TEXT, made INTEGER, name TEXT);
      CREATE TABLE IF NOT EXISTS codes(hash TEXT PRIMARY KEY, app TEXT, back TEXT, challenge TEXT, link TEXT, until INTEGER);
      CREATE TABLE IF NOT EXISTS keys(hash TEXT PRIMARY KEY, kind TEXT, app TEXT, link TEXT, until INTEGER);`);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }
  row(q, ...a) { return this.sql.exec(q, ...a).toArray()[0]; }
  note(name) { const r = this.row("SELECT value FROM notes WHERE name = ?", name); try { return r && JSON.parse(r.value); } catch { return r.value; } } // the shortcut's fingerprint was once kept as plain text
  keep(name, value) { this.sql.exec("INSERT OR REPLACE INTO notes VALUES(?, ?)", name, JSON.stringify(value)); }

  async fetch(request) {
    const url = new URL(request.url);
    switch (`${request.method} ${url.pathname}`) {
      case "POST /save": return this.save(request);
      case "GET /mac": return this.macKnocks(request, url);
      case "POST /mcp": return this.mcp(request, url);
      case "POST /register": return this.register(request);
      case "GET /authorize": return this.authorize(url.searchParams, url);
      case "POST /authorize": return this.askOwner(request, url);
      case "POST /authorize/wait": return this.waitForOwner(request);
      case "POST /token": return this.token(request);
      case "POST /phone": return this.phone(request, url);
    }
    return new Response(null, { status: 405 });
  }

  // ---- The Mac. It calls out to here, and proves itself with a key that never leaves it.

  macKnocks(request, url) {
    if (request.headers.get("upgrade") !== "websocket") return new Response(null, { status: 426 });
    const strangers = this.ctx.getWebSockets().filter((w) => !w.deserializeAttachment()?.mac);
    strangers.filter((w) => (w.deserializeAttachment()?.at ?? 0) < Date.now() - 10_000).forEach((w) => w.close(4001, "Too slow"));
    if (strangers.length > 8) return new Response(null, { status: 429 });
    const [theirs, ours] = Object.values(new WebSocketPair()), nonce = secret();
    this.ctx.acceptWebSocket(ours);
    ours.serializeAttachment({ nonce, host: url.host, at: Date.now() });
    ours.send(JSON.stringify({ t: "prove", nonce }));
    return new Response(null, { status: 101, webSocket: theirs });
  }
  mac() { return this.ctx.getWebSockets().find((w) => w.readyState === WebSocket.OPEN && w.deserializeAttachment()?.mac); }

  async webSocketMessage(ws, text) {
    const who = ws.deserializeAttachment();
    let m; try { m = JSON.parse(text); } catch { return ws.close(4002, "Not understood"); }
    if (!who?.mac) {
      if (m?.t !== "mac" || !(await this.isTheMac(m.sign, `xbridge|${who?.host}|${who?.nonce}`))) return ws.close(4003, "Not this Mac");
      this.ctx.getWebSockets().filter((w) => w !== ws && w.deserializeAttachment()?.mac).forEach((w) => { w.serializeAttachment({}); w.close(4000, "Replaced"); });
      ws.serializeAttachment({ mac: true });
      if (/^[0-9a-f]{64}$/.test(m.phone ?? "")) this.keep("phone", m.phone); // the shortcut's secret word, as a fingerprint
      ws.send(JSON.stringify({ t: "welcome", agents: true }));
      for (const letter of this.sql.exec("SELECT * FROM mail ORDER BY at").toArray()) this.hand(letter);
      return;
    }
    if (m.t === "got") { this.sql.exec("DELETE FROM mail WHERE id = ?", String(m.id)); this.waiting.get(m.id)?.(String(m.say || "Saved.").slice(0, 300)); }
    if (m.t === "answer") this.waiting.get(m.id)?.(m);
    if (m.t === "menu") this.keep("menu", { version: m.version, guide: m.guide, tools: m.tools });
    if (m.t === "open") this.keep("open", m.until); // new apps may ask to connect until then
    if (m.t === "phones") this.keep("phones", { known: m.known, until: m.until }); // the owner's phones, and until when a new one may ask
    if (m.t === "links") // the Mac's own list is the one that counts
      for (const { link } of this.sql.exec("SELECT DISTINCT link FROM keys").toArray()) if (!m.links.includes(link)) this.sql.exec("DELETE FROM keys WHERE link = ?", link);
  }
  async isTheMac(sign, words) {
    try {
      const key = await crypto.subtle.importKey("raw", bytes(this.env.MAC_KEY), { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
      return await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, bytes(sign), new TextEncoder().encode(words));
    } catch { return false; }
  }
  webSocketClose(ws) { if (ws.deserializeAttachment()?.mac) [...this.waiting.values()].forEach((done) => done({ lost: true })); }
  webSocketError(ws) { this.webSocketClose(ws); }

  /** Asks the Mac something and waits. `gone` when it can't be reached, `late` when it takes too long. */
  askMac(message, seconds) {
    const mac = this.mac();
    if (!mac) return Promise.resolve({ gone: true });
    return new Promise((done) => {
      const id = crypto.randomUUID(), finish = (a) => { clearTimeout(clock); this.waiting.delete(id); done(a); };
      const clock = setTimeout(() => finish({ late: true }), seconds * 1000);
      this.waiting.set(id, finish);
      mac.send(JSON.stringify({ ...message, id }));
    });
  }

  // ---- Saves from the iPhone's Share button. They wait here until the Mac picks them up, then they're forgotten.

  async save(request) {
    const phone = this.note("phone"); if (!phone || (await hash(request.headers.get("authorization").slice(7))) !== phone) return say(notYours, 401);
    let m; try { m = JSON.parse(await small(request, 20_000)); } catch { return say("XBridge couldn't read that. Nothing was saved.", 400); }
    const link = String(m?.link ?? "").slice(0, 4000), words = String(m?.words ?? "").slice(0, 2000);
    if (!/(x|twitter)\.com\/\w+\/(status|article)\/\d+/i.test(link)) return say("That wasn't a post from X, so nothing was saved.");
    if (this.row("SELECT count(*) AS n FROM mail").n >= 1000) return say("1,000 posts are already waiting for your Mac. Open XBridge there first.", 507);
    const letter = { id: crypto.randomUUID(), link, words, at: Date.now() }; this.sql.exec("INSERT INTO mail VALUES(?, ?, ?, ?)", letter.id, link, words, letter.at);
    if (!this.mac()) return say(later);
    const heard = new Promise((done) => { this.waiting.set(letter.id, done); setTimeout(() => done(later), 6000); });
    this.hand(letter); const answer = await heard; this.waiting.delete(letter.id);
    return say(typeof answer === "string" ? answer : later);
  }
  hand(letter) { this.mac()?.send(JSON.stringify({ t: "save", ...letter })); }

  // ---- The owner's phone. The Mac checks every yes itself, so nothing here can say one.

  async phone(request, url) {
    if (request.headers.get("origin") !== url.origin) return json({ out: true }, 403);
    let m; try { m = JSON.parse(await small(request, 20_000)); } catch { return json({ out: true }, 400); }
    const { known = [], until = 0 } = this.note("phones") ?? {};
    if (typeof m?.code === "string" ? until < Date.now() : typeof m?.key !== "string" || !known.includes(await hash(m.key))) return json({ out: true }, 401);
    const a = await this.askMac({ t: "phone", say: m }, m.do === "join" ? 130 : 15);
    return json(a.result ?? { gone: true });
  }

  // ---- Agents that are in, speaking MCP.

  async mcp(request, url) {
    const key = request.headers.get("authorization").slice(7), me = this.row("SELECT link FROM keys WHERE hash = ? AND kind = 'use' AND until > ?", await hash(key), Date.now());
    if (!me) return stranger(url.origin);
    let m; try { m = JSON.parse(await small(request, 1_000_000)); } catch { return json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "That isn't a message XBridge can read." } }, 400); }
    const all = await Promise.all((Array.isArray(m) ? m : [m]).slice(0, 20).map((one) => this.one(one, me.link, url.origin))), answers = all.filter(Boolean);
    return answers.length ? json(Array.isArray(m) ? answers : answers[0]) : new Response(null, { status: 202 });
  }
  async one(m, link, origin) {
    if (m?.id === undefined || typeof m.method !== "string") return null;
    const reply = (result) => ({ jsonrpc: "2.0", id: m.id, result }), menu = this.note("menu") ?? {};
    switch (m.method) {
      case "initialize": return reply({ protocolVersion: versions.includes(m.params?.protocolVersion) ? m.params.protocolVersion : versions[0], capabilities: { tools: {} }, serverInfo: { name: "XBridge", title: "XBridge", version: menu.version ?? "0", icons: [{ src: `${origin}/icon.png`, mimeType: "image/png", sizes: ["192x192"] }] }, instructions: menu.guide ?? "" });
      case "ping": return reply({});
      case "tools/list": return reply({ tools: menu.tools ?? [] });
      case "tools/call": {
        const a = await this.askMac({ t: "call", link, tool: m.params?.name ?? "", args: m.params?.arguments ?? {} }, 55);
        const sorry = a.gone ? "The Mac can't be reached. It's asleep, off or offline. Try again later." : a.lost ? "The Mac went offline before this finished. Try again." : a.late ? "The Mac didn't answer in time. Try again." : null;
        return reply(sorry ? { content: [{ type: "text", text: sorry }], isError: true } : a.result);
      }
    }
    return { jsonrpc: "2.0", id: m.id, error: { code: -32601, message: "XBridge doesn't know that request." } };
  }

  // ---- Apps that want in (OAuth 2.1). Only while the owner has pressed "Connect a web agent" on the Mac.

  isOpen() { return (this.note("open") ?? 0) > Date.now(); }

  async register(request) {
    if (!this.isOpen()) return json({ error: "access_denied", error_description: "On the Mac, open XBridge, Setup, and press Connect a web agent. Then try again." }, 403);
    let b; try { b = JSON.parse(await small(request, 20_000)); } catch { b = {}; }
    const back = [b.redirect_uris].flat();
    if (!back.length || back.length > 5 || !back.every((u) => isWeb(u) || isHere(u) || schemeOf(u))) return json({ error: "invalid_redirect_uri" }, 400);
    const id = crypto.randomUUID(), name = String(b.client_name ?? "").replace(/[^\p{L}\p{N} ._-]/gu, "").trim().slice(0, 17);
    this.sql.exec("INSERT INTO apps(id, back, made, name) VALUES(?, ?, ?, ?)", id, JSON.stringify(back), Date.now(), name);
    if (!(await this.ctx.storage.getAlarm())) await this.ctx.storage.setAlarm(Date.now() + day);
    return json({ client_id: id, client_id_issued_at: Math.floor(Date.now() / 1000), client_name: name, redirect_uris: back, token_endpoint_auth_method: "none", grant_types: ["authorization_code", "refresh_token"], response_types: ["code"] }, 201);
  }
  /** The app's request, if everything in it is right. */
  check(q, url) {
    const app = this.row("SELECT * FROM apps WHERE id = ?", q.get("client_id") ?? ""), back = q.get("redirect_uri") ?? "";
    if (!app || !JSON.parse(app.back).some((u) => u === back || (isHere(u) && isHere(back) && portless(u) === portless(back)))) return null; // an app may pick a new port each time
    if (q.get("response_type") !== "code" || q.get("code_challenge_method") !== "S256" || !/^[\w-]{43}$/.test(q.get("code_challenge") ?? "")) return null;
    if (q.get("resource") && new URL(q.get("resource")).origin !== url.origin) return null;
    // A website is known by its address, and an app by the links it opens. Any other app is shown under its own word, as its own word.
    const scheme = schemeOf(back), host = scheme ? `the app on your device that opens ${scheme}:// links` : isHere(back) ? `the app on your device that calls itself ${app.name || "nothing"}` : new URL(back).hostname;
    return { app: app.id, back, host, name: scheme ? apps[scheme] ?? scheme : isHere(back) ? app.name || "An app" : nameOf(host), challenge: q.get("code_challenge"), state: q.get("state") };
  }
  authorize(q, url) {
    let a; try { a = this.check(q, url); } catch { a = null; }
    if (!a) return page("That link isn't right", "Go back to the app and start connecting again.", { status: 400 });
    if (!this.isOpen()) return page("XBridge isn't expecting anyone", "On your Mac, open XBridge, go to Setup and press Connect a web agent. Then come back and reload this page.", { status: 403 });
    const hidden = [...q].map(([k, v]) => `<input type="hidden" name="${safe(k)}" value="${safe(v)}">`).join("");
    return page(`${a.name} wants to read your posts`, `It will come back to ${a.host}. If you didn't start this, close the page.`, { inside: `<form method="post" action="/authorize">${hidden}<button>Ask my Mac</button></form>` });
  }
  async askOwner(request, url) {
    if (request.headers.get("origin") !== url.origin) return page("That link isn't right", "Go back to the app and start connecting again.", { status: 400 });
    let a; try { a = this.check(new URLSearchParams(await small(request, 20_000)), url); } catch { a = null; }
    if (!a || !this.isOpen()) return page("That took too long", "On your Mac, press Connect a web agent again, then start over in the app.", { status: 400 });
    if (this.joins.size) return page("One at a time", "Another app is waiting for your finger. Answer that one first.", { status: 409 });
    const ticket = secret(), number = String(10 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90));
    this.joins.set(ticket, { a, asked: this.askMac({ t: "join", app: a.name, host: a.host, number }, 130) });
    setTimeout(() => this.joins.delete(ticket), 150_000);
    return page("Look at your Mac", `If the request there shows the same number, put your finger on the sensor.`, { number, wait: ticket });
  }
  async waitForOwner(request) {
    const ticket = await small(request, 200), join = this.joins.get(ticket);
    if (!join) return json({ no: "That took too long. Start over in the app." });
    const { yes, link, gone } = await join.asked;
    if (!this.joins.delete(ticket)) return json({ no: "That was already used. Start over in the app." });
    if (!yes) return json({ no: gone ? "Your Mac can't be reached. Wake it up, then start over in the app." : "It was turned away. Nothing changed." });
    const code = secret(), go = new URL(join.a.back);
    this.sql.exec("INSERT INTO codes VALUES(?, ?, ?, ?, ?, ?)", await hash(code), join.a.app, join.a.back, join.a.challenge, link, Date.now() + 60_000);
    go.searchParams.set("code", code); if (join.a.state !== null) go.searchParams.set("state", join.a.state);
    return json({ go: go.href });
  }
  async token(request) {
    const wrong = (error) => json({ error }, 400);
    let f; try { const t = await small(request, 20_000); f = new URLSearchParams(t.startsWith("{") ? JSON.parse(t) : t); } catch { return wrong("invalid_request"); }
    const app = f.get("client_id") ?? "";
    if (f.get("grant_type") === "authorization_code") {
      const h = await hash(f.get("code") ?? ""), proof = await hash(f.get("code_verifier") ?? "", "base64url");
      const c = this.row("DELETE FROM codes WHERE hash = ? RETURNING *", h); // one try only
      if (!c || c.until < Date.now() || c.app !== app || c.challenge !== proof || (f.get("redirect_uri") ?? c.back) !== c.back) return wrong("invalid_grant");
      return this.newKeys(app, c.link);
    }
    if (f.get("grant_type") === "refresh_token") {
      const h = await hash(f.get("refresh_token") ?? ""), k = this.row("SELECT * FROM keys WHERE hash = ? AND kind = 'renew' AND until > ?", h, Date.now());
      if (!k || k.app !== app) return wrong("invalid_grant");
      this.sql.exec("UPDATE keys SET until = min(until, ?) WHERE hash = ?", Date.now() + 600_000, h); // ten more minutes, in case the answer gets lost on the way
      return this.newKeys(app, k.link);
    }
    return wrong("unsupported_grant_type");
  }
  async newKeys(app, link) {
    const use = "xb_" + secret(), renew = "xr_" + secret(), [a, b] = [await hash(use), await hash(renew)];
    this.sql.exec("INSERT INTO keys VALUES(?, 'use', ?, ?, ?), (?, 'renew', ?, ?, ?)", a, app, link, Date.now() + day, b, app, link, Date.now() + 180 * day);
    return json({ access_token: use, token_type: "Bearer", expires_in: day / 1000, refresh_token: renew, scope: "posts" });
  }
  /** Once a day, forgets what's too old to matter. */
  async alarm() {
    const now = Date.now();
    this.sql.exec("DELETE FROM codes WHERE until < ?", now); this.sql.exec("DELETE FROM keys WHERE until < ?", now);
    this.sql.exec("DELETE FROM apps WHERE made < ? AND id NOT IN (SELECT app FROM keys)", now - day);
    if (this.row("SELECT 1 FROM apps LIMIT 1")) await this.ctx.storage.setAlarm(now + day);
  }
}

// ---- Small parts

const later = "Saved. It reaches your Mac as soon as it's awake.", notYours = "This shortcut isn't connected to your Mac any more. In XBridge, open Setup and press Add the shortcut.";
const say = (text, status = 200) => new Response(text, { status, headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store", "x-content-type-options": "nosniff" } });
const json = (o, status = 200, more = {}) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json", "cache-control": "no-store", ...more } });
const stranger = (origin) => json({ error: "invalid_token" }, 401, { "www-authenticate": `Bearer resource_metadata="${origin}/.well-known/oauth-protected-resource/mcp"` });
function wellKnown(path, origin) {
  if (/^\/\.well-known\/oauth-protected-resource(\/mcp)?$/.test(path)) return json({ resource: `${origin}/mcp`, authorization_servers: [origin], bearer_methods_supported: ["header"], scopes_supported: ["posts"], resource_name: "XBridge" });
  if (/^\/\.well-known\/(oauth-authorization-server|openid-configuration)(\/mcp)?$/.test(path))
    return json({ issuer: origin, authorization_endpoint: `${origin}/authorize`, token_endpoint: `${origin}/token`, registration_endpoint: `${origin}/register`, response_types_supported: ["code"], grant_types_supported: ["authorization_code", "refresh_token"], code_challenge_methods_supported: ["S256"], token_endpoint_auth_methods_supported: ["none"], scopes_supported: ["posts"] });
  return say("Not here", 404);
}
const isWeb = (u) => { try { const x = new URL(u); return x.protocol === "https:" && !x.username && !x.hash; } catch { return false; } };
/** An app on the computer where the page is open, such as Grok Bot or Claude Code. The code never leaves that computer. */
const isHere = (u) => { try { const x = new URL(u); return x.protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(x.hostname) && !x.username && !x.password && !x.hash; } catch { return false; } };
/** The private link of an app on a phone or computer: "grokbot" for grokbot://mcp/oauth/callback. */
const schemeOf = (u) => { try { const x = new URL(u), s = x.protocol.slice(0, -1); return /^[a-z][a-z0-9.+-]{2,23}$/.test(s) && u.startsWith(`${s}://`) && !x.hash && !/^(https?|wss?|ftps?|file|data|blob|javascript|vbscript|about|mailto|tel|sms|view-source|filesystem|chrome.*|safari.*|x-.*|itms.*|prefs.*)$/.test(s) ? s : null; } catch { return null; } };
const portless = (u) => { const x = new URL(u); x.port = ""; return x.href; };
const nameOf = (host) => Object.entries(known).find(([h]) => host === h || host.endsWith("." + h))?.[1] ?? host;
const base64url = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const bytes = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const secret = () => base64url(crypto.getRandomValues(new Uint8Array(32)));
async function hash(s, as = "hex") { const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)); return as === "hex" ? [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("") : base64url(d); }
const safe = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
/** The body as text, but never more than `most` bytes of it. */
async function small(request, most) {
  if (Number(request.headers.get("content-length") ?? 0) > most) throw new Error("too big");
  let size = 0; const parts = [];
  for await (const p of request.body ?? []) { size += p.byteLength; if (size > most) throw new Error("too big"); parts.push(p); }
  return new Response(new Blob(parts)).text();
}

/** The page that the owner puts on his phone's home screen, and the small files it needs. */
function phone({ pathname, searchParams }) {
  const code = /^\d{6}$/.test(searchParams.get("c") ?? "") ? searchParams.get("c") : "", nonce = secret();
  if (pathname === "/phone.webmanifest") return json({ id: "/phone", name: "XBridge", short_name: "XBridge", start_url: code ? `/phone?c=${code}` : "/phone", scope: "/phone", display: "standalone", background_color: "#17070a", theme_color: "#17070a", icons: [{ src: "/phone-icon.png", sizes: "512x512", type: "image/png" }] }, 200, { "content-type": "application/manifest+json" });
  if (pathname === "/phone-worker.js") return new Response(phoneWorker, { headers: { "content-type": "text/javascript", "cache-control": "no-cache", "x-content-type-options": "nosniff" } });
  if (pathname !== "/phone") return say("Not here", 404);
  return new Response(phonePage.replaceAll("NONCE", nonce).replace("CODE", code).replace("THREAD", () => thread), { headers: {
    "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "same-origin", "x-content-type-options": "nosniff",
    "content-security-policy": `default-src 'none'; style-src 'nonce-${nonce}'; script-src 'nonce-${nonce}'; connect-src 'self' data:; img-src 'self' data: blob:; font-src 'self'; manifest-src 'self'; worker-src 'self'; form-action 'none'; frame-ancestors 'none'; base-uri 'none'` } });
}
// Newer iPhones show the message by themselves. This is for older ones and for Android.
const phoneWorker = `self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("push", (e) => { const n = e.data.json().notification; e.waitUntil(registration.showNotification(n.title, { body: n.body, tag: n.tag, icon: "/phone-icon.png" })); });
self.addEventListener("notificationclick", (e) => { e.notification.close(); e.waitUntil(clients.matchAll({ type: "window" }).then((w) => (w[0] ? w[0].focus() : clients.openWindow("/phone")))); });`;

function page(title, words, { inside = "", number, wait, status = 200 } = {}) {
  const nonce = secret();
  const script = wait ? `<script nonce="${nonce}">
    const say = (t, w) => { document.querySelector("h1").textContent = t; document.querySelector("p").textContent = w; document.body.className = "done"; };
    fetch("/authorize/wait", { method: "POST", body: ${JSON.stringify(wait)} }).then((r) => r.json()).then((a) => { if (a.go) { say("You're in", "Taking you back now."); const b = document.querySelector("a"); b.href = a.go; if (!/^https?:/.test(a.go)) b.hidden = false; location.replace(a.go); } else say("Not connected", a.no); }).catch(() => say("Not connected", "The connection dropped. Start over in the app."));
  </script>` : "";
  const cross = [0, 1, 2, 3, 4].flatMap((i) => [[i, i], [4 - i, i]]).map(([x, y]) => `<path d="M${x * 20 + 4} ${y * 20 + 4}l12 12M${x * 20 + 16} ${y * 20 + 4}l-12 12"/>`).join("");
  return new Response(`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="dark"><title>XBridge</title><link rel="icon" href="/icon.png"><style nonce="${nonce}">
    @font-face { font-family: Gloock; src: url(/gloock.ttf); font-display: block }
    * { box-sizing: border-box; margin: 0 } body { min-height: 100svh; background: #17070a repeating-linear-gradient(#43121930 0 1px, transparent 1px 3px); color: #efe3d3; font: 17px/1.5 system-ui, -apple-system, sans-serif; display: grid; place-content: center; justify-items: center; text-align: center; padding: 32px 24px }
    .hoop { width: 224px; height: 224px; border-radius: 50%; border: 11px solid #6d2420; box-shadow: 0 0 0 2px #3a0f10, inset 0 0 0 2px #2a0a0b, inset 0 6px 22px #5a3a2a88, 0 22px 44px #0009; background: #e6dbc7 repeating-linear-gradient(90deg, #c4b49655 0 1px, transparent 1px 4px); color: #a3132c; display: grid; place-content: center; font: 400 112px/1 Gloock, Georgia, serif }
    svg { width: 104px; stroke: #c41e3a; stroke-width: 5.4; stroke-linecap: round } .done .hoop { opacity: .5 }
    h1 { font: 400 34px/1.15 Gloock, Georgia, serif; color: #e0304c; margin-top: 30px; text-wrap: balance } p { color: #cdb9ab; max-width: 26em; margin-top: 12px; text-wrap: pretty }
    button, a:not([hidden]) { display: grid; place-content: center; text-decoration: none; margin: 28px auto 0; height: 54px; padding: 0 34px; border: 0; border-radius: 4px; background: #c41e3a; color: #fff6ee; font: inherit; font-weight: 700; cursor: pointer; outline: 1.5px dashed #ffb9b0; outline-offset: -5px } button:hover, a:hover { background: #d02844 } button:focus-visible, a:focus-visible { outline-width: 3px }
  </style><body><div class="hoop">${number ?? `<svg viewBox="0 0 100 100" aria-hidden="true">${cross}</svg>`}</div><h1>${safe(title)}</h1><p>${safe(words)}</p>${inside}${wait ? "<a hidden>Go back to the app</a>" : ""}${script}</body></html>`, { status, headers: {
    "content-type": "text/html; charset=utf-8", "cache-control": "no-store", "referrer-policy": "same-origin", "x-content-type-options": "nosniff",
    "content-security-policy": `default-src 'none'; style-src 'nonce-${nonce}'; script-src 'nonce-${nonce}'; connect-src 'self'; img-src 'self'; font-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'` } });
}
