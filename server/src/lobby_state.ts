// Pure lobby state machine (waiting room + match start/leave/settings/kick).
// No Cloudflare Workers runtime dependencies.

import { buildInviteUrl } from "./auth.js";
import {
  DEFAULT_MODIFIERS,
  DEFAULT_TRANSPORT_ORDER,
  DISCONNECT_GRACE_MS,
  INPUT_DELAY,
  inputDelayForPing,
  TICK_RATE,
  TICKS_PER_FRAME,
  recordPingSample,
  type Arena,
  type ErrCode,
  type MatchModifiers,
  type TransportKind,
  type Visibility,
} from "./limits.js";

export type LobbyStatus = "waiting" | "playing";

export interface LobbyConfig {
  id: string;
  name: string;
  visibility: Visibility;
  listed: boolean;
  password_hash: string | null;
  password_salt: string | null;
  invite_code: string;
  host_key: string;
  max_players: number;
  arena: Arena;
  fill_bots: boolean;
  lan_only?: boolean;
  creator_ip_hash?: string | null;
  transport_order?: TransportKind[];
  modifiers?: MatchModifiers;
}

export interface PlayerRecord {
  slot: number;
  client_id: string;
  name: string;
  ping_ms: number;
  ping_samples: number[];
  ready: boolean;
  host: boolean;
  connected: boolean;
  disconnected_at_ms: number | null;
  disconnected_at_frame: number | null;
  bot_takeover: boolean;
  avatar: string | null;
}

export interface PublicPlayerView {
  slot: number;
  name: string;
  ping_ms: number;
  ready: boolean;
  host: boolean;
  connected: boolean;
}

export interface LobbyStatePayload {
  id: string;
  name: string;
  visibility: Visibility;
  listed: boolean;
  has_password: boolean;
  max_players: number;
  arena: Arena;
  fill_bots: boolean;
  lan_only: boolean;
  transport_order: TransportKind[];
  modifiers: MatchModifiers;
  state: LobbyStatus;
  players: PublicPlayerView[];
  invite_url?: string;
}

export interface LobbySummary {
  id: string;
  name: string;
  visibility: Visibility;
  listed: boolean;
  has_password: boolean;
  players: number;
  max_players: number;
  state: LobbyStatus;
  arena: Arena;
  lan_only: boolean;
  transport_order: TransportKind[];
  /** Dahili alan: LobbyIndex yalnızca aynı ağdaki istemcilere LAN lobisini göstermek için kullanır; dış API'de dönülmez. */
  creator_ip_hash?: string | null;
}

export interface MatchSlot {
  slot: number;
  kind: "human" | "bot";
  client_id?: string;
  name: string;
  level?: number;
}

export interface StartMatchPayload {
  t: "start";
  seed: number;
  arena: Arena;
  modifiers: MatchModifiers;
  slots: MatchSlot[];
  tick_rate: number;
  ticks_per_frame: number;
  input_delay: number;
  start_frame: number;
  /** T-74 / LAN: "lan" veya "p2p" ise kareyi `host_slot` kesinleştirir (WebRTC); yoksa DO (relay). */
  mode?: "lan" | "p2p" | "relay";
  host_slot?: number;
}

export interface SettingsPatch {
  arena?: Arena;
  max_players?: number;
  fill_bots?: boolean;
  visibility?: Visibility;
  listed?: boolean;
  password_hash?: string | null;
  password_salt?: string | null;
  lan_only?: boolean;
  transport_order?: TransportKind[];
  modifiers?: MatchModifiers;
}

export class LobbyStateMachine {
  config: LobbyConfig;
  state: LobbyStatus = "waiting";
  lastStartPayload: StartMatchPayload | null = null;
  private readonly playersByClientId = new Map<string, PlayerRecord>();

  constructor(config: LobbyConfig) {
    this.config = {
      ...config,
      lan_only: Boolean(config.lan_only),
      creator_ip_hash: config.creator_ip_hash ?? null,
      transport_order:
        config.transport_order && config.transport_order.length > 0
          ? [...config.transport_order]
          : [...DEFAULT_TRANSPORT_ORDER],
      modifiers: { ...DEFAULT_MODIFIERS, ...(config.modifiers ?? {}) },
    };
  }

  get players(): PlayerRecord[] {
    return [...this.playersByClientId.values()].sort((a, b) => a.slot - b.slot);
  }

  getPlayer(clientId: string): PlayerRecord | undefined {
    return this.playersByClientId.get(clientId);
  }

  getPlayerBySlot(slot: number): PlayerRecord | undefined {
    for (const p of this.playersByClientId.values()) {
      if (p.slot === slot) return p;
    }
    return undefined;
  }

