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
