// LobbyIndex Durable Object (SQLite-backed) — tracks active lobbies for GET /api/lobbies.

import { DurableObject } from "cloudflare:workers";
import { IDLE_TIMEOUT_MS } from "./limits.js";
import type { LobbySummary } from "./lobby_state.js";

const STALE_LOBBY_MS = IDLE_TIMEOUT_MS + 60_000;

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

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/list") {
      const cutoff = Date.now() - STALE_LOBBY_MS;
      this.ctx.storage.sql.exec("DELETE FROM lobbies WHERE updated_at < ?", cutoff);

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
        Date.now()
      );
      return Response.json({ ok: true });
    }

    if (request.method === "DELETE" && url.pathname.startsWith("/remove/")) {
      const id = decodeURIComponent(url.pathname.slice("/remove/".length));
      this.ctx.storage.sql.exec("DELETE FROM lobbies WHERE id = ?", id);
      return Response.json({ ok: true });
    }

    return new Response("Not Found", { status: 404 });
  }
}