  get connectedCount(): number {
    let n = 0;
    for (const p of this.playersByClientId.values()) {
      if (p.connected) n++;
    }
    return n;
  }

  addPlayer(
    clientId: string,
    name: string,
    hasHostKey: boolean
  ):
    | { ok: true; player: PlayerRecord; rejoined: boolean }
    | { ok: false; code: ErrCode; msg: string } {
    const existing = this.playersByClientId.get(clientId);
    if (existing) {
      if (this.state === "playing" && existing.bot_takeover) {
        return {
          ok: false,
          code: "too_late",
          msg: "Slot bota devredildi; bu maça yeniden bağlanılamaz",
        };
      }
      existing.name = name;
      existing.connected = true;
      existing.disconnected_at_ms = null;
      existing.disconnected_at_frame = null;
      if (hasHostKey) {
        this.assignHost(clientId);
      }
      return { ok: true, player: existing, rejoined: true };
    }

    if (this.state === "playing") {
      return { ok: false, code: "full", msg: "Maç devam ediyor" };
    }

    const usedSlots = new Set<number>();
    for (const p of this.playersByClientId.values()) {
      usedSlots.add(p.slot);
    }

    let freeSlot = -1;
    for (let s = 0; s < this.config.max_players; s++) {
      if (!usedSlots.has(s)) {
        freeSlot = s;
        break;
      }
    }
    if (freeSlot === -1) {
      return { ok: false, code: "full", msg: "Lobi dolu" };
    }

    const hasAnyHost = [...this.playersByClientId.values()].some((p) => p.host && p.connected);
    const shouldBeHost = hasHostKey || (!hasAnyHost && this.playersByClientId.size === 0);

    const player: PlayerRecord = {
      slot: freeSlot,
      client_id: clientId,
      name,
      ping_ms: 0,
      ping_samples: [],
      ready: false,
      host: false,
      connected: true,
      disconnected_at_ms: null,
      disconnected_at_frame: null,
      bot_takeover: false,
      avatar: null,
    };
    this.playersByClientId.set(clientId, player);

    if (shouldBeHost) {
      this.assignHost(clientId);
    }

    return { ok: true, player, rejoined: false };
  }

  private assignHost(clientId: string): void {
    for (const p of this.playersByClientId.values()) {
      p.host = p.client_id === clientId;
    }
  }

  removePlayer(
    clientId: string,
    nowMs = Date.now(),
    currentFrame = 0,
    immediate = true
  ): {
    removed: boolean;
    slot?: number;
    wasPlaying: boolean;
    graceWait: boolean;
    matchEnded: boolean;
  } {
    const player = this.playersByClientId.get(clientId);
    if (!player) {
      return { removed: false, wasPlaying: false, graceWait: false, matchEnded: false };
    }
    const wasPlaying = this.state === "playing";
    const slot = player.slot;
    const wasHost = player.host;

    let graceWait = false;
    if (wasPlaying) {
      player.connected = false;
      player.ready = false;
      player.disconnected_at_ms = nowMs;
      player.disconnected_at_frame = currentFrame;
      if (immediate) {
        player.bot_takeover = true;
      } else {
        player.bot_takeover = false;
        graceWait = true;
      }
    } else {
      this.playersByClientId.delete(clientId);
    }

    if (wasHost) {
      player.host = false;
      const nextHost = this.players.find((p) => p.connected);
      if (nextHost) {
        nextHost.host = true;
      }
    }

    let matchEnded = false;
    if (wasPlaying && this.connectedCount === 0 && !this.hasPendingGrace()) {
      this.endMatch();
      matchEnded = true;
    }

    return { removed: true, slot, wasPlaying, graceWait, matchEnded };
  }

  hasPendingGrace(): boolean {
    for (const p of this.playersByClientId.values()) {
      if (!p.connected && !p.bot_takeover && p.disconnected_at_ms !== null) {
        return true;
      }
    }
    return false;
  }

  checkGraceTimeouts(
    nowMs: number,
    graceMs = DISCONNECT_GRACE_MS
  ): { timedOutSlots: number[]; matchEnded: boolean } {
    if (this.state !== "playing") {
      return { timedOutSlots: [], matchEnded: false };
    }
    const timedOutSlots: number[] = [];
    for (const p of this.players) {
      if (
        !p.connected &&
        !p.bot_takeover &&
        p.disconnected_at_ms !== null &&
        nowMs - p.disconnected_at_ms >= graceMs
      ) {
        p.bot_takeover = true;
        timedOutSlots.push(p.slot);
      }
    }
    let matchEnded = false;
    if (this.connectedCount === 0 && !this.hasPendingGrace()) {
      this.endMatch();
      matchEnded = true;
    }
    return { timedOutSlots, matchEnded };
  }

