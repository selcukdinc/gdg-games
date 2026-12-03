// Pure lockstep frame buffering, command validation, finalization, and desync detection.
// No Cloudflare Workers runtime dependencies.

import { FRAME_HISTORY_MAX, MAX_PLAYERS, TICKS_PER_FRAME } from "./limits.js";

export type TickCmd = [number, number, number, number]; // [mx, my, b, a]
export type FrameCmds = [TickCmd, TickCmd, TickCmd]; // 3 ticks per frame

export interface FinalizedFrame {
  f: number;
  c: (FrameCmds | null)[]; // Always 4 slots
}

export interface CatchupLeftEvent {
  t: "left";
  slot: number;
  from_f: number;
}

export interface SubmitInputResult {
  accepted: boolean;
  late: boolean;
  desync: boolean;
}

function isAxisVal(v: unknown): v is -1 | 0 | 1 {
  return v === -1 || v === 0 || v === 1;
}

function isBitVal(v: unknown): v is 0 | 1 {
  return v === 0 || v === 1;
}

export function validateTickCmd(raw: unknown): TickCmd | null {
  if (!Array.isArray(raw) || raw.length !== 4) return null;
  const [mx, my, b, a] = raw;
  if (!isAxisVal(mx) || !isAxisVal(my)) return null;
  // Single-axis movement constraint (NETWORK §5)
  if (mx !== 0 && my !== 0) return null;
  if (!isBitVal(b) || !isBitVal(a)) return null;
  return [mx, my, b, a];
}

export function validateFrameCmds(raw: unknown): FrameCmds | null {
  if (!Array.isArray(raw) || raw.length !== TICKS_PER_FRAME) return null;
  const out: TickCmd[] = [];
  for (let i = 0; i < TICKS_PER_FRAME; i++) {
    const cmd = validateTickCmd(raw[i]);
    if (!cmd) return null;
    out.push(cmd);
  }
  return out as FrameCmds;
}

export class FrameBuffer {
  private nextFrame = 0;
  private readonly humanSlots: Set<number>;
  private readonly pending = new Map<number, Map<number, FrameCmds>>();
  private readonly hashes = new Map<number, Map<number, string>>();
  private readonly history: FinalizedFrame[] = [];
  private readonly leftEvents: CatchupLeftEvent[] = [];
  private readonly maxFutureFrames: number;
  private readonly maxHistory: number;

  constructor(
    humanSlots: Iterable<number>,
    startFrame = 0,
    maxFutureFrames = 30,
    maxHistory = FRAME_HISTORY_MAX
  ) {
    this.humanSlots = new Set(humanSlots);
    this.nextFrame = startFrame;
    this.maxFutureFrames = maxFutureFrames;
    this.maxHistory = maxHistory;
  }

  get currentFrame(): number {
    return this.nextFrame;
  }

  get oldestBufferedFrame(): number | null {
    return this.history.length > 0 ? this.history[0].f : null;
  }

  get historyLength(): number {
    return this.history.length;
  }

  get activeHumanSlots(): number[] {
    return [...this.humanSlots].sort((a, b) => a - b);
  }

  submitInput(
    slot: number,
    frame: number,
    cmds: FrameCmds,
    hash?: string | number
  ): SubmitInputResult {
    if (!this.humanSlots.has(slot)) {
      return { accepted: false, late: false, desync: false };
    }
    if (!Number.isInteger(frame) || frame < 0) {
      return { accepted: false, late: false, desync: false };
    }

    // Desync hash check (even if frame is slightly behind, still check hash if within recent window)
    let desync = false;
    if (hash !== undefined && hash !== null) {
      const hStr = String(hash);
      if (frame >= this.nextFrame - 120 && frame <= this.nextFrame + this.maxFutureFrames) {
        let frameHashes = this.hashes.get(frame);
        if (!frameHashes) {
          frameHashes = new Map();
          this.hashes.set(frame, frameHashes);
        }
        for (const [otherSlot, otherHash] of frameHashes.entries()) {
          if (otherSlot !== slot && otherHash !== hStr) {
            desync = true;
            break;
          }
        }
        frameHashes.set(slot, hStr);
      }
    }

    // Late input is NEVER shifted to the next frame — discarded (NETWORK §5)
    if (frame < this.nextFrame) {
      return { accepted: false, late: true, desync };
    }
    if (frame > this.nextFrame + this.maxFutureFrames) {
      return { accepted: false, late: false, desync };
    }

    let slotMap = this.pending.get(frame);
    if (!slotMap) {
      slotMap = new Map();
      this.pending.set(frame, slotMap);
    }
    slotMap.set(slot, cmds);
    return { accepted: true, late: false, desync };
  }

  removeHumanSlot(slot: number): number {
    this.humanSlots.delete(slot);
    const fromF = this.nextFrame;
    this.leftEvents.push({ t: "left", slot, from_f: fromF });
    return fromF;
  }

  getCatchup(
    disconnectedAtFrame: number | null,
    requestedFromFrame?: number
  ):
    | { ok: true; from_f: number; frames: FinalizedFrame[]; events: CatchupLeftEvent[] }
    | { ok: false; code: "too_late" } {
    if (this.history.length === 0) {
      if (
        (disconnectedAtFrame !== null && disconnectedAtFrame < this.nextFrame) ||
        (requestedFromFrame !== undefined && requestedFromFrame < this.nextFrame)
      ) {
        return { ok: false, code: "too_late" };
      }
      return {
        ok: true,
        from_f: this.nextFrame,
        frames: [],
        events: this.leftEvents.filter((ev) => ev.from_f >= this.nextFrame),
      };
    }

    const oldest = this.history[0].f;

    // If the player was disconnected longer than our 30s (600 frame) history window -> too_late
    if (disconnectedAtFrame !== null && disconnectedAtFrame < oldest) {
      return { ok: false, code: "too_late" };
    }

    let fromF: number;
    if (requestedFromFrame !== undefined) {
      if (requestedFromFrame < oldest) {
        return { ok: false, code: "too_late" };
      }
      fromF = Math.min(requestedFromFrame, this.nextFrame);
    } else if (oldest === 0) {
      // Match is still within the first 30s: send from frame 0 so client can replay from `start`
      fromF = 0;
    } else {
      fromF = disconnectedAtFrame !== null ? disconnectedAtFrame : oldest;
    }

    const startIdx = Math.max(0, fromF - oldest);
    const events = this.leftEvents.filter((ev) => ev.from_f >= fromF);
    return {
      ok: true,
      from_f: fromF,
      frames: this.history.slice(startIdx),
      events,
    };
  }

  finalizeNextFrame(): FinalizedFrame {
    const f = this.nextFrame;
    const slotMap = this.pending.get(f);
    const c: (FrameCmds | null)[] = new Array(MAX_PLAYERS).fill(null);

    if (slotMap) {
      for (let slot = 0; slot < MAX_PLAYERS; slot++) {
        if (this.humanSlots.has(slot)) {
          const cmds = slotMap.get(slot);
          if (cmds) {
            c[slot] = cmds;
          }
        }
      }
      this.pending.delete(f);
    }

    // Prune old hashes to keep memory bounded
    const pruneBefore = f - 120;
    for (const key of this.hashes.keys()) {
      if (key < pruneBefore) {
        this.hashes.delete(key);
      }
    }

    const finalized: FinalizedFrame = { f, c };
    this.history.push(finalized);
    while (this.history.length > this.maxHistory) {
      this.history.shift();
    }

    this.nextFrame += 1;
    return finalized;
  }
}
