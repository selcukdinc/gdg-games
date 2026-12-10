// Pure protocol limits, validation, rate limiting, and ping median utilities.
// No Cloudflare Workers runtime dependencies.

export const PROTOCOL_VERSION = "1.0.0";

export const MAX_MESSAGE_BYTES = 2048;
export const MAX_AVATAR_BYTES = 12 * 1024; // 12 KB decoded binary image
export const MAX_AVATAR_BASE64_LEN = 16384; // ceil(12288 / 3) * 4
export const MAX_AVATAR_MESSAGE_BYTES = 16 * 1024 + 512; // 16.5 KB raw JSON envelope
export const MAX_AVATAR_DIM = 256; // px; 12 KB'lık sıkıştırılmış PNG/WebP/JPEG çözülünce dev bellek patlatamasın (istemci tarafı decompression bomb)
export const AVATAR_COOLDOWN_MS = 10 * 1000; // 1 change per 10s per player
export const MAX_MESSAGES_PER_SEC = 40;
// WebRTC el sıkışması (P2P ev sahibi modu, T-71): SDP teklifi/yanıtı 2 KB'ı aşabilir.
export const MAX_SIG_MESSAGE_BYTES = 8 * 1024;
export const MAX_SIG_DATA_LEN = 7 * 1024;
export const SIG_KINDS = ["offer", "answer", "ice", "bye"] as const;
export type SigKind = (typeof SIG_KINDS)[number];
export const SIG_MAX_PER_WINDOW = 80; // ICE adayları damla damla gelir; 10 sn'de 80 yeter
export const SIG_WINDOW_MS = 10 * 1000;
export const WS_CLOSE_AUTH = 4001;
export const WS_CLOSE_RATE_LIMIT = 4008;
export const WS_CLOSE_TOO_LATE = 4009;
export const AUTH_TIMEOUT_MS = 3000;

export const EMOJI_COOLDOWN_MS = 1000;
export const EMOJI_KEY_RE = /^[a-z0-9_]{1,24}$/;

export const MIN_PLAYER_NAME_LEN = 2;
export const MAX_PLAYER_NAME_LEN = 16;
export const MAX_LOBBY_NAME_LEN = 24;

export const MIN_PLAYERS = 2;
export const MAX_PLAYERS = 4;

export const IDLE_TIMEOUT_MS = 10 * 60 * 1000; // 10 minutes
export const STALE_LOBBY_MS = 2 * 60 * 1000; // 2 minutes without state update -> drop from index
export const DISCONNECT_GRACE_MS = 10 * 1000; // 10 seconds before permanent bot takeover on WS drop
// v1.2: tüm maç (12 dk @ 20 kare/sn). Sayfayı yenileyen oyuncu 0. kareden yeniden kurar; 30 sn'lik pencere
// uzun maçta yeniden katılımı kırıyordu (misafir 0. karede takılıyor ya da senkron bozuluyordu). ~1 MB bellek.
export const FRAME_HISTORY_MAX = 14400;
/** Yetişme (catchup) mesajı başına en çok kare: WebSocket mesaj sınırının (1 MiB) çok altında kalır. */
export const CATCHUP_CHUNK_FRAMES = 1000;
export const WS_QUOTA_TTL_MS = 3 * 60 * 1000; // 3 minutes without heartbeat -> drop stale WS quota
export const FRAME_INTERVAL_MS = 50; // 20 frames/s
export const PING_INTERVAL_MS = 1000; // 1 s
export const PING_WINDOW_SIZE = 5;

export const MAX_LOBBIES_CREATE_PER_MIN_PER_IP = 20; // kampüs NAT: bir salon tek IP
export const MAX_OPEN_LOBBIES_PER_IP = 12;
export const MAX_TOTAL_OPEN_LOBBIES = 200;
export const MAX_WS_CONNS_PER_IP = 48;
export const LOBBY_CREATE_WINDOW_MS = 60 * 1000;