  setReady(
    clientId: string,
    on: boolean
  ): { ok: true } | { ok: false; code: ErrCode; msg: string } {
    const player = this.playersByClientId.get(clientId);
    if (!player || !player.connected) {
      return { ok: false, code: "bad_msg", msg: "Oyuncu lobide değil" };
    }
    if (this.state !== "waiting") {
      return { ok: false, code: "bad_msg", msg: "Maç sırasında hazır durumu değiştirilemez" };
    }
    player.ready = Boolean(on);
    return { ok: true };
  }

  setAvatar(
    clientId: string,
    data: string
  ): { ok: true; slot: number; data: string } | { ok: false; code: ErrCode; msg: string } {
    const player = this.playersByClientId.get(clientId);
    if (!player || !player.connected) {
      return { ok: false, code: "bad_msg", msg: "Oyuncu lobide değil" };
    }
    if (this.state !== "waiting") {
      return { ok: false, code: "bad_msg", msg: "Maç sırasında profil fotoğrafı değiştirilemez" };
    }
    player.avatar = data.length > 0 ? data : null;
    return { ok: true, slot: player.slot, data };
  }

  getAvatars(): Array<{ slot: number; data: string }> {
    const out: Array<{ slot: number; data: string }> = [];
    for (const p of this.players) {
      if (p.avatar) {
        out.push({ slot: p.slot, data: p.avatar });
      }
    }
    return out;
  }

  updatePing(clientId: string, rttMs: number): number | null {
    const player = this.playersByClientId.get(clientId);
    if (!player) return null;
    player.ping_ms = recordPingSample(player.ping_samples, rttMs);
    return player.ping_ms;
  }

  updateSettings(
    clientId: string,
    patch: SettingsPatch
  ): { ok: true } | { ok: false; code: ErrCode; msg: string } {
    const player = this.playersByClientId.get(clientId);
    if (!player || !player.host) {
      return { ok: false, code: "not_host", msg: "Yalnız ev sahibi ayarları değiştirebilir" };
    }
    if (this.state !== "waiting") {
      return { ok: false, code: "bad_msg", msg: "Maç sırasında ayar değiştirilemez" };
    }

    if (patch.max_players !== undefined) {
      const highestOccupied = this.players.reduce((max, p) => Math.max(max, p.slot), -1);
      if (patch.max_players <= highestOccupied || patch.max_players < this.playersByClientId.size) {
        return { ok: false, code: "bad_msg", msg: "Mevcut oyuncu sayısından küçük kapasite seçilemez" };
      }
      this.config.max_players = patch.max_players;
    }
    if (patch.arena !== undefined) {
      this.config.arena = patch.arena;
    }
    if (patch.fill_bots !== undefined) {
      this.config.fill_bots = patch.fill_bots;
    }
    if (patch.listed !== undefined) {
      this.config.listed = patch.listed;
    }
    if (patch.visibility !== undefined) {
      this.config.visibility = patch.visibility;
      if (patch.visibility === "public") {
        this.config.password_hash = null;
        this.config.password_salt = null;
      }
    }
    if (patch.password_hash !== undefined && this.config.visibility === "private") {
      this.config.password_hash = patch.password_hash;
      this.config.password_salt = patch.password_salt ?? null;
    }
    if (patch.lan_only !== undefined) {
      this.config.lan_only = patch.lan_only;
    }
    if (patch.transport_order !== undefined && patch.transport_order.length > 0) {
      this.config.transport_order = [...patch.transport_order];
    }
    if (patch.modifiers !== undefined) {
      this.config.modifiers = { ...DEFAULT_MODIFIERS, ...patch.modifiers };
    }

    return { ok: true };
  }

  kickSlot(
    hostClientId: string,
    slot: number
  ): { ok: true; kickedClientId: string } | { ok: false; code: ErrCode; msg: string } {
    const host = this.playersByClientId.get(hostClientId);
    if (!host || !host.host) {
      return { ok: false, code: "not_host", msg: "Yalnız ev sahibi oyuncu atabilir" };
    }
    if (this.state !== "waiting") {
      return { ok: false, code: "bad_msg", msg: "Maç sırasında oyuncu atılamaz" };
    }
    const target = this.getPlayerBySlot(slot);
    if (!target) {
      return { ok: false, code: "bad_msg", msg: "Slot boş" };
    }
    if (target.client_id === hostClientId) {
      return { ok: false, code: "bad_msg", msg: "Ev sahibi kendini atamaz" };
    }
    this.playersByClientId.delete(target.client_id);
    return { ok: true, kickedClientId: target.client_id };
  }

