import test from "node:test";
import assert from "node:assert/strict";
import { LobbyStateMachine } from "../dist/lobby_state.js";

function makeLobby(overrides = {}) {
  return new LobbyStateMachine({
    id: "ab12cd34",
    name: "Test Lobby",
    visibility: "public",
    listed: true,
    password_hash: null,
    password_salt: null,
    invite_code: "INVITE123456",
    host_key: "HOSTKEY123",
    max_players: 4,
    arena: "hackathon",
    fill_bots: true,
    ...overrides,
  });
}

test("join, capacity, host permissions, and invite_url visibility", () => {
  const lobby = makeLobby({ max_players: 2 });

  const p0 = lobby.addPlayer("c0", "Host", true);
  assert.equal(p0.ok, true);
  assert.equal(p0.player.slot, 0);
  assert.equal(p0.player.host, true);

  const p1 = lobby.addPlayer("c1", "Guest", false);
  assert.equal(p1.ok, true);
  assert.equal(p1.player.slot, 1);
  assert.equal(p1.player.host, false);

  // 3rd player rejected as full
  const p2 = lobby.addPlayer("c2", "Extra", false);
  assert.equal(p2.ok, false);
  if (!p2.ok) assert.equal(p2.code, "full");

  // invite_url only visible to host
  assert.ok(lobby.toLobbyState(true).invite_url);
  assert.equal(lobby.toLobbyState(false).invite_url, undefined);

  // Non-host cannot update settings or kick
  const badSet = lobby.updateSettings("c1", { arena: "campus" });
  assert.equal(badSet.ok, false);
  if (!badSet.ok) assert.equal(badSet.code, "not_host");

  const okSet = lobby.updateSettings("c0", { arena: "campus" });
  assert.equal(okSet.ok, true);
  assert.equal(lobby.config.arena, "campus");
});

test("startMatch requires >=2 humans or 1 human + fill_bots", () => {
  const noBots = makeLobby({ fill_bots: false });
  noBots.addPlayer("c0", "Solo", true);

  const failStart = noBots.startMatch("c0", 12345);
  assert.equal(failStart.ok, false);

  noBots.addPlayer("c1", "Two", false);
  const okStart = noBots.startMatch("c0", 12345);
  assert.equal(okStart.ok, true);
  if (okStart.ok) {
    assert.equal(okStart.payload.tick_rate, 60);
    assert.equal(okStart.payload.ticks_per_frame, 3);
    assert.equal(okStart.payload.input_delay, 3);
    assert.equal(okStart.payload.start_frame, 0);
    assert.equal(okStart.payload.slots.length, 2);
    assert.deepEqual(okStart.humanSlots, [0, 1]);
  }

  // With fill_bots: true, 1 human can start and empty slots become bots
  const withBots = makeLobby({ fill_bots: true, max_players: 4 });
  withBots.addPlayer("c0", "Solo", true);
  const botStart = withBots.startMatch("c0", 999);
  assert.equal(botStart.ok, true);
  if (botStart.ok) {
    assert.equal(botStart.payload.slots.length, 4);
    assert.equal(botStart.payload.slots[0].kind, "human");
    assert.equal(botStart.payload.slots[1].kind, "bot");
    assert.equal(botStart.payload.slots[1].level, 1);
  }
});

test("disconnect during match keeps remaining players playing, returns to waiting when empty", () => {
  const lobby = makeLobby({ max_players: 4, fill_bots: true });
  lobby.addPlayer("c0", "Host", true);
  lobby.addPlayer("c1", "Guest", false);
  lobby.startMatch("c0", 777);

  const rem1 = lobby.removePlayer("c1");
  assert.equal(rem1.wasPlaying, true);
  assert.equal(rem1.slot, 1);
  assert.equal(lobby.state, "playing");

  const rem0 = lobby.removePlayer("c0");
  assert.equal(rem0.wasPlaying, true);
  assert.equal(lobby.state, "waiting");
});