export const TICK_RATE = 60;
export const TICKS_PER_FRAME = 3;
export const INPUT_DELAY = 3; // T-58 ölçümü: 2 karede ~100 ms RTT'de girdilerin %27–87'si geç kalıyordu
export const MAX_INPUT_DELAY = 8;
export const MSG_RATE_WINDOW_SEC = 3;
// P2P ev sahibi modu (T-74 / v2.0): ev sahibi kareyi kendisi kesinleştirir; DO yalnız lobi + sinyal.
// tpf=2 (30 Hz ağ karesi, 60 Hz simülasyon): mobil Wi-Fi/hotspot'ta paket yükünü yarıya indirir.
export const VALID_P2P_TPF = [1, 2, 3] as const;
export const MAX_P2P_INPUT_DELAY = 12; // tpf=1'de tick cinsinden: 12 tick = 200 ms

export const VALID_TRANSPORTS = ["lan", "p2p", "relay"] as const;
export type TransportKind = (typeof VALID_TRANSPORTS)[number];
export const DEFAULT_TRANSPORT_ORDER: readonly TransportKind[] = ["lan", "p2p", "relay"];

/** Lobi bağlantı öncelik listesini doğrular: 1..3 benzersiz geçerli taşıma türü. */
export function validateTransportOrder(raw: unknown): TransportKind[] | null {
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > VALID_TRANSPORTS.length) {
    return null;
  }
  const seen = new Set<string>();
  const out: TransportKind[] = [];
  for (const item of raw) {
    if (typeof item !== "string" || !(VALID_TRANSPORTS as readonly string[]).includes(item)) {
      return null;
    }
    if (seen.has(item)) {
      return null;
    }
    seen.add(item);
    out.push(item as TransportKind);
  }
  return out;
}

/** `start` mesajındaki P2P isteğini doğrular. Geçersiz/eksikse relay (null). */
export function parseP2PStart(parsed: Record<string, unknown>): { tpf: number; d: number } | null {
  if (parsed.mode !== "p2p") return null;
  const tpf = parsed.tpf;
  const d = parsed.d;
  if (typeof tpf !== "number" || !(VALID_P2P_TPF as readonly number[]).includes(tpf)) return null;
  if (typeof d !== "number" || !Number.isInteger(d) || d < 1 || d > MAX_P2P_INPUT_DELAY) return null;
  return { tpf, d };
}

/** `start` mesajındaki doğrudan (LAN veya P2P) isteğini doğrular. Geçersiz/eksikse null (relay). */
export function parseDirectStart(
  parsed: Record<string, unknown>
): { mode: "lan" | "p2p"; tpf: number; d: number } | null {
  if (parsed.mode !== "lan" && parsed.mode !== "p2p") return null;
  const tpf = parsed.tpf;
  const d = parsed.d;
  if (typeof tpf !== "number" || !(VALID_P2P_TPF as readonly number[]).includes(tpf)) return null;
  if (typeof d !== "number" || !Number.isInteger(d) || d < 1 || d > MAX_P2P_INPUT_DELAY) return null;
  return { mode: parsed.mode, tpf, d };
}
/** En yüksek insan pinginden (RTT, ms) maç başı input_delay: 50 ms kare + 40 ms pay (+1 kare >200 ms); 3..8 kare. */
export function inputDelayForPing(maxRttMs: number): number {
  const rtt = Math.max(0, maxRttMs);
  // T-58c: 250 ms'de 6 kare %9–11 geç girdi bırakıyordu → 200 ms üstünde +1 kare
  const need = Math.ceil((rtt + 40) / 50) + (rtt > 200 ? 1 : 0);
  return Math.min(MAX_INPUT_DELAY, Math.max(INPUT_DELAY, need));
}

export const VALID_ARENAS = ["hackathon", "campus", "winter", "core"] as const;
export type Arena = (typeof VALID_ARENAS)[number];

