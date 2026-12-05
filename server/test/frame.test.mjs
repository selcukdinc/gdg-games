import test from "node:test";
import assert from "node:assert/strict";
import { FrameBuffer, validateFrameCmds, validateTickCmd } from "../dist/frame.js";

test("validateTickCmd enforces axis and bit rules", () => {
  assert.deepEqual(validateTickCmd([1, 0, 1, 0]), [1, 0, 1, 0]);
  assert.deepEqual(validateTickCmd([0, -1, 0, 1]), [0, -1, 0, 1]);
  assert.deepEqual(validateTickCmd([0, 0, 0, 0]), [0, 0, 0, 0]);
  // Diagonal (both axes non-zero) is rejected
  assert.equal(validateTickCmd([1, 1, 0, 0]), null);
  assert.equal(validateTickCmd([-1, 1, 0, 0]), null);
  // Out of range values
  assert.equal(validateTickCmd([2, 0, 0, 0]), null);
  assert.equal(validateTickCmd([0, 0, 2, 0]), null);
  assert.equal(validateTickCmd([0, 0, 0]), null);
});

test("validateFrameCmds requires exactly 3 valid tick commands", () => {
  const valid = [
    [1, 0, 0, 0],
    [1, 0, 1, 0],
    [0, 0, 0, 0],
  ];
  assert.deepEqual(validateFrameCmds(valid), valid);
  assert.equal(validateFrameCmds(valid.slice(0, 2)), null);
  assert.equal(validateFrameCmds([...valid, [0, 0, 0, 0]]), null);
});

test("FrameBuffer finalizes in order, fills missing slots with null, and discards late inputs", () => {
  const fb = new FrameBuffer([0, 1], 0);
  const cmd0 = [
    [1, 0, 0, 0],
    [1, 0, 0, 0],
    [1, 0, 1, 0],
  ];
  const cmd1 = [
    [0, -1, 0, 0],
    [0, -1, 0, 0],
    [0, 0, 0, 1],
  ];

  assert.equal(fb.submitInput(0, 0, cmd0).accepted, true);
  // Slot 1 does not submit for frame 0 -> null
  const fr0 = fb.finalizeNextFrame();
  assert.equal(fr0.f, 0);
  assert.equal(fr0.c.length, 4);
  assert.deepEqual(fr0.c[0], cmd0);
  assert.equal(fr0.c[1], null);
  assert.equal(fr0.c[2], null);
  assert.equal(fr0.c[3], null);

  // Late input for frame 0 must be discarded and NEVER shifted into frame 1
  const late = fb.submitInput(1, 0, cmd1);
  assert.equal(late.accepted, false);
  assert.equal(late.late, true);

  const fr1 = fb.finalizeNextFrame();
  assert.equal(fr1.f, 1);
  assert.deepEqual(fr1.c, [null, null, null, null]);
});

test("FrameBuffer detects desync hashes and handles slot disconnect", () => {
  const fb = new FrameBuffer([0, 1], 60);
  const idle = [
    [0, 0, 0, 0],
    [0, 0, 0, 0],
    [0, 0, 0, 0],
  ];

  const r0 = fb.submitInput(0, 60, idle, "abc123");
  assert.equal(r0.desync, false);

  const r1 = fb.submitInput(1, 60, idle, "def456");
  assert.equal(r1.desync, true);

  const fromF = fb.removeHumanSlot(1);
  assert.equal(fromF, 60);
  assert.deepEqual(fb.activeHumanSlots, [0]);
});

test("FrameBuffer keeps last 600 frames + left events for catchup and rejects >600 frames as too_late", () => {
  const fb = new FrameBuffer([0, 1, 2], 0, 30, 600);   // pencere davranışı (v1.2'de varsayılan tüm maç)
  const cmd = [
    [1, 0, 0, 0],
    [0, 0, 0, 0],
    [0, 0, 0, 0],
  ];

  // Finalize 100 frames (0..99), with slot 2 leaving at frame 55
  for (let i = 0; i < 100; i++) {
    if (i === 55) {
      fb.removeHumanSlot(2);
    }
    fb.submitInput(0, i, cmd);
    fb.finalizeNextFrame();
  }
  assert.equal(fb.historyLength, 100);
  assert.equal(fb.oldestBufferedFrame, 0);

  // Within first 30s (oldest == 0): catchup sends all frames from 0 and includes slot 2's left event
  const c1 = fb.getCatchup(40);
  assert.equal(c1.ok, true);
  if (c1.ok) {
    assert.equal(c1.from_f, 0);
    assert.equal(c1.frames.length, 100);
    assert.equal(c1.frames[0].f, 0);
    assert.equal(c1.frames[99].f, 99);
    assert.deepEqual(c1.events, [{ t: "left", slot: 2, from_f: 55 }]);
  }

  // Advance past 600 frames -> total 700 frames finalized (buffer holds 100..699)
  for (let i = 100; i < 700; i++) {
    fb.finalizeNextFrame();
  }
  assert.equal(fb.historyLength, 600);
  assert.equal(fb.oldestBufferedFrame, 100);

  // Disconnected at frame 50 (< 100) -> too_late
  const late = fb.getCatchup(50);
  assert.deepEqual(late, { ok: false, code: "too_late" });

  // Disconnected at frame 650 (>= 100) -> returns frames 650..699 and no older events (< 650)
  const okCatchup = fb.getCatchup(650);
  assert.equal(okCatchup.ok, true);
  if (okCatchup.ok) {
    assert.equal(okCatchup.from_f, 650);
    assert.equal(okCatchup.frames.length, 50);
    assert.equal(okCatchup.frames[0].f, 650);
    assert.equal(okCatchup.frames[49].f, 699);
    assert.deepEqual(okCatchup.events, []);
  }
});

test("v1.2: varsayılan geçmiş tüm maçı tutar — 3000 kare sonra yenileyen istemci 0. kareden alır", () => {
  const fb = new FrameBuffer([0, 1], 0);
  for (let i = 0; i < 3000; i++) fb.finalizeNextFrame();
  const c = fb.getCatchup(2500, 0);
  assert.equal(c.ok, true);
  if (c.ok) {
    assert.equal(c.from_f, 0);
    assert.equal(c.frames.length, 3000);
  }
});
