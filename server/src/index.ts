// Cloudflare Worker entrypoint for gdg-games online lobby server (NETWORK.md v1).
// Handles /api/* routes and delegates everything else to static ASSETS.

import {
  buildInviteUrl,
  checkApiOrigin,
  isLanDevOrigin,
  generateHostKey,
  generateInviteCode,
  generateLobbyId,
  generateSalt,
  hashIp,
  hashPassword,
  isAllowedOrigin,
} from "./auth.js";
import {
  DEFAULT_MODIFIERS,
  DEFAULT_TRANSPORT_ORDER,
  PROTOCOL_VERSION,
  isValidArena,
  isValidLobbyId,
  isValidMaxPlayers,
  isValidVisibility,
  sanitizeLobbyName,
  validateModifiers,
  validateTransportOrder,
} from "./limits.js";
import type { LobbyConfig } from "./lobby_state.js";

export { LobbyIndex } from "./lobby_index.js";
export { LobbyRoom } from "./lobby_room.js";

export interface Env {
  ASSETS: Fetcher;
  LOBBY_INDEX: DurableObjectNamespace;
  LOBBY_ROOM: DurableObjectNamespace;
  SERVER_VERSION?: string;
  /** Yalnız `wrangler dev --var ALLOW_LAN_ORIGIN:1`: yerel ağdaki telefon (http://<yerel IP>) */
  ALLOW_LAN_ORIGIN?: string;
  TURN_KEY_ID?: string;
  TURN_KEY_API_TOKEN?: string;
}

async function getClientIpHash(request: Request): Promise<string> {
  const cfIp = request.headers.get("CF-Connecting-IP");
  const xff = request.headers.get("X-Forwarded-For")?.split(",")[0]?.trim();
  const rawIp = cfIp || xff || "local";
  return hashIp(rawIp);
}

function getCorsHeaders(request: Request): Record<string, string> {
  const origin = request.headers.get("Origin");
  if (!isAllowedOrigin(origin)) return {};
  return {
    "Access-Control-Allow-Origin": origin!,
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
    Vary: "Origin",
  };
}

function jsonResponse(
  body: unknown,
  request: Request,
  status = 200
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      ...getCorsHeaders(request),
    },
  });
}