export const MODIFIER_KEYS = [
  "blackout",
  "memory_leak",
  "ddos_storm",
  "sudden_death",
  "overclock",
  "loot_fiesta",
  "adventure",
  "adv_events",
  "adv_terminals",
  "adv_king_mech",
  "adv_rogue_bug",
  "adv_short_circuit",
] as const;
export type ModifierKey = (typeof MODIFIER_KEYS)[number];
export const VALID_LAYOUTS = [
  "classic",
  "plaza",
  "labyrinth",
  "islands",
  "dungeon_corridors",
  "dungeon_rooms",
  "dungeon_caverns",
  "random",
] as const;
export type MapLayout = (typeof VALID_LAYOUTS)[number];
export type MatchModifiers = Record<ModifierKey, boolean> & { layout: MapLayout };
export const DEFAULT_MODIFIERS: MatchModifiers = {
  blackout: false,
  memory_leak: false,
  ddos_storm: false,
  sudden_death: true,
  overclock: false,
  loot_fiesta: false,
  adventure: false,
  layout: "classic",
  adv_events: true,
  adv_terminals: true,
  adv_king_mech: true,
  adv_rogue_bug: true,
  adv_short_circuit: true,
};

export function validateModifiers(raw: unknown): MatchModifiers | null {
  if (typeof raw !== "object" || raw === null || Array.isArray(raw)) {
    return null;
  }
  const obj = raw as Record<string, unknown>;
  const out: MatchModifiers = { ...DEFAULT_MODIFIERS };
  for (const [k, v] of Object.entries(obj)) {
    if (k === "layout") {
      if (typeof v !== "string" || !(VALID_LAYOUTS as readonly string[]).includes(v)) {
        return null;
      }
      out.layout = v as MapLayout;
      continue;
    }
    if (!(MODIFIER_KEYS as readonly string[]).includes(k) || typeof v !== "boolean") {
      return null;
    }
    out[k as ModifierKey] = v;
  }
  return out;
}

export const VALID_VISIBILITIES = ["public", "private"] as const;
export type Visibility = (typeof VALID_VISIBILITIES)[number];

export type ErrCode =
  | "bad_password"
  | "full"
  | "not_found"
  | "not_host"
  | "rate"
  | "bad_msg"
  | "desync"
  | "too_late";

const CONTROL_CHARS_RE = /[\x00-\x1F\x7F]/g;
const CLIENT_ID_RE = /^[A-Za-z0-9._-]{1,64}$/;
const LOBBY_ID_RE = /^[a-z0-9]{4,32}$/;

const textEncoder = new TextEncoder();

export function utf8ByteLength(str: string): number {
  return textEncoder.encode(str).byteLength;
}

export function isMessageWithinSizeLimit(raw: string | ArrayBuffer): boolean {
  if (typeof raw === "string") {
    return utf8ByteLength(raw) <= MAX_MESSAGE_BYTES;
  }
  return raw.byteLength <= MAX_MESSAGE_BYTES;
}

export function isMessageWithinSigLimit(raw: string | ArrayBuffer): boolean {
  if (typeof raw === "string") {
    return utf8ByteLength(raw) <= MAX_SIG_MESSAGE_BYTES;
  }
  return raw.byteLength <= MAX_SIG_MESSAGE_BYTES;
}

/** `sig` mesajı: `{t: "sig", to: slot, k: SigKind, d: string}`. Sunucu içeriğe bakmaz, yalnız biçimi doğrular. */
export function validateSigMessage(
  parsed: Record<string, unknown>
): { ok: true; to: number; k: SigKind; d: string } | { ok: false; msg: string } {
  const to = parsed.to;
  if (typeof to !== "number" || !Number.isInteger(to) || to < 0 || to >= MAX_PLAYERS) {
    return { ok: false, msg: "Geçersiz hedef slot" };
  }
  const k = parsed.k;
  if (typeof k !== "string" || !(SIG_KINDS as readonly string[]).includes(k)) {
    return { ok: false, msg: "Geçersiz sig türü" };
  }
  const d = parsed.d === undefined ? "" : parsed.d;
  if (typeof d !== "string" || d.length > MAX_SIG_DATA_LEN) {
    return { ok: false, msg: "Geçersiz sig verisi" };
  }
  return { ok: true, to, k: k as SigKind, d };
}

