// LobbyRoom Durable Object (SQLite-backed, WebSocket Hibernation API).
// Manages a single lobby's waiting room, auth, ping/RTT, emoji relay, lockstep frames, and idle timeout.

import { TurnCredentialCache, type TurnEnv } from "./turn.js";
import { DurableObject } from "cloudflare:workers";
import { checkJoinAuth, generateSalt, hashPassword } from "./auth.js";
import { FrameBuffer, validateFrameCmds, type CatchupLeftEvent } from "./frame.js";
import {
  AUTH_TIMEOUT_MS,
  AVATAR_COOLDOWN_MS,
  DEFAULT_TRANSPORT_ORDER,
  EmojiRateLimiter,
  FRAME_INTERVAL_MS,
  IDLE_TIMEOUT_MS,
  MAX_MESSAGES_PER_SEC,
  MSG_RATE_WINDOW_SEC,
  PING_INTERVAL_MS,
  SlidingWindowRateLimiter,
  WS_CLOSE_AUTH,
  WS_CLOSE_RATE_LIMIT,
  WS_CLOSE_TOO_LATE,
  isMessageWithinAvatarLimit,
  isMessageWithinSigLimit,
  isSigPairAllowed,
  validateSigMessage,
  validateModifiers,
  validateTransportOrder,
  SIG_MAX_PER_WINDOW,
  SIG_WINDOW_MS,
  parseDirectStart,
  isMessageWithinSizeLimit,
  isValidArena,
  isValidClientId,
  isValidEmojiKey,
  isValidMaxPlayers,
  isValidVisibility,
  sanitizePlayerName,
  validateAvatarData,
  type ErrCode,
  CATCHUP_CHUNK_FRAMES,
} from "./limits.js";
import {
  LobbyStateMachine,
  type LobbyConfig,
  type SettingsPatch,
} from "./lobby_state.js";

export interface RoomEnv extends TurnEnv {
  LOBBY_INDEX: DurableObjectNamespace;
}

interface WsAttachment {
  client_id: string;
  conn_id: string;
  name: string;
  slot: number;
  host: boolean;
  authenticated: boolean;
  requested_from_f?: number;
}

interface PendingPing {
  n: number;
  sentAt: number;
}

const ALARM_THROTTLE_MS = 30_000;

export class LobbyRoom extends DurableObject<RoomEnv> {
  private machine: LobbyStateMachine | null = null;
  private frameBuffer: FrameBuffer | null = null;
  /** T-74: P2P maçta kare akışı ev sahibindedir; DO kare zamanlayıcısı çalışmaz. */
  private p2pMatch = false;
  private frameTimer: ReturnType<typeof setInterval> | null = null;
  private pingTimer: ReturnType<typeof setInterval> | null = null;

  private readonly socketsByClientId = new Map<string, WebSocket>();
  private readonly rematchVoters = new Set<number>();
  private hadPlayers = false;
  private emptyCleanupTimer: ReturnType<typeof setTimeout> | null = null;
  private readonly turnCache = new TurnCredentialCache();
  private readonly pendingAuthTimers = new Map<WebSocket, ReturnType<typeof setTimeout>>();
  // 3 sn pencere: ort. 40 msg/sn, ama ~1,2 sn ağ takılmasından sonra biriken `in` patlamasını tolere eder (T-58c)
  private readonly msgRateLimiter = new SlidingWindowRateLimiter(MAX_MESSAGES_PER_SEC * MSG_RATE_WINDOW_SEC, MSG_RATE_WINDOW_SEC * 1000);
  private readonly emojiRateLimiter = new EmojiRateLimiter();
  private readonly avatarRateLimiter = new EmojiRateLimiter(AVATAR_COOLDOWN_MS);
  private readonly sigRateLimiter = new SlidingWindowRateLimiter(SIG_MAX_PER_WINDOW, SIG_WINDOW_MS);
  private readonly pendingPings = new Map<string, PendingPing>();

  private pingSeq = 0;
  private lastActivityMs = Date.now();
  private lastAlarmPersistMs = 0;

