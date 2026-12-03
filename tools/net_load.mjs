#!/usr/bin/env node
// Çevrimiçi yük testi (T-58). Node 22+ (global WebSocket/fetch), bağımlılık yok.
//
//   node tools/net_load.mjs --url http://127.0.0.1:8787 --lobbies 2 --seconds 60 --json build/perf/online_local_2.json
//   node tools/net_load.mjs --url https://games.selcukdinc.dev --lobbies 5
//
// Her lobi: listed:false, public, max_players 4, fill_bots:true; 2 insan istemci (ev sahibi + misafir), 2 slot bot.
// Her istemci `fr` aldıkça 20 in/sn yollar (in.f = fr.f + input_delay, gerçek istemci gibi). Ölçer: lobi oluşturma süresi,
// start'a süre, fr aralığı p50/p95/p99, null (geç) girdi oranı (insan slotları için), ping p50/p95, kopmalar.
// Sınırlar (NETWORK.md §2): IP başına 20 lobi/dk, 12 açık lobi, 48 WS. Betik --lobbies > 12 veya WS > 40 olursa durur.

import { writeFileSync, mkdirSync } from "node:fs";
import { dirname } from "node:path";

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, arr) => {
    if (a.startsWith("--")) acc.push([a.slice(2), arr[i + 1] && !arr[i + 1].startsWith("--") ? arr[i + 1] : "1"]);
    return acc;
  }, []),
);
const BASE = (args.url || "http://127.0.0.1:8787").replace(/\/$/, "");
const N = parseInt(args.lobbies || "2", 10);
const SECONDS = parseFloat(args.seconds || "60");
const JSON_OUT = args.json;
const INPUT_DELAY_OVERRIDE = args["input-delay"] ? parseInt(args["input-delay"], 10) : null; // yoksa sunucunun start.input_delay değeri kullanılır (T-58b)
const serverDelays = [];
// --fake-rtt <ms>: EK gecikme (toplam RTT'ye eklenir): gelen mesajlar ve giden mesajlar ms/2 geciktirilir, böylece sunucunun
// ölçtüğü ping VE gerçek girdi gecikmesi birlikte artar (yalnız pong geciktirilirse geç-girdi oranı yapay düşük çıkar).
const FAKE_RTT = parseFloat(args["fake-rtt"] || "0");
// Başlatmadan önce bekleme (sn): sunucu input_delay'i son ping örneklerinden seçer; ilk ping 1 sn'de gelir.
const PRE_START_WAIT = parseFloat(args["pre-start-wait"] || (FAKE_RTT > 0 ? "6" : "0.5"));
const LABEL = args.label || "";
// --uplink-stall <ms> --stall-at <sn>: ölçüm başladıktan sonra <sn>. saniyede giden mesajları <ms> boyunca tutup birikmiş halde bırakır
// (ağ yükleme yönü takılmasını taklit eder; 40 msg/sn sınırı hipotezi için).
const STALL_MS = parseFloat(args["uplink-stall"] || "0");
const STALL_AT = parseFloat(args["stall-at"] || "10");
let stallUntil = 0;
let stallStarted = false;
const closes = [];
let healthProbed = false;
async function probeHealth(tag) {
  const t0 = now();
  try {
    const r = await fetch(`${BASE}/api/health`, { headers: { "User-Agent": UA }, signal: AbortSignal.timeout(5000) });
    closes.push({ probe: tag, iso: new Date().toISOString(), health_status: r.status, health_ms: Math.round(now() - t0) });
  } catch (e) {
    closes.push({ probe: tag, iso: new Date().toISOString(), health_error: String(e.message || e), health_ms: Math.round(now() - t0) });
  }
}
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
const ORIGIN = BASE.startsWith("https://games.selcukdinc.dev") ? "https://games.selcukdinc.dev" : "";

