// LobbyIndex Durable Object (SQLite-backed) — tracks active lobbies for GET /api/lobbies,
// prunes stale lobbies (2 min without state update), and enforces per-IP / global abuse limits.

import { DurableObject } from "cloudflare:workers";
import { AbuseTracker, STALE_LOBBY_MS } from "./limits.js";
import type { LobbySummary } from "./lobby_state.js";

interface LobbyRow {
  id: string;
  name: string;
  visibility: string;
  listed: number;
  has_password: number;
  players: number;
  max_players: number;
  state: string;
  arena: string;
  updated_at: number;
}

export class LobbyIndex extends DurableObject<unknown> {
  private readonly abuse = new AbuseTracker();

  constructor(ctx: DurableObjectState, env: unknown) {
    super(ctx, env);
    this.ctx.blockConcurrencyWhile(async () => {
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS lobbies (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          visibility TEXT NOT NULL,
          listed INTEGER NOT NULL,
          has_password INTEGER NOT NULL,
          players INTEGER NOT NULL,
          max_players INTEGER NOT NULL,
          state TEXT NOT NULL,
          arena TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        )
      `);
    });
  }

  private pruneStale(now: number): number {
    const cutoff = now - STALE_LOBBY_MS;
    const staleRows = this.ctx.storage.sql
      .exec("SELECT id FROM lobbies WHERE updated_at < ?", cutoff)
      .toArray() as unknown as Array<{ id: string }>;

    for (const row of staleRows) {
      this.abuse.releaseLobby(row.id);
    }
    if (staleRows.length > 0) {
      this.ctx.storage.sql.exec("DELETE FROM lobbies WHERE updated_at < ?", cutoff);
    }

    const countRows = this.ctx.storage.sql
      .exec("SELECT COUNT(*) AS cnt FROM lobbies")
      .toArray() as unknown as Array<{ cnt: number }>;
    return countRows[0]?.cnt ?? 0;
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const now = Date.now();

    if (request.method === "GET" && url.pathname === "/list") {
      this.pruneStale(now);
      this.abuse.pruneExpiredWs(now);

      const rows = this.ctx.storage.sql
        .exec(
          `SELECT id, name, visibility, has_password, players, max_players, state, arena
           FROM lobbies
           WHERE listed = 1
           ORDER BY updated_at DESC`
        )
        .toArray() as unknown as LobbyRow[];

      const lobbies = rows.map((r) => ({
        id: r.id,
        name: r.name,
        visibility: r.visibility,
        has_password: Boolean(r.has_password),
        players: r.players,
        max_players: r.max_players,
        state: r.state,
        arena: r.arena,
      }));

      return Response.json({ lobbies });
    }

    if (request.method === "POST" && url.pathname === "/reserve-lobby") {
      const body = (await request.json()) as { ip_hash: string; lobby_id: string };
      const activeTotal = this.pruneStale(now);
      const res = this.abuse.reserveLobby(body.ip_hash, body.lobby_id, activeTotal, now);
      if (!res.ok) {
        return Response.json({ error: res.code, msg: res.msg }, { status: 429 });
      }
      return Response.json({ ok: true });
    }

    if (request.method === "POST" && url.pathname === "/ws-acquire") {
      const body = (await request.json()) as { ip_hash: string; conn_id: string };
      const res = this.abuse.acquireWs(body.ip_hash, body.conn_id, now);
      if (!res.ok) {
        return Response.json({ error: res.code, msg: res.msg }, { status: 429 });
      }
      return Response.json({ ok: true });
    }

    if (request.method === "POST" && url.pathname === "/ws-heartbeat") {
      const body = (await request.json()) as { conn_ids?: string[] };
      const ids = Array.isArray(body.conn_ids) ? body.conn_ids : [];
      const pruned = this.abuse.heartbeatWs(ids, now);
      return Response.json({ ok: true, pruned });
    }

    if (request.method === "POST" && url.pathname === "/ws-release") {
      const body = (await request.json()) as { conn_id: string };
      if (typeof body.conn_id === "string") {
        this.abuse.releaseWs(body.conn_id);
      }
      return Response.json({ ok: true });
    }

    if (request.method === "POST" && url.pathname === "/upsert") {
      const summary = (await request.json()) as LobbySummary;
      this.ctx.storage.sql.exec(
        `INSERT INTO lobbies (id, name, visibility, listed, has_password, players, max_players, state, arena, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET
           name = excluded.name,
           visibility = excluded.visibility,
           listed = excluded.listed,
           has_password = excluded.has_password,
           players = excluded.players,
           max_players = excluded.max_players,
           state = excluded.state,
           arena = excluded.arena,
           updated_at = excluded.updated_at`,
        summary.id,
        summary.name,
        summary.visibility,
        summary.listed ? 1 : 0,
        summary.has_password ? 1 : 0,
        summary.players,
        summary.max_players,
        summary.state,
        summary.arena,
        now
      );
      return Response.json({ ok: true });
    }

    if (request.method === "DELETE" && url.pathname.startsWith("/remove/")) {
      const id = decodeURIComponent(url.pathname.slice("/remove/".length));
      this.ctx.storage.sql.exec("DELETE FROM lobbies WHERE id = ?", id);
      this.abuse.releaseLobby(id);
      return Response.json({ ok: true });
    }

    return new Response("Not Found", { status: 404 });
  }
}