/** Yıldız topoloji: el sıkışması yalnız ev sahibi ile misafir arasında olur (misafirler birbirine bağlanmaz). */
export function isSigPairAllowed(senderIsHost: boolean, targetIsHost: boolean, senderSlot: number, targetSlot: number): boolean {
  return senderSlot !== targetSlot && senderIsHost !== targetIsHost;
}

export function isMessageWithinAvatarLimit(raw: string | ArrayBuffer): boolean {
  if (typeof raw === "string") {
    return utf8ByteLength(raw) <= MAX_AVATAR_MESSAGE_BYTES;
  }
  return raw.byteLength <= MAX_AVATAR_MESSAGE_BYTES;
}

export type AvatarMime = "image/webp" | "image/jpeg" | "image/png";

export function detectImageMime(bytes: Uint8Array): AvatarMime | null {
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return "image/png";
  }
  // JPEG: FF D8 FF
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return "image/jpeg";
  }
  // WebP: RIFF....WEBP
  if (
    bytes.length >= 12 &&
    bytes[0] === 0x52 &&
    bytes[1] === 0x49 &&
    bytes[2] === 0x46 &&
    bytes[3] === 0x46 &&
    bytes[8] === 0x57 &&
    bytes[9] === 0x45 &&
    bytes[10] === 0x42 &&
    bytes[11] === 0x50
  ) {
    return "image/webp";
  }
  return null;
}

/** Başlıktan görüntü boyutu (px). Çözümleyemezse null. Tam çözme yapmaz; yalnız boyut başlığını okur. */
export function imageDimensions(bytes: Uint8Array, mime: AvatarMime): { w: number; h: number } | null {
  const u16be = (o: number) => (bytes[o] << 8) | bytes[o + 1];
  const u16le = (o: number) => bytes[o] | (bytes[o + 1] << 8);
  const u32be = (o: number) => ((bytes[o] << 24) | (bytes[o + 1] << 16) | (bytes[o + 2] << 8) | bytes[o + 3]) >>> 0;
  if (mime === "image/png") {
    // IHDR ilk parça olmalı: 8 imza + 4 uzunluk + "IHDR" + w(4) + h(4)
    if (bytes.length < 24 || bytes[12] !== 0x49 || bytes[13] !== 0x48 || bytes[14] !== 0x44 || bytes[15] !== 0x52) return null;
    return { w: u32be(16), h: u32be(20) };
  }
  if (mime === "image/webp") {
    if (bytes.length < 30) return null;
    const tag = String.fromCharCode(bytes[12], bytes[13], bytes[14], bytes[15]);
    if (tag === "VP8 ") {
      if (bytes[23] !== 0x9d || bytes[24] !== 0x01 || bytes[25] !== 0x2a) return null;
      return { w: u16le(26) & 0x3fff, h: u16le(28) & 0x3fff };
    }
    if (tag === "VP8L") {
      if (bytes[20] !== 0x2f) return null;
      const bits = (bytes[21] | (bytes[22] << 8) | (bytes[23] << 16) | (bytes[24] << 24)) >>> 0;
      return { w: (bits & 0x3fff) + 1, h: ((bits >>> 14) & 0x3fff) + 1 };
    }
    if (tag === "VP8X") {
      const w = (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16)) + 1;
      const h = (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16)) + 1;
      return { w, h };
    }
    return null;
  }
  // JPEG: işaretçileri gez, ilk SOF'tan (C0–CF; C4/C8/CC hariç) boyutu oku
  let i = 2;
  while (i + 4 <= bytes.length) {
    if (bytes[i] !== 0xff) return null;
    let m = bytes[i + 1];
    while (m === 0xff && i + 2 < bytes.length) {
      i++;
      m = bytes[i + 1];
    }
    if (m === 0x01 || (m >= 0xd0 && m <= 0xd8)) {
      i += 2;
      continue;
    }
    const len = u16be(i + 2);
    if (len < 2) return null;
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) {
      if (i + 9 > bytes.length) return null;
      return { h: u16be(i + 5), w: u16be(i + 7) };
    }
    if (m === 0xd9 || m === 0xda) return null;   // SOF görülmeden veri başladı
    i += 2 + len;
  }
  return null;
}