if (N > 12 || N * 2 > 40) {
  console.error("Sınır: en fazla 12 lobi / 40 WS");
  process.exit(2);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const now = () => performance.now();
function pct(arr, p) {
  if (!arr.length) return null;
  const s = [...arr].sort((a, b) => a - b);
  return s[Math.min(s.length - 1, Math.floor((p / 100) * s.length))];
}
const r1 = (x) => (x == null ? null : Math.round(x * 10) / 10);

const stats = {
  create_ms: [],
  start_ms: [],
  fr_gap_ms: [],
  fr_count: 0,
  fr_null_own: 0,
  fr_null_human: 0,
  fr_human_slots: 0,
  ping_ms: [],
  unexpected_close: 0,
  errors: [],
};

async function createLobby(i) {
  const t0 = now();
  const res = await fetch(`${BASE}/api/lobbies`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "User-Agent": UA, ...(ORIGIN ? { Origin: ORIGIN } : {}) },
    body: JSON.stringify({
      name: `yuk${LABEL}-${Date.now() % 100000}-${i}`,
      visibility: "public",
      listed: false,
      max_players: 4,
      arena: "hackathon",
      fill_bots: true,
    }),
  });
  const body = await res.json().catch(() => ({}));
  const ms = now() - t0;
  if (!res.ok) throw new Error(`lobi oluşturma ${res.status}: ${JSON.stringify(body)}`);
  stats.create_ms.push(ms);
  return body;
}

function wsUrl(lobbyId, q) {
  const u = new URL(`${BASE}/api/lobbies/${lobbyId}/ws`);
  u.protocol = u.protocol === "https:" ? "wss:" : "ws:";
  for (const [k, v] of Object.entries(q)) u.searchParams.set(k, v);
  return u.toString();
}

class Client {
  constructor(label, url, isHost) {
    this.label = label;
    this.isHost = isHost;
    this.slot = -1;
    this.lastFrAt = 0;
    this.lastF = -1;
    this.seenStart = false;
    this.leaving = false;
    this.startSentAt = 0;
    this.humanSlots = [];
    this.onStart = null;
    this.opened = new Promise((res, rej) => {
      this.ws = new WebSocket(url, { headers: { "User-Agent": UA, ...(ORIGIN ? { Origin: ORIGIN } : {}) } });
      this.ws.onopen = () => res();
      this.ws.onerror = (e) => rej(new Error(`${label} ws hata: ${e.message || e.type}`));
    });
    this.ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      if (FAKE_RTT > 0) setTimeout(() => this.onMessage(m), FAKE_RTT / 2);
      else this.onMessage(m);
    };
    this.ws.onclose = (ev) => {
      if (!this.leaving) {
        stats.unexpected_close++;
        const iso = new Date().toISOString();
        closes.push({ client: label, iso, t_s: Math.round(now() / 100) / 10, code: ev.code, reason: ev.reason, clean: ev.wasClean, last_fr: this.lastF });
        stats.errors.push(`${label} ${iso} beklenmedik kapanma kod=${ev.code}`);
        if (!healthProbed) { healthProbed = true; void probeHealth("ilk_kopmada"); setTimeout(() => void probeHealth("ilk_kopmadan_2sn_sonra"), 2000); }
      }
    };
  }
  send(o) {
    const go = () => {
      if (this.ws.readyState !== 1) return;
      if (stallUntil > now()) { setTimeout(go, stallUntil - now() + 1); return; }
      this.ws.send(JSON.stringify(o));
    };
    if (FAKE_RTT > 0) setTimeout(go, FAKE_RTT / 2);
    else go();
  }
  onMessage(m) {
    switch (m.t) {
      case "welcome":
        this.slot = m.you.slot;
        break;
      case "ping":
        this.send({ t: "pong", n: m.n });
        break;
      case "lobby": {
        const me = m.lobby?.players?.find((p) => p.slot === this.slot) ?? m.players?.find?.((p) => p.slot === this.slot);
        if (me && me.ping_ms > 0 && this.measuring) stats.ping_ms.push(me.ping_ms);
        break;
      }
      case "start":
        if (!this.seenStart) {
          this.seenStart = true;
          this.inputDelay = INPUT_DELAY_OVERRIDE ?? m.input_delay ?? 2;
          serverDelays.push(m.input_delay);
          this.humanSlots = m.slots.filter((s) => s.kind === "human").map((s) => s.slot);
          if (this.startSentAt) stats.start_ms.push(now() - this.startSentAt);
          if (this.onStart) this.onStart();
        }
        break;
      case "fr": {
        const t = now();
        if (this.lastFrAt && this.measuring) stats.fr_gap_ms.push(t - this.lastFrAt);
        this.lastFrAt = t;
        this.lastF = m.f;
        if (this.measuring) {
          stats.fr_count++;
          for (const s of this.humanSlots) {
            stats.fr_human_slots++;
            if (m.c[s] == null) {
              stats.fr_null_human++;
              if (s === this.slot) stats.fr_null_own++;
            }
          }
        }
        // gerçek istemci gibi: görülen kare f ise f + input_delay'e giriş yolla (20 in/sn)
        this.send({ t: "in", f: m.f + this.inputDelay, c: [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]] });
        break;
      }
      case "err":
        stats.errors.push(`${this.label} t=${Math.round(now() / 100) / 10}s fr=${this.lastF} err ${m.code}: ${m.msg}`);
        break;
    }
  }
  bye() {
    this.leaving = true;
    this.send({ t: "bye" });
    try {
      this.ws.close(1000);
    } catch {}
  }
}