test("10-second disconnect grace period delays bot takeover; after takeover rejoin is rejected as too_late", () => {
  const lobby = makeLobby({ max_players: 4, fill_bots: true });
  lobby.addPlayer("c0", "Host", true);
  lobby.addPlayer("c1", "Guest", false);
  lobby.startMatch("c0", 1234);

  // Abrupt WS disconnect (immediate = false) -> enters grace wait, no bot takeover yet
  const d1 = lobby.removePlayer("c1", 10_000, 20, false);
  assert.equal(d1.wasPlaying, true);
  assert.equal(d1.graceWait, true);
  assert.equal(lobby.getPlayer("c1")?.bot_takeover, false);

  // Before 10s (at +9999 ms): no timeout yet
  const tEarly = lobby.checkGraceTimeouts(19_999);
  assert.deepEqual(tEarly.timedOutSlots, []);

  // Rejoin within 10s cancels grace cleanly
  const rFast = lobby.addPlayer("c1", "Guest", false);
  assert.equal(rFast.ok, true);
  if (rFast.ok) {
    assert.equal(rFast.rejoined, true);
  }

  // Disconnect again and wait full 10s -> triggers permanent bot takeover
  lobby.removePlayer("c1", 20_000, 100, false);
  const tLate = lobby.checkGraceTimeouts(30_000);
  assert.deepEqual(tLate.timedOutSlots, [1]);
  assert.equal(tLate.matchEnded, false);
  assert.equal(lobby.getPlayer("c1")?.bot_takeover, true);

  // Rejoin after bot takeover is rejected with too_late (bot takeover is permanent)
  const rAfter = lobby.addPlayer("c1", "Guest", false);
  assert.equal(rAfter.ok, false);
  if (!rAfter.ok) {
    assert.equal(rAfter.code, "too_late");
  }
});

test("in-memory avatar stored in waiting room, deleted on leave, rejected during match", () => {
  const lobby = makeLobby({ max_players: 4, fill_bots: true });
  lobby.addPlayer("c0", "Host", true);
  lobby.addPlayer("c1", "Guest", false);

  const set0 = lobby.setAvatar("c0", "iVBORw0KGgo=");
  assert.deepEqual(set0, { ok: true, slot: 0, data: "iVBORw0KGgo=" });
  assert.deepEqual(lobby.getAvatars(), [{ slot: 0, data: "iVBORw0KGgo=" }]);

  // Not included in LobbyState 1s broadcasts
  const state = lobby.toLobbyState(true);
  assert.equal("avatar" in state.players[0], false);

  // Removing player in waiting room deletes their avatar
  lobby.setAvatar("c1", "iVBORw0KGgo=");
  assert.equal(lobby.getAvatars().length, 2);
  lobby.removePlayer("c1");
  assert.deepEqual(lobby.getAvatars(), [{ slot: 0, data: "iVBORw0KGgo=" }]);

  // Rejected during match
  lobby.startMatch("c0", 42);
  const inMatch = lobby.setAvatar("c0", "");
  assert.equal(inMatch.ok, false);
  if (!inMatch.ok) assert.equal(inMatch.code, "bad_msg");
});

test("lan_only, transport_order settings, and creator_ip_hash privacy", () => {
  const lobby = makeLobby({
    lan_only: true,
    creator_ip_hash: "secret-ip-hash-123",
    transport_order: ["lan", "p2p"],
  });
  lobby.addPlayer("c0", "Host", true);
  lobby.addPlayer("c1", "Guest", false);

  const state = lobby.toLobbyState(true);
  assert.equal(state.lan_only, true);
  assert.deepEqual(state.transport_order, ["lan", "p2p"]);
  assert.equal("creator_ip_hash" in state, false);

  const summary = lobby.toSummary();
  assert.equal(summary.lan_only, true);
  assert.deepEqual(summary.transport_order, ["lan", "p2p"]);
  assert.equal(summary.creator_ip_hash, "secret-ip-hash-123");

  // Host can update transport_order and lan_only
  const upd = lobby.updateSettings("c0", {
    lan_only: false,
    transport_order: ["p2p", "relay"],
  });
  assert.equal(upd.ok, true);
  assert.equal(lobby.toLobbyState(false).lan_only, false);
  assert.deepEqual(lobby.toLobbyState(false).transport_order, ["p2p", "relay"]);

  // Non-host cannot update transport_order
  const denied = lobby.updateSettings("c1", { transport_order: ["relay"] });
  assert.equal(denied.ok, false);
  if (!denied.ok) assert.equal(denied.code, "not_host");
});