  constructor(ctx: DurableObjectState, env: RoomEnv) {
    super(ctx, env);
    this.ctx.blockConcurrencyWhile(async () => {
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS kv (
          k TEXT PRIMARY KEY,
          v TEXT NOT NULL
        )
      `);
      this.restoreFromStorage();
    });
  }

  private kvGet(key: string): string | null {
    const rows = this.ctx.storage.sql
      .exec("SELECT v FROM kv WHERE k = ?", key)
      .toArray() as unknown as Array<{ v: string }>;
    return rows.length > 0 ? rows[0].v : null;
  }

  private kvSet(key: string, value: string): void {
    this.ctx.storage.sql.exec(
      "INSERT INTO kv (k, v) VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v",
      key,
      value
    );
  }

  private restoreFromStorage(): void {
    const configRaw = this.kvGet("config");
    if (!configRaw) return;
    const config = JSON.parse(configRaw) as LobbyConfig;
    this.machine = new LobbyStateMachine(config);

    const lastActRaw = this.kvGet("last_activity_ms");
    if (lastActRaw) {
      this.lastActivityMs = Number(lastActRaw) || Date.now();
    }

    // Rehydrate hibernated WebSockets
    const sockets = this.ctx.getWebSockets();
    for (const ws of sockets) {
      const att = ws.deserializeAttachment() as WsAttachment | null;
      if (!att || !att.client_id || att.authenticated === false) continue;
      this.machine.addPlayer(att.client_id, att.name, att.host);
      this.socketsByClientId.set(att.client_id, ws);
    }

    if (this.socketsByClientId.size > 0) {
      this.hadPlayers = true;
      this.ensurePingTimer();
    }
  }

  private persistConfig(): void {
    if (!this.machine) return;
    this.kvSet("config", JSON.stringify(this.machine.config));
  }

  private async touchActivity(forceAlarm = false): Promise<void> {
    const now = Date.now();
    this.lastActivityMs = now;
    if (forceAlarm || now - this.lastAlarmPersistMs >= ALARM_THROTTLE_MS) {
      this.lastAlarmPersistMs = now;
      this.kvSet("last_activity_ms", String(now));
      await this.ctx.storage.setAlarm(now + IDLE_TIMEOUT_MS);
    }
  }

  private async syncIndex(): Promise<void> {
    if (!this.machine) return;
    if (
      this.hadPlayers &&
      this.machine.connectedCount === 0 &&
      this.socketsByClientId.size === 0 &&
      !this.machine.hasPendingGrace()
    ) {
      this.stopFrameTimer();
      this.frameBuffer = null;
      this.p2pMatch = false;
      this.rematchVoters.clear();
      if (this.machine.state === "playing") {
        this.machine.endMatch();
      }
      await this.removeFromIndex(this.machine.config.id);
      return;
    }
    const summary = this.machine.toSummary();
    const indexStub = this.env.LOBBY_INDEX.get(this.env.LOBBY_INDEX.idFromName("global"));
    await indexStub.fetch("https://lobby-index/upsert", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(summary),
    });
  }

  private scheduleEmptyGraceCleanup(): void {
    if (this.emptyCleanupTimer !== null) {
      clearTimeout(this.emptyCleanupTimer);
      this.emptyCleanupTimer = null;
    }
    this.emptyCleanupTimer = setTimeout(() => {
      this.emptyCleanupTimer = null;
      if (!this.machine) return;
      if (this.socketsByClientId.size > 0 || this.machine.connectedCount > 0) return;
      const grace = this.machine.checkGraceTimeouts(Date.now());
      if (grace.matchEnded || !this.machine.hasPendingGrace()) {
        this.stopFrameTimer();
        this.frameBuffer = null;
        this.p2pMatch = false;
        this.rematchVoters.clear();
        void this.syncIndex();
      }
    }, 10_500);
  }

  private async removeFromIndex(lobbyId: string): Promise<void> {
    const indexStub = this.env.LOBBY_INDEX.get(this.env.LOBBY_INDEX.idFromName("global"));
    await indexStub.fetch(`https://lobby-index/remove/${encodeURIComponent(lobbyId)}`, {
      method: "DELETE",
    });
  }