  startMatch(
    hostClientId: string,
    seed: number
  ):
    | { ok: true; payload: StartMatchPayload; humanSlots: number[] }
    | { ok: false; code: ErrCode; msg: string } {
    const host = this.playersByClientId.get(hostClientId);
    if (!host || !host.host) {
      return { ok: false, code: "not_host", msg: "Yalnız ev sahibi maçı başlatabilir" };
    }

    // Remove any disconnected players from a prior match before starting a new one
    for (const [cid, p] of this.playersByClientId.entries()) {
      if (!p.connected) {
        this.playersByClientId.delete(cid);
      }
    }

    const connectedHumans = this.players.filter((p) => p.connected);
    const canStart =
      connectedHumans.length >= 2 ||
      (connectedHumans.length >= 1 && this.config.fill_bots && this.config.max_players >= 2);

    if (!canStart) {
      return {
        ok: false,
        code: "bad_msg",
        msg: "Başlatmak için en az 2 insan oyuncu veya bot doluluğu gerekir",
      };
    }

    this.state = "playing";
    const bySlot = new Map<number, PlayerRecord>();
    for (const p of connectedHumans) {
      p.ready = false;
      bySlot.set(p.slot, p);
    }

    const slots: MatchSlot[] = [];
    const humanSlots: number[] = [];
    for (let s = 0; s < this.config.max_players; s++) {
      const human = bySlot.get(s);
      if (human) {
        humanSlots.push(s);
        slots.push({
          slot: s,
          kind: "human",
          client_id: human.client_id,
          name: human.name,
        });
      } else if (this.config.fill_bots) {
        slots.push({
          slot: s,
          kind: "bot",
          name: `Bot ${s + 1}`,
          level: 1,
        });
      }
    }

    let maxPing = 0;
    for (const s of humanSlots) {
      const p = bySlot.get(s);
      if (p && p.ping_ms > maxPing) maxPing = p.ping_ms;
    }
    const payload: StartMatchPayload = {
      t: "start",
      seed,
      arena: this.config.arena,
      modifiers: { ...DEFAULT_MODIFIERS, ...(this.config.modifiers ?? {}) },
      slots,
      tick_rate: TICK_RATE,
      ticks_per_frame: TICKS_PER_FRAME,
      input_delay: inputDelayForPing(maxPing),
      start_frame: 0,
    };

    this.lastStartPayload = payload;
    return { ok: true, payload, humanSlots };
  }

  endMatch(): void {
    this.state = "waiting";
    this.lastStartPayload = null;
    for (const [cid, p] of this.playersByClientId.entries()) {
      if (!p.connected) {
        this.playersByClientId.delete(cid);
      } else {
        p.ready = false;
        p.disconnected_at_ms = null;
        p.disconnected_at_frame = null;
        p.bot_takeover = false;
      }
    }
  }

  toLobbyState(forHost: boolean): LobbyStatePayload {
    const payload: LobbyStatePayload = {
      id: this.config.id,
      name: this.config.name,
      visibility: this.config.visibility,
      listed: this.config.listed,
      has_password: Boolean(this.config.password_hash),
      max_players: this.config.max_players,
      arena: this.config.arena,
      fill_bots: this.config.fill_bots,
      lan_only: Boolean(this.config.lan_only),
      transport_order: [...(this.config.transport_order ?? DEFAULT_TRANSPORT_ORDER)],
      modifiers: { ...DEFAULT_MODIFIERS, ...(this.config.modifiers ?? {}) },
      state: this.state,
      players: this.players.map((p) => ({
        slot: p.slot,
        name: p.name,
        ping_ms: p.ping_ms,
        ready: p.ready,
        host: p.host,
        connected: p.connected,
      })),
    };
    if (forHost) {
      payload.invite_url = buildInviteUrl(this.config.id, this.config.invite_code);
    }
    return payload;
  }

  toSummary(): LobbySummary {
    return {
      id: this.config.id,
      name: this.config.name,
      visibility: this.config.visibility,
      listed: this.config.listed,
      has_password: Boolean(this.config.password_hash),
      players: this.connectedCount,
      max_players: this.config.max_players,
      state: this.state,
      arena: this.config.arena,
      lan_only: Boolean(this.config.lan_only),
      transport_order: [...(this.config.transport_order ?? DEFAULT_TRANSPORT_ORDER)],
      creator_ip_hash: this.config.creator_ip_hash ?? null,
    };
  }
}