const BASE64_RE = /^[A-Za-z0-9+/]+={0,2}$/;

export function validateAvatarData(
  raw: unknown
): { ok: true; data: string; mime: AvatarMime | null } | { ok: false; msg: string } {
  if (typeof raw !== "string") {
    return { ok: false, msg: "avatar.data metin (base64) olmalı" };
  }
  if (raw.length === 0) {
    return { ok: true, data: "", mime: null };
  }
  if (raw.length > MAX_AVATAR_BASE64_LEN) {
    return { ok: false, msg: "Profil fotoğrafı 12 KB sınırını aşıyor" };
  }
  if (raw.length % 4 !== 0 || !BASE64_RE.test(raw)) {
    return { ok: false, msg: "Geçersiz base64 verisi" };
  }
  let binary: string;
  try {
    binary = atob(raw);
  } catch {
    return { ok: false, msg: "Base64 çözülemedi" };
  }
  if (binary.length === 0 || binary.length > MAX_AVATAR_BYTES) {
    return { ok: false, msg: "Profil fotoğrafı 12 KB sınırını aşıyor" };
  }
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  const mime = detectImageMime(bytes);
  if (!mime) {
    return { ok: false, msg: "Yalnız WebP, JPEG veya PNG görüntüleri desteklenir" };
  }
  const dim = imageDimensions(bytes, mime);
  if (!dim || dim.w < 1 || dim.h < 1) {
    return { ok: false, msg: "Görüntü boyutu okunamadı" };
  }
  if (dim.w > MAX_AVATAR_DIM || dim.h > MAX_AVATAR_DIM) {
    return { ok: false, msg: `Profil fotoğrafı en çok ${MAX_AVATAR_DIM}×${MAX_AVATAR_DIM} piksel olabilir` };
  }
  return { ok: true, data: raw, mime };
}

export function sanitizePlayerName(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const cleaned = raw.replace(CONTROL_CHARS_RE, "").trim().slice(0, MAX_PLAYER_NAME_LEN).trim();
  if (cleaned.length < MIN_PLAYER_NAME_LEN) return null;
  return cleaned;
}

export function sanitizeLobbyName(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const cleaned = raw.replace(CONTROL_CHARS_RE, "").trim().slice(0, MAX_LOBBY_NAME_LEN).trim();
  if (cleaned.length < 1) return null;
  return cleaned;
}

export function isValidClientId(raw: unknown): raw is string {
  return typeof raw === "string" && CLIENT_ID_RE.test(raw);
}

export function isValidLobbyId(raw: unknown): raw is string {
  return typeof raw === "string" && LOBBY_ID_RE.test(raw);
}

export function isValidEmojiKey(raw: unknown): raw is string {
  return typeof raw === "string" && EMOJI_KEY_RE.test(raw);
}

export function isValidArena(raw: unknown): raw is Arena {
  return typeof raw === "string" && (VALID_ARENAS as readonly string[]).includes(raw);
}

export function isValidVisibility(raw: unknown): raw is Visibility {
  return typeof raw === "string" && (VALID_VISIBILITIES as readonly string[]).includes(raw);
}

export function isValidMaxPlayers(raw: unknown): raw is number {
  return typeof raw === "number" && Number.isInteger(raw) && raw >= MIN_PLAYERS && raw <= MAX_PLAYERS;
}

