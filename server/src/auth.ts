// Pure authentication, password hashing (SHA-256 + per-lobby salt), invite codes, and host key utilities.
// Uses standard Web Crypto API (available in both Node.js and Cloudflare Workers).

import type { Visibility } from "./limits.js";

export const PBKDF2_ITERATIONS = 60_000;

const BASE_INVITE_URL = "https://games.selcukdinc.dev/games/bug-bash-arena/";
const ALNUM_LOWER = "abcdefghijklmnopqrstuvwxyz0123456789";
const ALNUM_MIXED = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";

const ALLOWED_PREVIEW_ORIGIN_RE = /^https:\/\/[a-z0-9-]+\.selcukdinc2508\.workers\.dev$/;
const ALLOWED_LOCAL_ORIGIN_RE = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;
const ALLOWED_PREVIEW_HOST_RE = /^[a-z0-9-]+\.selcukdinc2508\.workers\.dev$/;

export function isAllowedOrigin(origin: string | null | undefined): boolean {
  if (!origin) return false;
  return (
    origin === "https://games.selcukdinc.dev" ||
    ALLOWED_PREVIEW_ORIGIN_RE.test(origin) ||
    ALLOWED_LOCAL_ORIGIN_RE.test(origin)
  );
}

// Yalnız yerel geliştirmede (`wrangler dev --var ALLOW_LAN_ORIGIN:1`): aynı Wi-Fi'daki telefon http://<yerel IP>:port
// kökeninden gelir. Canlıda değişken tanımlı değildir, kural kapalıdır.
const LAN_ORIGIN_RE = /^http:\/\/(10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})(:\d+)?$/;

export function isLanDevOrigin(origin: string | null | undefined, allowLan: string | undefined): boolean {
  return allowLan === "1" && !!origin && LAN_ORIGIN_RE.test(origin);
}

export function isAllowedHost(hostname: string | null | undefined): boolean {
  if (!hostname) return false;
  return (
    hostname === "games.selcukdinc.dev" ||
    hostname === "localhost" ||
    hostname === "127.0.0.1" ||
    ALLOWED_PREVIEW_HOST_RE.test(hostname)
  );
}

export function checkApiOrigin(params: {
  origin: string | null;
  pathname: string;
  method: string;
  secFetchSite?: string | null;
  hostname?: string | null;
  protocol?: string | null;
}): boolean {
  if (params.origin) {
    if (isAllowedOrigin(params.origin)) return true;
    // In local `wrangler dev` (HTTP), Miniflare rewrites local Origin to http://games.selcukdinc.dev
    if (params.protocol === "http:" && params.origin === "http://games.selcukdinc.dev") {
      return true;
    }
    return false;
  }
  // Health checks (uptime probes / curl) do not require Origin
  if (params.method === "GET" && params.pathname === "/api/health") {
    return true;
  }
  // Browsers may omit Origin on same-origin GET fetch(); allow when Sec-Fetch-Site confirms same-origin on an allowed host
  if (
    params.method === "GET" &&
    params.secFetchSite === "same-origin" &&
    isAllowedHost(params.hostname)
  ) {
    return true;
  }
  return false;
}

function randomBytes(length: number): Uint8Array {
  const buf = new Uint8Array(length);
  crypto.getRandomValues(buf);
  return buf;
}

export function bytesToHex(bytes: Uint8Array): string {
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    out += bytes[i].toString(16).padStart(2, "0");
  }
  return out;
}

function randomChars(alphabet: string, length: number): string {
  const bytes = randomBytes(length);
  let out = "";
  for (let i = 0; i < length; i++) {
    out += alphabet[bytes[i] % alphabet.length];
  }
  return out;
}

export function generateLobbyId(): string {
  return randomChars(ALNUM_LOWER, 8);
}

export function generateInviteCode(): string {
  return randomChars(ALNUM_MIXED, 12);
}

export function generateHostKey(): string {
  return bytesToHex(randomBytes(24));
}

export function generateSalt(): string {
  return bytesToHex(randomBytes(16));
}

function hexToBytes(hex: string): Uint8Array | null {
  if (hex.length === 0 || hex.length % 2 !== 0 || !/^[0-9a-fA-F]+$/.test(hex)) {
    return null;
  }
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

export async function hashPassword(
  password: string,
  salt: string,
  iterations = PBKDF2_ITERATIONS
): Promise<string> {
  const encoder = new TextEncoder();
  const saltBytes = hexToBytes(salt) ?? encoder.encode(salt);
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    encoder.encode(password),
    "PBKDF2",
    false,
    ["deriveBits"]
  );
  const derived = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      hash: "SHA-256",
      salt: saltBytes,
      iterations,
    },
    keyMaterial,
    256
  );
  return bytesToHex(new Uint8Array(derived));
}

export async function hashIp(ip: string, salt = "gdg-games-ip-v1"): Promise<string> {
  const data = new TextEncoder().encode(`${salt}:${ip}`);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest)).slice(0, 32);
}

export function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export async function verifyPassword(
  password: string,
  salt: string,
  expectedHash: string
): Promise<boolean> {
  const computed = await hashPassword(password, salt);
  return timingSafeEqual(computed, expectedHash);
}

export function buildInviteUrl(lobbyId: string, inviteCode: string): string {
  return `${BASE_INVITE_URL}?join=${encodeURIComponent(lobbyId)}&invite=${encodeURIComponent(inviteCode)}`;
}

export interface JoinAuthParams {
  visibility: Visibility;
  passwordHash: string | null;
  passwordSalt: string | null;
  inviteCode: string;
  hostKey: string;
  providedPassword?: string | null;
  providedInvite?: string | null;
  providedHostKey?: string | null;
}

export async function checkJoinAuth(
  params: JoinAuthParams
): Promise<{ ok: true; isHost: boolean } | { ok: false; code: "bad_password"; msg: string }> {
  const isHost =
    typeof params.providedHostKey === "string" &&
    params.providedHostKey.length > 0 &&
    timingSafeEqual(params.providedHostKey, params.hostKey);

  if (params.visibility === "public") {
    return { ok: true, isHost };
  }

  // Private lobby: host_key, valid invite code, or valid password grants access.
  if (isHost) {
    return { ok: true, isHost: true };
  }

  if (
    typeof params.providedInvite === "string" &&
    params.providedInvite.length > 0 &&
    timingSafeEqual(params.providedInvite, params.inviteCode)
  ) {
    return { ok: true, isHost: false };
  }

  if (
    params.passwordHash &&
    params.passwordSalt &&
    typeof params.providedPassword === "string" &&
    params.providedPassword.length > 0
  ) {
    const valid = await verifyPassword(
      params.providedPassword,
      params.passwordSalt,
      params.passwordHash
    );
    if (valid) {
      return { ok: true, isHost: false };
    }
  }

  return { ok: false, code: "bad_password", msg: "Geçersiz parola veya davet kodu" };
}