async function runLobby(i) {
  const lobby = await createLobby(i);
  const host = new Client(`L${i}-host`, wsUrl(lobby.id, { client_id: crypto.randomUUID(), name: `h${i}`, host_key: lobby.host_key }), true);
  await host.opened;
  const guest = new Client(`L${i}-guest`, wsUrl(lobby.id, { client_id: crypto.randomUUID(), name: `g${i}` }), false);
  await guest.opened;
  await sleep(PRE_START_WAIT * 1000);
  const started = Promise.all([new Promise((r) => (host.onStart = r)), new Promise((r) => (guest.onStart = r))]);
  host.startSentAt = now();
  host.send({ t: "start" });
  await Promise.race([started, sleep(8000).then(() => { throw new Error(`L${i} start gelmedi`); })]);
  return { host, guest, lobby };
}

async function main() {
  const h = await (await fetch(`${BASE}/api/health`, { headers: { "User-Agent": UA } })).json();
  console.log(`Sunucu: ${BASE} sürüm ${h.version}; ${N} lobi × (2 insan + 2 bot), ${SECONDS} sn`);
  const lobbies = [];
  for (let i = 0; i < N; i++) {
    lobbies.push(await runLobby(i));
    await sleep(150);
  }
  const clients = lobbies.flatMap((l) => [l.host, l.guest]);
  await sleep(3000); // ısınma
  for (const c of clients) {
    c.measuring = true;
    c.lastFrAt = 0;
  }
  const t0 = now();
  if (STALL_MS > 0) {
    setTimeout(() => { stallUntil = now() + STALL_MS; stallStarted = true; console.log(`yükleme yönü ${STALL_MS} ms tutuldu`); }, STALL_AT * 1000);
  }
  await sleep(SECONDS * 1000);
  const elapsed = (now() - t0) / 1000;
  for (const c of clients) c.measuring = false;
  for (const c of clients) c.bye();
  await sleep(500);

  const out = {
    base: BASE,
    version: h.version,
    lobbies: N,
    input_delay: INPUT_DELAY_OVERRIDE ?? { server_start_values: [...new Set(serverDelays)] },
    ws: clients.length,
    seconds: r1(elapsed),
    create_ms: { p50: r1(pct(stats.create_ms, 50)), p95: r1(pct(stats.create_ms, 95)), max: r1(Math.max(...stats.create_ms)) },
    start_ms: { p50: r1(pct(stats.start_ms, 50)), p95: r1(pct(stats.start_ms, 95)), max: r1(Math.max(...stats.start_ms)) },
    fr_gap_ms: { p50: r1(pct(stats.fr_gap_ms, 50)), p95: r1(pct(stats.fr_gap_ms, 95)), p99: r1(pct(stats.fr_gap_ms, 99)), max: r1(Math.max(...stats.fr_gap_ms)), n: stats.fr_gap_ms.length },
    fr_per_sec_per_client: r1(stats.fr_count / clients.length / elapsed),
    null_own_pct: stats.fr_human_slots ? Math.round((stats.fr_null_own / (stats.fr_count || 1)) * 10000) / 100 : null,
    null_human_ratio_pct: stats.fr_human_slots ? Math.round((stats.fr_null_human / stats.fr_human_slots) * 10000) / 100 : null,
    ping_ms: { p50: r1(pct(stats.ping_ms, 50)), p95: r1(pct(stats.ping_ms, 95)), n: stats.ping_ms.length },
    fake_rtt_ms: FAKE_RTT,
    uplink_stall_ms: STALL_MS,
    server_input_delay_by_client: serverDelays,
    unexpected_close: stats.unexpected_close,
    closes,
    errors: stats.errors.slice(0, 10),
  };
  console.log(JSON.stringify(out, null, 2));
  if (JSON_OUT) {
    mkdirSync(dirname(JSON_OUT), { recursive: true });
    writeFileSync(JSON_OUT, JSON.stringify(out, null, 2));
  }
  process.exit(0);
}

main().catch((e) => {
  console.error("HATA:", e.message);
  process.exit(1);
});