export class SlidingWindowRateLimiter {
  private readonly maxPerWindow: number;
  private readonly windowMs: number;
  private readonly buckets = new Map<string, number[]>();

  constructor(maxPerWindow = MAX_MESSAGES_PER_SEC, windowMs = 1000) {
    this.maxPerWindow = maxPerWindow;
    this.windowMs = windowMs;
  }

  allow(key: string, nowMs: number): boolean {
    let timestamps = this.buckets.get(key);
    if (!timestamps) {
      timestamps = [];
      this.buckets.set(key, timestamps);
    }
    const cutoff = nowMs - this.windowMs;
    while (timestamps.length > 0 && timestamps[0] <= cutoff) {
      timestamps.shift();
    }
    if (timestamps.length >= this.maxPerWindow) {
      return false;
    }
    timestamps.push(nowMs);
    return true;
  }

  delete(key: string): void {
    this.buckets.delete(key);
  }
}

export class EmojiRateLimiter {
  private readonly cooldownMs: number;
  private readonly lastSent = new Map<string, number>();

  constructor(cooldownMs = EMOJI_COOLDOWN_MS) {
    this.cooldownMs = cooldownMs;
  }

  allow(key: string, nowMs: number): boolean {
    const prev = this.lastSent.get(key);
    if (prev !== undefined && nowMs - prev < this.cooldownMs) {
      return false;
    }
    this.lastSent.set(key, nowMs);
    return true;
  }

  delete(key: string): void {
    this.lastSent.delete(key);
  }
}

export function recordPingSample(samples: number[], rttMs: number): number {
  const clamped = Math.max(0, Math.round(rttMs));
  samples.push(clamped);
  while (samples.length > PING_WINDOW_SIZE) {
    samples.shift();
  }
  return computeMedianPing(samples);
}

export function computeMedianPing(samples: readonly number[]): number {
  if (samples.length === 0) return 0;
  const sorted = [...samples].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 1) {
    return sorted[mid];
  }
  return Math.round((sorted[mid - 1] + sorted[mid]) / 2);
}

export interface AbuseTrackerOptions {
  maxCreatePerMinPerIp?: number;
  maxOpenLobbiesPerIp?: number;
  maxTotalOpenLobbies?: number;
  maxWsPerIp?: number;
  createWindowMs?: number;
}

export class AbuseTracker {
  private readonly createLimiter: SlidingWindowRateLimiter;
  private readonly maxOpenLobbiesPerIp: number;
  private readonly maxTotalOpenLobbies: number;
  private readonly maxWsPerIp: number;

  // lobbyId -> ipHash (in-memory only, never persisted)
  private readonly lobbyOwner = new Map<string, string>();
  // ipHash -> Set<lobbyId>
  private readonly ipLobbies = new Map<string, Set<string>>();
  // connId -> ipHash
  private readonly wsOwner = new Map<string, string>();
  // connId -> last heartbeat timestamp (ms)
  private readonly wsTimestamps = new Map<string, number>();
  // ipHash -> Set<connId>
  private readonly ipWs = new Map<string, Set<string>>();

  constructor(opts: AbuseTrackerOptions = {}) {
    this.createLimiter = new SlidingWindowRateLimiter(
      opts.maxCreatePerMinPerIp ?? MAX_LOBBIES_CREATE_PER_MIN_PER_IP,
      opts.createWindowMs ?? LOBBY_CREATE_WINDOW_MS
    );
    this.maxOpenLobbiesPerIp = opts.maxOpenLobbiesPerIp ?? MAX_OPEN_LOBBIES_PER_IP;
    this.maxTotalOpenLobbies = opts.maxTotalOpenLobbies ?? MAX_TOTAL_OPEN_LOBBIES;
    this.maxWsPerIp = opts.maxWsPerIp ?? MAX_WS_CONNS_PER_IP;
  }

