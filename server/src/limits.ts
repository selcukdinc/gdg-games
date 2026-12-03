// Pure protocol limits, validation, rate limiting, and ping median utilities.
// No Cloudflare Workers runtime dependencies.

export const PROTOCOL_VERSION = "1.0.0";

export const MAX_MESSAGE_BYTES = 2048;
export const MAX_MESSAGES_PER_SEC = 40;
export const WS_CLOSE_RATE_LIMIT = 4008;

export const EMOJI_COOLDOWN_MS = 1000;
export const EMOJI_KEY_RE = /^[a-z0-9_]{1,24}$/;

export const MIN_PLAYER_NAME_LEN = 2;
export const MAX_PLAYER_NAME_LEN = 16;
export const MAX_LOBBY_NAME_LEN = 24;

export const MIN_PLAYERS = 2;
export const MAX_PLAYERS = 4;

export const IDLE_TIMEOUT_MS = 10 * 60 * 1000; // 10 minutes
export const FRAME_INTERVAL_MS = 50; // 20 frames/s
export const PING_INTERVAL_MS = 1000; // 1 s
export const PING_WINDOW_SIZE = 5;

export const TICK_RATE = 60;
export const TICKS_PER_FRAME = 3;
export const INPUT_DELAY = 2;

export const VALID_ARENAS = ["hackathon", "campus"] as const;
export type Arena = (typeof VALID_ARENAS)[number];

export const VALID_VISIBILITIES = ["public", "private"] as const;
export type Visibility = (typeof VALID_VISIBILITIES)[number];

export type ErrCode =
  | "bad_password"
  | "full"
  | "not_found"
  | "not_host"
  | "rate"
  | "bad_msg"
  | "desync";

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
