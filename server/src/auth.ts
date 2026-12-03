// Pure authentication, password hashing (SHA-256 + per-lobby salt), invite codes, and host key utilities.
// Uses standard Web Crypto API (available in both Node.js and Cloudflare Workers).

import type { Visibility } from "./limits.js";

const BASE_INVITE_URL = "https://games.selcukdinc.dev/games/bug-bash-arena/";
const ALNUM_LOWER = "abcdefghijklmnopqrstuvwxyz0123456789";
const ALNUM_MIXED = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";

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

export async function hashPassword(password: string, salt: string): Promise<string> {
  const data = new TextEncoder().encode(`${salt}:${password}`);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest));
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