  reserveLobby(
    ipHash: string,
    lobbyId: string,
    totalKnownLobbies: number,
    nowMs: number
  ): { ok: true } | { ok: false; code: "rate"; msg: string } {
    const effectiveTotal = Math.max(totalKnownLobbies, this.lobbyOwner.size);
    if (effectiveTotal >= this.maxTotalOpenLobbies) {
      return { ok: false, code: "rate", msg: "Sunucu lobi kapasitesi dolu" };
    }
    const owned = this.ipLobbies.get(ipHash);
    if (owned && owned.size >= this.maxOpenLobbiesPerIp) {
      return { ok: false, code: "rate", msg: `Aynı anda en fazla ${this.maxOpenLobbiesPerIp} açık lobi oluşturabilirsiniz` };
    }
    if (!this.createLimiter.allow(ipHash, nowMs)) {
      return { ok: false, code: "rate", msg: "Dakikalık lobi oluşturma sınırı aşıldı" };
    }

    this.lobbyOwner.set(lobbyId, ipHash);
    let set = this.ipLobbies.get(ipHash);
    if (!set) {
      set = new Set();
      this.ipLobbies.set(ipHash, set);
    }
    set.add(lobbyId);
    return { ok: true };
  }

  releaseLobby(lobbyId: string): void {
    const ipHash = this.lobbyOwner.get(lobbyId);
    if (!ipHash) return;
    this.lobbyOwner.delete(lobbyId);
    const set = this.ipLobbies.get(ipHash);
    if (set) {
      set.delete(lobbyId);
      if (set.size === 0) this.ipLobbies.delete(ipHash);
    }
  }

  pruneLobbiesNotIn(activeIds: ReadonlySet<string>): void {
    for (const id of [...this.lobbyOwner.keys()]) {
      if (!activeIds.has(id)) {
        this.releaseLobby(id);
      }
    }
  }

  acquireWs(
    ipHash: string,
    connId: string,
    nowMs = Date.now()
  ): { ok: true } | { ok: false; code: "rate"; msg: string } {
    this.pruneExpiredWs(nowMs);
    if (this.wsOwner.has(connId)) {
      this.wsTimestamps.set(connId, nowMs);
      return { ok: true };
    }
    const existing = this.ipWs.get(ipHash);
    if (existing && existing.size >= this.maxWsPerIp) {
      return {
        ok: false,
        code: "rate",
        msg: `IP başına en fazla ${this.maxWsPerIp} WebSocket bağlantısı açılabilir`,
      };
    }
    this.wsOwner.set(connId, ipHash);
    this.wsTimestamps.set(connId, nowMs);
    let set = this.ipWs.get(ipHash);
    if (!set) {
      set = new Set();
      this.ipWs.set(ipHash, set);
    }
    set.add(connId);
    return { ok: true };
  }

  releaseWs(connId: string): void {
    const ipHash = this.wsOwner.get(connId);
    this.wsTimestamps.delete(connId);
    if (!ipHash) return;
    this.wsOwner.delete(connId);
    const set = this.ipWs.get(ipHash);
    if (set) {
      set.delete(connId);
      if (set.size === 0) this.ipWs.delete(ipHash);
    }
  }

  heartbeatWs(connIds: readonly string[], nowMs = Date.now()): number {
    for (const connId of connIds) {
      if (this.wsOwner.has(connId)) {
        this.wsTimestamps.set(connId, nowMs);
      }
    }
    return this.pruneExpiredWs(nowMs);
  }

  pruneExpiredWs(nowMs: number, ttlMs = WS_QUOTA_TTL_MS): number {
    let pruned = 0;
    for (const [connId, ts] of [...this.wsTimestamps.entries()]) {
      if (nowMs - ts >= ttlMs) {
        this.releaseWs(connId);
        pruned += 1;
      }
    }
    return pruned;
  }

  get openLobbyCount(): number {
    return this.lobbyOwner.size;
  }

  get activeWsCount(): number {
    return this.wsOwner.size;
  }
}