async function handleCreateLobby(request: Request, env: Env): Promise<Response> {
  let rawText: string;
  try {
    rawText = await request.text();
  } catch {
    return jsonResponse({ error: "bad_msg", msg: "Gövde okunamadı" }, request, 400);
  }
  if (rawText.length > 4096) {
    return jsonResponse({ error: "bad_msg", msg: "İstek gövdesi çok büyük" }, request, 400);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = JSON.parse(rawText);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return jsonResponse({ error: "bad_msg", msg: "Geçersiz JSON gövdesi" }, request, 400);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "bad_msg", msg: "Geçersiz JSON" }, request, 400);
  }

  const name = sanitizeLobbyName(body.name);
  if (!name) {
    return jsonResponse({ error: "bad_msg", msg: "Lobi adı 1–24 karakter olmalı" }, request, 400);
  }
  if (!isValidVisibility(body.visibility)) {
    return jsonResponse({ error: "bad_msg", msg: "visibility public veya private olmalı" }, request, 400);
  }
  if (typeof body.listed !== "boolean") {
    return jsonResponse({ error: "bad_msg", msg: "listed boolean olmalı" }, request, 400);
  }
  if (!isValidMaxPlayers(body.max_players)) {
    return jsonResponse({ error: "bad_msg", msg: "max_players 2..4 arası olmalı" }, request, 400);
  }
  if (!isValidArena(body.arena)) {
    return jsonResponse({ error: "bad_msg", msg: "geçersiz arena anahtarı" }, request, 400);
  }
  if (typeof body.fill_bots !== "boolean") {
    return jsonResponse({ error: "bad_msg", msg: "fill_bots boolean olmalı" }, request, 400);
  }
  let lanOnly = false;
  if (body.lan_only !== undefined) {
    if (typeof body.lan_only !== "boolean") {
      return jsonResponse({ error: "bad_msg", msg: "lan_only boolean olmalı" }, request, 400);
    }
    lanOnly = body.lan_only;
  }
  let transportOrder = [...DEFAULT_TRANSPORT_ORDER];
  if (body.transport_order !== undefined) {
    const parsedOrder = validateTransportOrder(body.transport_order);
    if (!parsedOrder) {
      return jsonResponse({ error: "bad_msg", msg: "Geçersiz bağlantı öncelik listesi" }, request, 400);
    }
    transportOrder = parsedOrder;
  }
  let modifiers = { ...DEFAULT_MODIFIERS };
  if (body.modifiers !== undefined) {
    const parsedMods = validateModifiers(body.modifiers);
    if (!parsedMods) {
      return jsonResponse({ error: "bad_msg", msg: "Geçersiz oyun modifikatörleri" }, request, 400);
    }
    modifiers = parsedMods;
  }

  let passwordHash: string | null = null;
  let passwordSalt: string | null = null;
  if (body.password !== undefined && body.password !== null) {
    if (typeof body.password !== "string" || body.password.length > 128) {
      return jsonResponse({ error: "bad_msg", msg: "Geçersiz parola" }, request, 400);
    }
    if (body.visibility === "private" && body.password.length > 0) {
      passwordSalt = generateSalt();
      passwordHash = await hashPassword(body.password, passwordSalt);
    }
  }

  const id = generateLobbyId();
  const inviteCode = generateInviteCode();
  const hostKey = generateHostKey();

  const ipHash = await getClientIpHash(request);
  const indexStub = env.LOBBY_INDEX.get(env.LOBBY_INDEX.idFromName("global"));
  const reserveResp = await indexStub.fetch("https://lobby-index/reserve-lobby", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ ip_hash: ipHash, lobby_id: id }),
  });
  if (!reserveResp.ok) {
    const errBody = await reserveResp.json().catch(() => ({ error: "rate", msg: "Lobi oluşturma sınırı aşıldı" }));
    return jsonResponse(errBody, request, reserveResp.status);
  }

  const config: LobbyConfig = {
    id,
    name,
    visibility: body.visibility,
    listed: body.listed,
    password_hash: passwordHash,
    password_salt: passwordSalt,
    invite_code: inviteCode,
    host_key: hostKey,
    max_players: body.max_players,
    arena: body.arena,
    fill_bots: body.fill_bots,
    lan_only: lanOnly,
    creator_ip_hash: ipHash,
    transport_order: transportOrder,
    modifiers,
  };

  try {
    const roomStub = env.LOBBY_ROOM.get(env.LOBBY_ROOM.idFromName(id));
    await roomStub.fetch("https://lobby-room/init", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(config),
    });
  } catch (err) {
    await indexStub.fetch(`https://lobby-index/remove/${encodeURIComponent(id)}`, {
      method: "DELETE",
    });
    throw err;
  }

  return jsonResponse(
    {
      id,
      invite_code: inviteCode,
      invite_url: buildInviteUrl(id, inviteCode),
      host_key: hostKey,
    },
    request,
    201
  );
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    // Static assets for anything outside /api/*
    if (!url.pathname.startsWith("/api/")) {
      return env.ASSETS.fetch(request);
    }

    // Enforce allowed Origin on all /api/* endpoints (workers_dev is enabled)
    const originAllowed = isLanDevOrigin(request.headers.get("Origin"), env.ALLOW_LAN_ORIGIN) || checkApiOrigin({
      origin: request.headers.get("Origin"),
      pathname: url.pathname,
      method: request.method,
      secFetchSite: request.headers.get("Sec-Fetch-Site"),
      hostname: url.hostname,
      protocol: url.protocol,
    });
    if (!originAllowed) {
      return jsonResponse({ error: "forbidden", msg: "İzin verilmeyen Origin" }, request, 403);
    }

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: getCorsHeaders(request) });
    }

    // GET /api/health
    if (request.method === "GET" && url.pathname === "/api/health") {
      return jsonResponse({ ok: true, version: env.SERVER_VERSION || PROTOCOL_VERSION }, request);
    }

    // GET /api/lobbies
    if (request.method === "GET" && url.pathname === "/api/lobbies") {
      const ipHash = await getClientIpHash(request);
      const indexStub = env.LOBBY_INDEX.get(env.LOBBY_INDEX.idFromName("global"));
      const resp = await indexStub.fetch(`https://lobby-index/list?ip_hash=${encodeURIComponent(ipHash)}`);
      const data = await resp.json();
      return jsonResponse(data, request);
    }

    // POST /api/lobbies
    if (request.method === "POST" && url.pathname === "/api/lobbies") {
      return handleCreateLobby(request, env);
    }

    // GET /api/lobbies/:id/ws
    const wsMatch = url.pathname.match(/^\/api\/lobbies\/([^/]+)\/ws$/);
    if (wsMatch) {
      if (request.method !== "GET") {
        return jsonResponse({ error: "bad_msg", msg: "Yalnız GET desteklenir" }, request, 405);
      }
      const lobbyId = decodeURIComponent(wsMatch[1]);
      if (!isValidLobbyId(lobbyId)) {
        if (request.headers.get("Upgrade")?.toLowerCase() === "websocket") {
          const pair = new WebSocketPair();
          pair[1].accept();
          pair[1].send(JSON.stringify({ t: "err", code: "not_found", msg: "Lobi bulunamadı" }));
          pair[1].close(4004, "not_found");
          return new Response(null, { status: 101, webSocket: pair[0] });
        }
        return jsonResponse({ error: "not_found", msg: "Lobi bulunamadı" }, request, 404);
      }
      const roomStub = env.LOBBY_ROOM.get(env.LOBBY_ROOM.idFromName(lobbyId));
      const forwardUrl = new URL("https://lobby-room/ws");
      forwardUrl.search = url.search;
      const ipHash = await getClientIpHash(request);
      const forwardHeaders = new Headers(request.headers);
      forwardHeaders.set("x-client-ip-hash", ipHash);
      return roomStub.fetch(new Request(forwardUrl.toString(), { method: request.method, headers: forwardHeaders }));
    }

    // GET /api/lobbies/:id
    const lobbyMatch = url.pathname.match(/^\/api\/lobbies\/([^/]+)$/);
    if (lobbyMatch && request.method === "GET") {
      const lobbyId = decodeURIComponent(lobbyMatch[1]);
      if (!isValidLobbyId(lobbyId)) {
        return jsonResponse({ error: "not_found", msg: "Lobi bulunamadı" }, request, 404);
      }
      const roomStub = env.LOBBY_ROOM.get(env.LOBBY_ROOM.idFromName(lobbyId));
      const resp = await roomStub.fetch("https://lobby-room/summary");
      const data = await resp.json();
      return jsonResponse(data, request, resp.status);
    }

    return jsonResponse({ error: "not_found", msg: "Uç nokta bulunamadı" }, request, 404);
  },
};