  private async acquireWsSlot(ipHash: string, connId: string): Promise<{ ok: true } | { ok: false; msg: string }> {
    const indexStub = this.env.LOBBY_INDEX.get(this.env.LOBBY_INDEX.idFromName("global"));
    const resp = await indexStub.fetch("https://lobby-index/ws-acquire", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ ip_hash: ipHash, conn_id: connId }),
    });
    if (!resp.ok) {
      const data = (await resp.json().catch(() => ({}))) as { msg?: string };
      return { ok: false, msg: data.msg || "WebSocket bağlantı sınırı aşıldı" };
    }
    return { ok: true };
  }

  private async releaseWsSlot(connId: string | undefined): Promise<void> {
    if (!connId) return;
    const indexStub = this.env.LOBBY_INDEX.get(this.env.LOBBY_INDEX.idFromName("global"));
    await indexStub.fetch("https://lobby-index/ws-release", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ conn_id: connId }),
    });
  }

  private async heartbeatWsSlots(): Promise<void> {
    const connIds: string[] = [];
    for (const ws of this.socketsByClientId.values()) {
      const att = ws.deserializeAttachment() as WsAttachment | null;
      if (att?.conn_id) connIds.push(att.conn_id);
    }
    const indexStub = this.env.LOBBY_INDEX.get(this.env.LOBBY_INDEX.idFromName("global"));
    await indexStub.fetch("https://lobby-index/ws-heartbeat", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ conn_ids: connIds }),
    });
  }

  private sendJson(ws: WebSocket, payload: unknown): void {
    try {
      ws.send(JSON.stringify(payload));
    } catch {
      // Ignore send errors on closing sockets
    }
  }

  private sendErr(ws: WebSocket, code: ErrCode, msg: string): void {
    this.sendJson(ws, { t: "err", code, msg });
  }

  private broadcast(payload: unknown, excludeClientId?: string): void {
    const raw = JSON.stringify(payload);
    for (const [cid, ws] of this.socketsByClientId.entries()) {
      if (excludeClientId && cid === excludeClientId) continue;
      try {
        ws.send(raw);
      } catch {
        // Ignore broken sockets
      }
    }
  }

  private broadcastLobbyState(excludeClientId?: string): void {
    if (!this.machine) return;
    for (const [cid, ws] of this.socketsByClientId.entries()) {
      if (excludeClientId && cid === excludeClientId) continue;
      const player = this.machine.getPlayer(cid);
      const isHost = Boolean(player?.host);
      this.sendJson(ws, {
        t: "lobby",
        ...this.machine.toLobbyState(isHost),
      });
    }
  }

  private ensurePingTimer(): void {
    if (this.pingTimer !== null) return;
    this.pingTimer = setInterval(() => {
      if (this.socketsByClientId.size === 0 || !this.machine) {
        this.stopPingTimer();
        return;
      }
      this.pingSeq += 1;
      const inP2pMatch = this.p2pMatch && this.machine.state === "playing";
      if (!inP2pMatch || this.pingSeq % 8 === 0) {
        const n = this.pingSeq;
        const now = Date.now();
        for (const [cid, ws] of this.socketsByClientId.entries()) {
          this.pendingPings.set(cid, { n, sentAt: now });
          this.sendJson(ws, { t: "ping", n });
        }
      }
      // T-74: P2P maçta kare zamanlayıcısı yok; kopuş toleransı burada (1 sn) işlenir.
      // T-80: P2P maçta bot devrine ev sahibi karar verir (30 sn); DO slotu süresiz ayırır, yalnız herkes gidince maçı bitirir.
      if (inP2pMatch && this.machine.connectedCount === 0) {
        this.machine.endMatch();
        this.p2pMatch = false;
        void this.syncIndex();
      }
      // P2P/LAN maç sırasında WS lobi yayınını 8 sn'ye düşür (mobilde 1 Hz JSON yükü oluşturmasın)
      if (!inP2pMatch || this.pingSeq % 8 === 0) {
        this.broadcastLobbyState();
      }
      // Heartbeat LobbyIndex every 60s so active lobbies and WS quota entries stay fresh
      if (this.pingSeq % 60 === 0) {
        void this.syncIndex();
        void this.heartbeatWsSlots();
      }
    }, PING_INTERVAL_MS);
  }

  private stopPingTimer(): void {
    if (this.pingTimer !== null) {
      clearInterval(this.pingTimer);
      this.pingTimer = null;
    }
  }

  private startFrameTimer(): void {
    this.stopFrameTimer();
    this.frameTimer = setInterval(() => {
      if (!this.machine || this.machine.state !== "playing" || !this.frameBuffer) {
        this.stopFrameTimer();
        return;
      }

      // Check 5-second disconnect grace timeouts before finalizing the next frame
      const grace = this.machine.checkGraceTimeouts(Date.now());
      if (grace.timedOutSlots.length > 0) {
        for (const slot of grace.timedOutSlots) {
          const fromF = this.frameBuffer.removeHumanSlot(slot);
          this.broadcast({ t: "left", slot, from_f: fromF });
        }
        if (grace.matchEnded) {
          this.stopFrameTimer();
          this.frameBuffer = null;
          this.broadcastLobbyState();
          void this.syncIndex();
          return;
        }
        this.broadcastLobbyState();
      }

      const frame = this.frameBuffer.finalizeNextFrame();
      this.broadcast({ t: "fr", f: frame.f, c: frame.c });
    }, FRAME_INTERVAL_MS);
  }

  private stopFrameTimer(): void {
    if (this.frameTimer !== null) {
      clearInterval(this.frameTimer);
      this.frameTimer = null;
    }
  }

  private rejectWebSocket(code: ErrCode, msg: string, closeCode: number): Response {
    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    server.accept();
    try {
      server.send(JSON.stringify({ t: "err", code, msg }));
      server.close(closeCode, code);
    } catch {
      // Ignore
    }
    return new Response(null, { status: 101, webSocket: client });
  }

  private clearPendingAuthTimer(ws: WebSocket): void {
    const timer = this.pendingAuthTimers.get(ws);
    if (timer !== undefined) {
      clearTimeout(timer);
      this.pendingAuthTimers.delete(ws);
    }
  }

  private async completeJoin(
    ws: WebSocket,
    att: WsAttachment,
    isHost: boolean
  ): Promise<boolean> {
    if (!this.machine) {
      this.sendErr(ws, "not_found", "Lobi bulunamadı");
      await this.releaseWsSlot(att.conn_id);
      try {
        ws.close(4004, "not_found");
      } catch {
        // Ignore
      }
      return false;
    }

    // Check in-match rejoin eligibility before modifying player state
    const isPlaying = this.machine.state === "playing";
    const existingPlayer = this.machine.getPlayer(att.client_id);
    const disconnectedAtFrame = existingPlayer?.disconnected_at_frame ?? null;

    if (isPlaying && existingPlayer) {
      if (existingPlayer.bot_takeover) {
        this.sendErr(ws, "too_late", "Slot bota devredildi; yeniden bağlanma süresi (10 sn) doldu");
        await this.releaseWsSlot(att.conn_id);
        try {
          ws.close(WS_CLOSE_TOO_LATE, "too_late");
        } catch {
          // Ignore
        }
        return false;
      }
      const preCatchup = this.p2pMatch
        ? { ok: true as const } // P2P: kareler ev sahibinde; DO yalnız lobi bağlantısını geri verir
        : this.frameBuffer?.getCatchup(disconnectedAtFrame, att.requested_from_f);
      if (!preCatchup || !preCatchup.ok) {
        this.sendErr(ws, "too_late", "Yeniden bağlanma süresi doldu");
        await this.releaseWsSlot(att.conn_id);
        try {
          ws.close(WS_CLOSE_TOO_LATE, "too_late");
        } catch {
          // Ignore
        }
        return false;
      }
    }

    const added = this.machine.addPlayer(att.client_id, att.name, isHost);
    if (!added.ok) {
      const closeCode = added.code === "too_late" ? WS_CLOSE_TOO_LATE : 4003;
      this.sendErr(ws, added.code, added.msg);
      await this.releaseWsSlot(att.conn_id);
      try {
        ws.close(closeCode, added.code);
      } catch {
        // Ignore
      }
      return false;
    }

    // Close previous socket for same client_id if reconnecting
    const existingWs = this.socketsByClientId.get(att.client_id);
    if (existingWs && existingWs !== ws) {
      this.clearPendingAuthTimer(existingWs);
      const oldAtt = existingWs.deserializeAttachment() as WsAttachment | null;
      if (oldAtt?.conn_id) {
        await this.releaseWsSlot(oldAtt.conn_id);
      }
      try {
        existingWs.close(1000, "replaced");
      } catch {
        // Ignore
      }
    }

    const updatedAtt: WsAttachment = {
      ...att,
      slot: added.player.slot,
      host: added.player.host,
      authenticated: true,
    };
    ws.serializeAttachment(updatedAtt);
    this.socketsByClientId.set(att.client_id, ws);
    this.hadPlayers = true;
    if (this.emptyCleanupTimer !== null) {
      clearTimeout(this.emptyCleanupTimer);
      this.emptyCleanupTimer = null;
    }

    // Send welcome to joining player
    this.sendJson(ws, {
      t: "welcome",
      you: {
        client_id: att.client_id,
        slot: added.player.slot,
        host: added.player.host,
      },
      lobby: this.machine.toLobbyState(added.player.host),
    });

    // T-81: TURN kimlikleri welcome'ı bekletmeden ayrı mesajla (yalnız lobi üyesine)
    void this.sendIceServers(ws);

    // Send existing players' in-memory avatars individually right after welcome
    for (const av of this.machine.getAvatars()) {
      this.sendJson(ws, { t: "avatar", slot: av.slot, data: av.data });
    }

    // #86 race guard: recompute catchup AFTER socketsByClientId.set with NO await in between
    // so no finalized frame can slip between catchup and live `fr` broadcasts.
    if (isPlaying && added.rejoined && this.machine.lastStartPayload && this.p2pMatch) {
      // T-80: P2P maça dönüş — kareler ev sahibinde; istemci `start` ile maç sahnesine geçer, eksikleri ev sahibinden ister
      this.sendJson(ws, this.machine.lastStartPayload);
    } else if (isPlaying && added.rejoined && this.machine.lastStartPayload && this.frameBuffer) {
      const fresh = this.frameBuffer.getCatchup(disconnectedAtFrame, att.requested_from_f);
      if (fresh && fresh.ok) {
        this.sendJson(ws, this.machine.lastStartPayload);
        // v1.2: parça parça (WS mesaj sınırı); sıra korunur, olaylar son parçada
        const all = fresh.frames;
        for (let i = 0; i === 0 || i < all.length; i += CATCHUP_CHUNK_FRAMES) {
          const last = i + CATCHUP_CHUNK_FRAMES >= all.length;
          this.sendJson(ws, {
            t: "catchup",
            from_f: fresh.from_f + i,
            frames: all.slice(i, i + CATCHUP_CHUNK_FRAMES),
            events: last ? fresh.events : [],
          });
        }
      }
    }

    // Notify existing players
    this.broadcastLobbyState(att.client_id);

    await this.touchActivity(true);
    this.ensurePingTimer();
    await this.syncIndex();
    return true;
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === "POST" && url.pathname === "/init") {
      const config = (await request.json()) as LobbyConfig;
      this.machine = new LobbyStateMachine(config);
      this.persistConfig();
      await this.touchActivity(true);
      await this.syncIndex();
      return Response.json({ ok: true });
    }

    if (request.method === "GET" && url.pathname === "/summary") {
      if (!this.machine) {
        return Response.json(
          { error: "not_found", msg: "Lobi bulunamadı" },
          { status: 404 }
        );
      }
      const s = this.machine.toSummary();
      return Response.json({
        id: s.id,
        name: s.name,
        visibility: s.visibility,
        has_password: s.has_password,
        players: s.players,
        max_players: s.max_players,
        state: s.state,
        arena: s.arena,
        lan_only: s.lan_only,
        transport_order: s.transport_order,
      });
    }

    if (request.method === "GET" && url.pathname === "/ws") {
      if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
        return new Response("Expected WebSocket upgrade", { status: 426 });
      }

      if (!this.machine) {
        return this.rejectWebSocket("not_found", "Lobi bulunamadı", 4004);
      }

      const clientId = url.searchParams.get("client_id");
      const rawName = url.searchParams.get("name");
      const providedPassword = url.searchParams.get("password");
      const providedInvite = url.searchParams.get("invite");
      const providedHostKey = url.searchParams.get("host_key");

      if (!isValidClientId(clientId)) {
        return this.rejectWebSocket("bad_msg", "Geçersiz client_id", 4000);
      }
      const cleanName = sanitizePlayerName(rawName);
      if (!cleanName) {
        return this.rejectWebSocket("bad_msg", "Geçersiz oyuncu adı (2–16 karakter)", 4000);
      }

      const hasVersionParam = url.searchParams.has("v");
      const rawFromF = url.searchParams.get("from_f");
      let requestedFromF: number | undefined;
      if (rawFromF !== null && rawFromF !== "") {
        const parsedFromF = Number(rawFromF);
        if (Number.isInteger(parsedFromF) && parsedFromF >= 0) {
          requestedFromF = parsedFromF;
        }
      }
      const hasLegacyQueryCreds = Boolean(
        (providedPassword && providedPassword.length > 0) ||
          (providedInvite && providedInvite.length > 0) ||
          (providedHostKey && providedHostKey.length > 0)
      );

      const ipHash = request.headers.get("x-client-ip-hash") || "local";
      const connId = crypto.randomUUID();
      const wsQuota = await this.acquireWsSlot(ipHash, connId);
      if (!wsQuota.ok) {
        return this.rejectWebSocket("rate", wsQuota.msg, WS_CLOSE_RATE_LIMIT);
      }

      // Preferred flow: `v` query param present OR private lobby without query creds ->
      // require first WS message `auth {password?, invite?, host_key?}` within 3 seconds.
      // Herkese açık ve parolasız lobi kimlik istemez: listeden katılan beklemeden alınır (v1.2 düzeltmesi;
      // önceden `v` gelen her soket auth bekliyor, istemci yollamadığı için 3 sn sonra bad_password alıyordu).
      const openLobby = this.machine.config.visibility !== "private" && !this.machine.config.password_hash;
      const requireAuthMsg =
        !hasLegacyQueryCreds &&
        !openLobby &&
        (hasVersionParam || this.machine.config.visibility === "private");

      if (requireAuthMsg) {
        const pair = new WebSocketPair();
        const client = pair[0];
        const server = pair[1];
        this.ctx.acceptWebSocket(server);
        const pendingAtt: WsAttachment = {
          client_id: clientId,
          conn_id: connId,
          name: cleanName,
          slot: -1,
          host: false,
          authenticated: false,
          requested_from_f: requestedFromF,
        };
        server.serializeAttachment(pendingAtt);

        const timer = setTimeout(() => {
          this.pendingAuthTimers.delete(server);
          const cur = server.deserializeAttachment() as WsAttachment | null;
          if (cur && !cur.authenticated) {
            this.sendErr(server, "bad_password", "Kimlik doğrulama zaman aşımı (3 sn)");
            void this.releaseWsSlot(cur.conn_id);
            try {
              server.close(WS_CLOSE_AUTH, "auth_timeout");
            } catch {
              // Ignore
            }
          }
        }, AUTH_TIMEOUT_MS);
        this.pendingAuthTimers.set(server, timer);

        return new Response(null, { status: 101, webSocket: client });
      }

      // 1-version backward compatibility: credentials in query string (or legacy public join without `v`)
      const auth = await checkJoinAuth({
        visibility: this.machine.config.visibility,
        passwordHash: this.machine.config.password_hash,
        passwordSalt: this.machine.config.password_salt,
        inviteCode: this.machine.config.invite_code,
        hostKey: this.machine.config.host_key,
        providedPassword,
        providedInvite,
        providedHostKey,
      });

      if (!auth.ok) {
        await this.releaseWsSlot(connId);
        return this.rejectWebSocket(auth.code, auth.msg, WS_CLOSE_AUTH);
      }

      const pair = new WebSocketPair();
      const client = pair[0];
      const server = pair[1];

      this.ctx.acceptWebSocket(server);
      const attachment: WsAttachment = {
        client_id: clientId,
        conn_id: connId,
        name: cleanName,
        slot: -1,
        host: false,
        authenticated: false,
        requested_from_f: requestedFromF,
      };
      server.serializeAttachment(attachment);
      await this.completeJoin(server, attachment, auth.isHost);

      return new Response(null, { status: 101, webSocket: client });
    }

    return new Response("Not Found", { status: 404 });
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer): Promise<void> {
    const att = ws.deserializeAttachment() as WsAttachment | null;
    if (!att || !att.client_id || !this.machine) {
      ws.close(4000, "unknown");
      return;
    }

    const clientId = att.client_id;
    const now = Date.now();

    // Hard cap at 16.5 KB (only `avatar` may exceed the general 2 KB limit; checked after parsing `t`)
    if (!isMessageWithinAvatarLimit(message)) {
      this.sendErr(ws, "bad_msg", "Mesaj boyutu sınırı aşıldı");
      return;
    }

    // Enforce avg 40 msg/sec over a 3 s window (NETWORK §2: close code 4008)
    if (!this.msgRateLimiter.allow(clientId, now)) {
      this.sendErr(ws, "rate", "Mesaj hız sınırı aşıldı");
      try {
        ws.close(WS_CLOSE_RATE_LIMIT, "rate");
      } catch {
        // Ignore
      }
      await this.handleDisconnect(clientId, ws);
      return;
    }

    if (typeof message !== "string") {
      this.sendErr(ws, "bad_msg", "Yalnız JSON metin mesajları desteklenir");
      return;
    }

    let parsed: Record<string, unknown>;
    try {
      const obj = JSON.parse(message);
      if (!obj || typeof obj !== "object" || Array.isArray(obj)) {
        this.sendErr(ws, "bad_msg", "Geçersiz JSON nesnesi");
        return;
      }
      parsed = obj as Record<string, unknown>;
    } catch {
      this.sendErr(ws, "bad_msg", "Geçersiz JSON");
      return;
    }

    const t = parsed.t;
    if (typeof t !== "string") {
      this.sendErr(ws, "bad_msg", "Mesaj türü (t) eksik");
      return;
    }

    // Enforce general 2 KB limit for all message types except `avatar` and `sig` (WebRTC SDP, ≤ 8 KB)
    if (t === "sig") {
      if (!isMessageWithinSigLimit(message)) {
        this.sendErr(ws, "bad_msg", "sig mesajı 8 KB sınırını aşıyor");
        return;
      }
    } else if (t !== "avatar" && !isMessageWithinSizeLimit(message)) {
      this.sendErr(ws, "bad_msg", "Mesaj boyutu 2 KB sınırını aşıyor");
      return;
    }

    // Pending-auth sockets MUST send `auth` as their first message
    if (att.authenticated === false) {
      this.clearPendingAuthTimer(ws);
      if (t !== "auth") {
        this.sendErr(ws, "bad_msg", "İlk mesaj auth olmalı");
        await this.releaseWsSlot(att.conn_id);
        try {
          ws.close(WS_CLOSE_AUTH, "auth_required");
        } catch {
          // Ignore
        }
        return;
      }

      const providedPassword = typeof parsed.password === "string" ? parsed.password : null;
      const providedInvite = typeof parsed.invite === "string" ? parsed.invite : null;
      const providedHostKey = typeof parsed.host_key === "string" ? parsed.host_key : null;

      const auth = await checkJoinAuth({
        visibility: this.machine.config.visibility,
        passwordHash: this.machine.config.password_hash,
        passwordSalt: this.machine.config.password_salt,
        inviteCode: this.machine.config.invite_code,
        hostKey: this.machine.config.host_key,
        providedPassword,
        providedInvite,
        providedHostKey,
      });

      if (!auth.ok) {
        this.sendErr(ws, auth.code, auth.msg);
        await this.releaseWsSlot(att.conn_id);
        try {
          ws.close(WS_CLOSE_AUTH, auth.code);
        } catch {
          // Ignore
        }
        return;
      }

      await this.completeJoin(ws, att, auth.isHost);
      return;
    }

    await this.touchActivity(false);

    switch (t) {
      case "auth": {
        // Already authenticated (e.g. legacy public join); accept idempotently
        return;
      }
      case "pong": {
        const n = parsed.n;
        if (typeof n !== "number" || !Number.isInteger(n)) {
          this.sendErr(ws, "bad_msg", "Geçersiz pong.n");
          return;
        }
        const pending = this.pendingPings.get(clientId);
        if (pending && pending.n === n) {
          this.pendingPings.delete(clientId);
          // Clamp measured RTT to >= 1 ms so local loopback still yields ping_ms > 0
          const rtt = Math.max(1, now - pending.sentAt);
          this.machine.updatePing(clientId, rtt);
        }
        return;
      }

      case "ready": {
        if (typeof parsed.on !== "boolean") {
          this.sendErr(ws, "bad_msg", "ready.on boolean olmalı");
          return;
        }
        const res = this.machine.setReady(clientId, parsed.on);
        if (!res.ok) {
          this.sendErr(ws, res.code, res.msg);
          return;
        }
        this.broadcastLobbyState();
        return;
      }

      case "settings": {
        const patch: SettingsPatch = {};
        if (parsed.arena !== undefined) {
          if (!isValidArena(parsed.arena)) {
            this.sendErr(ws, "bad_msg", "Geçersiz arena");
            return;
          }
          patch.arena = parsed.arena;
        }
        if (parsed.max_players !== undefined) {
          if (!isValidMaxPlayers(parsed.max_players)) {
            this.sendErr(ws, "bad_msg", "max_players 2..4 arası tam sayı olmalı");
            return;
          }
          patch.max_players = parsed.max_players;
        }
        if (parsed.fill_bots !== undefined) {
          if (typeof parsed.fill_bots !== "boolean") {
            this.sendErr(ws, "bad_msg", "fill_bots boolean olmalı");
            return;
          }
          patch.fill_bots = parsed.fill_bots;
        }
        if (parsed.visibility !== undefined) {
          if (!isValidVisibility(parsed.visibility)) {
            this.sendErr(ws, "bad_msg", "Geçersiz visibility");
            return;
          }
          patch.visibility = parsed.visibility;
        }
        if (parsed.listed !== undefined) {
          if (typeof parsed.listed !== "boolean") {
            this.sendErr(ws, "bad_msg", "listed boolean olmalı");
            return;
          }
          patch.listed = parsed.listed;
        }
        if (parsed.password !== undefined) {
          if (typeof parsed.password !== "string" || parsed.password.length > 128) {
            this.sendErr(ws, "bad_msg", "Geçersiz parola");
            return;
          }
          if (parsed.password.length === 0) {
            patch.password_hash = null;
            patch.password_salt = null;
          } else {
            const salt = generateSalt();
            patch.password_salt = salt;
            patch.password_hash = await hashPassword(parsed.password, salt);
          }
        }
        if (parsed.lan_only !== undefined) {
          if (typeof parsed.lan_only !== "boolean") {
            this.sendErr(ws, "bad_msg", "lan_only boolean olmalı");
            return;
          }
          patch.lan_only = parsed.lan_only;
        }
        if (parsed.transport_order !== undefined) {
          const order = validateTransportOrder(parsed.transport_order);
          if (!order) {
            this.sendErr(ws, "bad_msg", "Geçersiz bağlantı öncelik listesi");
            return;
          }
          patch.transport_order = order;
        }
        if (parsed.modifiers !== undefined) {
          const mods = validateModifiers(parsed.modifiers);
          if (!mods) {
            this.sendErr(ws, "bad_msg", "Geçersiz oyun modifikatörleri");
            return;
          }
          patch.modifiers = mods;
        }

        const res = this.machine.updateSettings(clientId, patch);
        if (!res.ok) {
          this.sendErr(ws, res.code, res.msg);
          return;
        }
        this.persistConfig();
        await this.syncIndex();
        this.broadcastLobbyState();
        return;
      }

      case "kick": {
        if (typeof parsed.slot !== "number" || !Number.isInteger(parsed.slot)) {
          this.sendErr(ws, "bad_msg", "Geçersiz kick.slot");
          return;
        }
        const res = this.machine.kickSlot(clientId, parsed.slot);
        if (!res.ok) {
          this.sendErr(ws, res.code, res.msg);
          return;
        }
        const kickedWs = this.socketsByClientId.get(res.kickedClientId);
        if (kickedWs) {
          const kickedAtt = kickedWs.deserializeAttachment() as WsAttachment | null;
          this.sendJson(kickedWs, { t: "end", reason: "kicked" });
          this.socketsByClientId.delete(res.kickedClientId);
          this.msgRateLimiter.delete(res.kickedClientId);
          this.emojiRateLimiter.delete(res.kickedClientId);
          this.avatarRateLimiter.delete(res.kickedClientId);
          this.sigRateLimiter.delete(res.kickedClientId);
          this.pendingPings.delete(res.kickedClientId);
          await this.releaseWsSlot(kickedAtt?.conn_id);
          try {
            kickedWs.close(4002, "kicked");
          } catch {
            // Ignore
          }
        }
        this.broadcast({ t: "left", slot: parsed.slot });
        this.broadcastLobbyState();
        await this.syncIndex();
        return;
      }

      case "rematch": {
        const player = this.machine.getPlayer(clientId);
        if (!player || !player.connected) return;
        const want = typeof parsed.want === "boolean" ? parsed.want : !this.rematchVoters.has(player.slot);
        if (want) {
          this.rematchVoters.add(player.slot);
        } else {
          this.rematchVoters.delete(player.slot);
        }
        this.broadcast({ t: "rematch", voters: [...this.rematchVoters].sort((a, b) => a - b) });
        return;
      }

      case "start": {
        const allowedOrder = this.machine.config.transport_order ?? DEFAULT_TRANSPORT_ORDER;
        const direct = parseDirectStart(parsed);
        const requestedMode = direct ? direct.mode : "relay";
        if (!allowedOrder.includes(requestedMode)) {
          this.sendErr(ws, "bad_msg", `Seçilen bağlantı modu (${requestedMode}) bu lobide etkin değil`);
          return;
        }

        const hostPlayer = this.machine.getPlayer(clientId);
        if (!hostPlayer || !hostPlayer.host) {
          this.sendErr(ws, "not_host", "Yalnız ev sahibi maçı başlatabilir");
          return;
        }
        // Maç bitişinde doğrudan yeniden başlatma (rematch) için önceki maç durumunu temizle.
        if (this.machine.state === "playing") {
          this.stopFrameTimer();
          this.frameBuffer = null;
          this.p2pMatch = false;
          this.machine.endMatch();
        }
        this.rematchVoters.clear();

        const seedBuf = new Uint32Array(1);
        crypto.getRandomValues(seedBuf);
        const seed = seedBuf[0];

        const res = this.machine.startMatch(clientId, seed);
        if (!res.ok) {
          this.sendErr(ws, res.code, res.msg);
          return;
        }

        this.stopFrameTimer();
        if (direct) {
          // Ev sahibi otoritesi (LAN veya P2P): seed ve slotları yine DO üretir (ev sahibi seed seçemez).
          const host = this.machine.getPlayer(clientId);
          const payload = {
            ...res.payload,
            mode: direct.mode,
            host_slot: host ? host.slot : 0,
            ticks_per_frame: direct.tpf,
            input_delay: direct.d,
          };
          this.machine.lastStartPayload = payload;
          this.p2pMatch = true;
          this.frameBuffer = null;
          await this.syncIndex();
          this.broadcast(payload);
          this.broadcastLobbyState();
          return;
        }
        this.p2pMatch = false;
        this.frameBuffer = new FrameBuffer(res.humanSlots, 0);

        await this.syncIndex();
        this.broadcast(res.payload);
        this.broadcastLobbyState();
        this.startFrameTimer();
        return;
      }

      case "in": {
        if (this.machine.state !== "playing" || !this.frameBuffer) {
          return;
        }
        const player = this.machine.getPlayer(clientId);
        if (!player) return;

        if (typeof parsed.f !== "number" || !Number.isInteger(parsed.f) || parsed.f < 0) {
          this.sendErr(ws, "bad_msg", "Geçersiz kare numarası");
          return;
        }
        const cmds = validateFrameCmds(parsed.c);
        if (!cmds) {
          this.sendErr(ws, "bad_msg", "Geçersiz komut dizisi");
          return;
        }

        let hash: string | number | undefined;
        if (typeof parsed.h === "string" || typeof parsed.h === "number") {
          hash = parsed.h;
        }

        const result = this.frameBuffer.submitInput(player.slot, parsed.f, cmds, hash);
        if (result.desync) {
          this.stopFrameTimer();
          this.frameBuffer = null;
          this.machine.endMatch();
          this.broadcast({ t: "err", code: "desync", msg: "Senkron bozuldu" });
          this.broadcastLobbyState();
          await this.syncIndex();
        }
        return;
      }

      case "emoji": {
        if (!isValidEmojiKey(parsed.k)) {
          this.sendErr(ws, "bad_msg", "Geçersiz emoji anahtarı");
          return;
        }
        if (!this.emojiRateLimiter.allow(clientId, now)) {
          this.sendErr(ws, "rate", "Emoji hız sınırı (1/sn)");
          return;
        }
        const player = this.machine.getPlayer(clientId);
        if (!player) return;
        this.broadcast({ t: "emoji", slot: player.slot, k: parsed.k });
        return;
      }

      case "avatar": {
        if (this.machine.state !== "waiting") {
          this.sendErr(ws, "bad_msg", "Maç sırasında profil fotoğrafı değiştirilemez");
          return;
        }
        const check = validateAvatarData(parsed.data);
        if (!check.ok) {
          this.sendErr(ws, "bad_msg", check.msg);
          return;
        }
        if (!this.avatarRateLimiter.allow(clientId, now)) {
          this.sendErr(ws, "rate", "Profil fotoğrafı 10 sn'de bir değiştirilebilir");
          return;
        }
        const res = this.machine.setAvatar(clientId, check.data);
        if (!res.ok) {
          this.sendErr(ws, res.code, res.msg);
          return;
        }
        this.broadcast({ t: "avatar", slot: res.slot, data: res.data });
        return;
      }

      case "sig": {
        // WebRTC el sıkışması aktarımı (T-71): ev sahibi <-> misafir; içerik opak, sunucu yalnız yönlendirir.
        const sig = validateSigMessage(parsed);
        if (!sig.ok) {
          this.sendErr(ws, "bad_msg", sig.msg);
          return;
        }
        const sender = this.machine.getPlayer(clientId);
        const target = this.machine.getPlayerBySlot(sig.to);
        if (!sender || !target || !isSigPairAllowed(sender.host, target.host, sender.slot, target.slot)) {
          this.sendErr(ws, "bad_msg", "sig hedefi geçersiz");
          return;
        }
        if (!this.sigRateLimiter.allow(clientId, now)) {
          this.sendErr(ws, "rate", "sig hız sınırı");
          return;
        }
        const targetWs = this.socketsByClientId.get(target.client_id);
        if (targetWs) {
          this.sendJson(targetWs, { t: "sig", from: sender.slot, k: sig.k, d: sig.d });
        }
        return;
      }

      case "bye": {
        try {
          ws.close(1000, "bye");
        } catch {
          // Ignore
        }
        await this.handleDisconnect(clientId, ws, true);
        return;
      }

      default: {
        this.sendErr(ws, "bad_msg", `Bilinmeyen mesaj türü: ${t}`);
      }
    }
  }

  private async sendIceServers(ws: WebSocket): Promise<void> {
    try {
      const servers = await this.turnCache.get(this.env, Date.now());
      if (servers.length > 0) this.sendJson(ws, { t: "ice", servers });
    } catch {
      // TURN yoksa STUN ile devam
    }
  }

  async webSocketClose(ws: WebSocket): Promise<void> {
    this.clearPendingAuthTimer(ws);
    const att = ws.deserializeAttachment() as WsAttachment | null;
    if (!att) return;
    if (att.authenticated === false) {
      await this.releaseWsSlot(att.conn_id);
      return;
    }
    if (att.client_id) {
      await this.handleDisconnect(att.client_id, ws);
    }
  }

  async webSocketError(ws: WebSocket): Promise<void> {
    this.clearPendingAuthTimer(ws);
    const att = ws.deserializeAttachment() as WsAttachment | null;
    if (!att) return;
    if (att.authenticated === false) {
      await this.releaseWsSlot(att.conn_id);
      return;
    }
    if (att.client_id) {
      await this.handleDisconnect(att.client_id, ws);
    }
  }

  private async handleDisconnect(
    clientId: string,
    ws: WebSocket,
    immediate = false
  ): Promise<void> {
    const att = ws.deserializeAttachment() as WsAttachment | null;
    // Only process if this socket is still the active one for clientId
    if (this.socketsByClientId.get(clientId) !== ws) {
      return;
    }

    this.socketsByClientId.delete(clientId);
    this.msgRateLimiter.delete(clientId);
    this.emojiRateLimiter.delete(clientId);
    this.avatarRateLimiter.delete(clientId);
    this.sigRateLimiter.delete(clientId);
    this.pendingPings.delete(clientId);
    await this.releaseWsSlot(att?.conn_id);

    if (!this.machine) return;

    const removed = this.machine.removePlayer(
      clientId,
      Date.now(),
      this.frameBuffer?.currentFrame ?? 0,
      immediate
    );
    if (removed.removed && removed.slot !== undefined) {
      if (this.rematchVoters.delete(removed.slot)) {
        this.broadcast({ t: "rematch", voters: [...this.rematchVoters].sort((a, b) => a - b) });
      }
      if (removed.wasPlaying) {
        if (!removed.graceWait) {
          let fromF = 0;
          if (this.frameBuffer) {
            fromF = this.frameBuffer.removeHumanSlot(removed.slot);
          }
          if (removed.matchEnded || this.machine.state === "waiting") {
            this.stopFrameTimer();
            this.frameBuffer = null;
          }
          this.broadcast({ t: "left", slot: removed.slot, from_f: fromF });
        }
      } else {
        this.broadcast({ t: "left", slot: removed.slot });
      }

      // Update host attachment if host migrated
      for (const [cid, sock] of this.socketsByClientId.entries()) {
        const p = this.machine.getPlayer(cid);
        const existingAtt = sock.deserializeAttachment() as WsAttachment | null;
        if (p) {
          sock.serializeAttachment({
            client_id: p.client_id,
            conn_id: existingAtt?.conn_id ?? "",
            name: p.name,
            slot: p.slot,
            host: p.host,
            authenticated: true,
          } satisfies WsAttachment);
        }
      }

      this.broadcastLobbyState();
    }

    if (this.socketsByClientId.size === 0) {
      this.stopPingTimer();
      if (this.machine.hasPendingGrace()) {
        this.scheduleEmptyGraceCleanup();
      }
    }

    await this.touchActivity(true);
    await this.syncIndex();
  }

  async alarm(): Promise<void> {
    if (!this.machine) return;
    const now = Date.now();
    const idleFor = now - this.lastActivityMs;
    if (idleFor < IDLE_TIMEOUT_MS) {
      await this.ctx.storage.setAlarm(this.lastActivityMs + IDLE_TIMEOUT_MS);
      return;
    }

    // Idle for 10 minutes → close lobby
    const lobbyId = this.machine.config.id;
    this.stopFrameTimer();
    this.stopPingTimer();
    this.frameBuffer = null;

    this.broadcast({ t: "end", reason: "idle_timeout" });
    for (const ws of this.socketsByClientId.values()) {
      const wsAtt = ws.deserializeAttachment() as WsAttachment | null;
      await this.releaseWsSlot(wsAtt?.conn_id);
      try {
        ws.close(1000, "idle_timeout");
      } catch {
        // Ignore
      }
    }
    this.socketsByClientId.clear();
    this.machine = null;
    this.ctx.storage.sql.exec("DELETE FROM kv");
    await this.removeFromIndex(lobbyId);
  }
}
