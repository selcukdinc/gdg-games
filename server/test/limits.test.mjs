import test from "node:test";
import assert from "node:assert/strict";
import {
  AVATAR_COOLDOWN_MS,
  AbuseTracker,
  EmojiRateLimiter,
  MAX_AVATAR_BYTES,
  MAX_MESSAGE_BYTES,
  MAX_MESSAGES_PER_SEC,
  SlidingWindowRateLimiter,
  computeMedianPing,
  isMessageWithinAvatarLimit,
  isMessageWithinSizeLimit,
  isValidEmojiKey,
  recordPingSample,
  sanitizeLobbyName,
  sanitizePlayerName,
  validateAvatarData,
} from "../dist/limits.js";

test("message size limit enforces 2 KB UTF-8 cap", () => {
  assert.equal(isMessageWithinSizeLimit("a".repeat(MAX_MESSAGE_BYTES)), true);
  assert.equal(isMessageWithinSizeLimit("a".repeat(MAX_MESSAGE_BYTES + 1)), false);
  // Multi-byte UTF-8 characters (2 bytes each)
  assert.equal(isMessageWithinSizeLimit("ş".repeat(1024)), true);
  assert.equal(isMessageWithinSizeLimit("ş".repeat(1025)), false);
});

test("SlidingWindowRateLimiter enforces 40 msg/sec and resets after 1s", () => {
  const limiter = new SlidingWindowRateLimiter(MAX_MESSAGES_PER_SEC, 1000);
  const t0 = 10_000;
  for (let i = 0; i < 40; i++) {
    assert.equal(limiter.allow("c1", t0 + i), true);
  }
  // 41st message within 1s is rejected
  assert.equal(limiter.allow("c1", t0 + 500), false);
  // Different client unaffected
  assert.equal(limiter.allow("c2", t0 + 500), true);
  // After 1000ms past first message, allowed again
  assert.equal(limiter.allow("c1", t0 + 1000), true);
});

test("EmojiRateLimiter enforces 1 emoji/sec per player", () => {
  const limiter = new EmojiRateLimiter(1000);
  assert.equal(limiter.allow("c1", 5000), true);
  assert.equal(limiter.allow("c1", 5500), false);
  assert.equal(limiter.allow("c1", 5999), false);
  assert.equal(limiter.allow("c1", 6000), true);
});

test("name and emoji validation follow NETWORK §2 and §6", () => {
  assert.equal(sanitizePlayerName("  Selçuk\x00\x07  "), "Selçuk");
  assert.equal(sanitizePlayerName("A"), null);
  assert.equal(sanitizePlayerName("12345678901234567890"), "1234567890123456");

  assert.equal(sanitizeLobbyName("  GDG Arena\n "), "GDG Arena");
  assert.equal(sanitizeLobbyName("   "), null);
  assert.equal(sanitizeLobbyName("x".repeat(30)), "x".repeat(24));

  assert.equal(isValidEmojiKey("dash_wave"), true);
  assert.equal(isValidEmojiKey("gg_123"), true);
  assert.equal(isValidEmojiKey("BadUpper"), false);
  assert.equal(isValidEmojiKey("bad-dash"), false);
  assert.equal(isValidEmojiKey("a".repeat(25)), false);
});

test("ping median keeps last 5 samples", () => {
  const samples = [];
  assert.equal(recordPingSample(samples, 40), 40);
  assert.equal(recordPingSample(samples, 100), 70);
  assert.equal(recordPingSample(samples, 20), 40);
  assert.equal(recordPingSample(samples, 80), 60);
  assert.equal(recordPingSample(samples, 60), 60); // [20, 40, 60, 80, 100] -> 60
  // 6th sample drops 40 -> [100, 20, 80, 60, 10] sorted [10, 20, 60, 80, 100] -> 60
  assert.equal(recordPingSample(samples, 10), 60);
  assert.equal(samples.length, 5);
  assert.equal(computeMedianPing([]), 0);
});

test("AbuseTracker enforces <= 3 open lobbies/IP, <= 5 creates/min/IP, and <= 200 total", () => {
  const tracker = new AbuseTracker({ maxCreatePerMinPerIp: 5, maxOpenLobbiesPerIp: 3 });
  const t0 = 100_000;

  // 3 open lobbies allowed for ip1
  assert.equal(tracker.reserveLobby("ip1", "l1", 0, t0).ok, true);
  assert.equal(tracker.reserveLobby("ip1", "l2", 1, t0 + 100).ok, true);
  assert.equal(tracker.reserveLobby("ip1", "l3", 2, t0 + 200).ok, true);

  // 4th concurrent open lobby for ip1 rejected
  const r4 = tracker.reserveLobby("ip1", "l4", 3, t0 + 300);
  assert.equal(r4.ok, false);
  if (!r4.ok) assert.equal(r4.code, "rate");

  // Release 2 lobbies so concurrent count is 1, then create 2 more (total 5 creates in 1 min)
  tracker.releaseLobby("l1");
  tracker.releaseLobby("l2");
  assert.equal(tracker.reserveLobby("ip1", "l4", 1, t0 + 400).ok, true);
  assert.equal(tracker.reserveLobby("ip1", "l5", 2, t0 + 500).ok, true);

  // Release l3 so concurrent count is 2 (< 3), but 6th create within 60s must be rejected
  tracker.releaseLobby("l3");
  const r6 = tracker.reserveLobby("ip1", "l6", 2, t0 + 600);
  assert.equal(r6.ok, false);
  if (!r6.ok) assert.equal(r6.code, "rate");

  // After 60 seconds, ip1 can create again
  assert.equal(tracker.reserveLobby("ip1", "l6", 2, t0 + 60_001).ok, true);

  // Total open lobbies cap (200) blocks even a fresh IP
  const rFull = tracker.reserveLobby("ip2", "l201", 200, t0 + 60_100);
  assert.equal(rFull.ok, false);
  if (!rFull.ok) assert.equal(rFull.code, "rate");
});

test("AbuseTracker enforces <= 8 WebSocket connections per IP and releases cleanly", () => {
  const tracker = new AbuseTracker({ maxWsPerIp: 8 });
  for (let i = 0; i < 8; i++) {
    assert.equal(tracker.acquireWs("ip1", `c${i}`).ok, true);
  }
  const over = tracker.acquireWs("ip1", "c8");
  assert.equal(over.ok, false);
  if (!over.ok) assert.equal(over.code, "rate");

  // Another IP is unaffected
  assert.equal(tracker.acquireWs("ip2", "other0").ok, true);

  // Releasing one slot allows a new connection
  tracker.releaseWs("c0");
  assert.equal(tracker.acquireWs("ip1", "c8").ok, true);
  assert.equal(tracker.activeWsCount, 9);
});

test("inputDelayForPing: 3..6 kare, ping arttıkça artar", async () => {
  const { inputDelayForPing } = await import("../dist/limits.js").catch(() => import("../dist/src/limits.js"));
  assert.equal(inputDelayForPing(0), 3);
  assert.equal(inputDelayForPing(100), 3);
  assert.equal(inputDelayForPing(120), 4);
  assert.equal(inputDelayForPing(150), 4);
  assert.equal(inputDelayForPing(200), 5);
  assert.equal(inputDelayForPing(250), 7);
  assert.equal(inputDelayForPing(900), 8);
});

test("3 sn pencere: 1,2 sn takılma sonrası patlama kabul, sürekli 60/sn reddedilir", async () => {
  const { SlidingWindowRateLimiter, MAX_MESSAGES_PER_SEC, MSG_RATE_WINDOW_SEC } = await import("../dist/limits.js");
  const rl = new SlidingWindowRateLimiter(MAX_MESSAGES_PER_SEC * MSG_RATE_WINDOW_SEC, MSG_RATE_WINDOW_SEC * 1000);
  let t = 0, ok = true;
  for (let i = 0; i < 40; i++) { ok = ok && rl.allow("a", t); t += 50; }      // 2 sn normal 20/sn
  t += 1200;                                                                  // takılma
  for (let i = 0; i < 24; i++) ok = ok && rl.allow("a", t);                   // biriken 24 `in` aynı anda
  for (let i = 0; i < 40; i++) { ok = ok && rl.allow("a", t); t += 50; }      // normal devam
  assert.equal(ok, true);
  const rl2 = new SlidingWindowRateLimiter(MAX_MESSAGES_PER_SEC * MSG_RATE_WINDOW_SEC, MSG_RATE_WINDOW_SEC * 1000);
  let rejected = false; t = 0;
  for (let i = 0; i < 300; i++) { if (!rl2.allow("b", t)) rejected = true; t += 1000 / 60; }
  assert.equal(rejected, true);
});

test("AbuseTracker WS quota TTL prunes unrefreshed entries after 3 minutes and heartbeat keeps them alive", () => {
  const tracker = new AbuseTracker({ maxWsPerIp: 2 });
  const t0 = 1_000_000;

  assert.equal(tracker.acquireWs("ip1", "alive", t0).ok, true);
  assert.equal(tracker.acquireWs("ip1", "leaked", t0).ok, true);
  assert.equal(tracker.acquireWs("ip1", "third", t0 + 1000).ok, false);

  // At +2 min, heartbeat refreshes "alive" only
  tracker.heartbeatWs(["alive"], t0 + 120_000);
  assert.equal(tracker.activeWsCount, 2);

  // At +3 min + 1s, "leaked" expires (>= 3 min since t0), while "alive" stays (only 61s since heartbeat)
  const pruned = tracker.pruneExpiredWs(t0 + 181_000);
  assert.equal(pruned, 1);
  assert.equal(tracker.activeWsCount, 1);

  // Slot freed -> new connection succeeds
  assert.equal(tracker.acquireWs("ip1", "third", t0 + 181_000).ok, true);
  assert.equal(tracker.activeWsCount, 2);
});

test("validateAvatarData validates WebP/JPEG/PNG magic bytes, 12 KB limit, and clear", () => {
  const toB64 = (bytes) => Buffer.from(bytes).toString("base64");

  // Valid PNG header
  const pngHdr = (w, h) => [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, (w >>> 24) & 255, (w >>> 16) & 255, (w >>> 8) & 255, w & 255, (h >>> 24) & 255, (h >>> 16) & 255, (h >>> 8) & 255, h & 255, 8, 2, 0, 0, 0];
  const png = toB64(pngHdr(96, 96));
  const rPng = validateAvatarData(png);
  assert.equal(rPng.ok, true);
  if (rPng.ok) assert.equal(rPng.mime, "image/png");

  // Valid JPEG header
  // SOI + APP0(len 4) + SOF0(len 11): 96x96
  const jpgHdr = (w, h) => [0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00, 0xff, 0xc0, 0x00, 0x0b, 0x08, (h >> 8) & 255, h & 255, (w >> 8) & 255, w & 255, 0x01, 0x01, 0x11, 0x00];
  const jpg = toB64(jpgHdr(96, 96));
  const rJpg = validateAvatarData(jpg);
  assert.equal(rJpg.ok, true);
  if (rJpg.ok) assert.equal(rJpg.mime, "image/jpeg");

  // Valid WebP header (RIFF....WEBP)
  // VP8L, 96x96: (w-1) | (h-1) << 14
  const lbits = (95 | (95 << 14)) >>> 0;
  const webpL = (bits) => [0x52, 0x49, 0x46, 0x46, 0x24, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x4c, 5, 0, 0, 0, 0x2f, bits & 255, (bits >>> 8) & 255, (bits >>> 16) & 255, (bits >>> 24) & 255, 0, 0, 0, 0, 0];
  const webp = toB64(webpL(lbits));
  const rWebp = validateAvatarData(webp);
  assert.equal(rWebp.ok, true);
  if (rWebp.ok) assert.equal(rWebp.mime, "image/webp");

  // Empty string clears avatar
  const rClear = validateAvatarData("");
  assert.deepEqual(rClear, { ok: true, data: "", mime: null });

  // Invalid MIME (GIF89a, SVG/HTML, plain text)
  assert.equal(validateAvatarData(toB64(Buffer.from("GIF89a......"))).ok, false);
  assert.equal(validateAvatarData(toB64(Buffer.from("<svg></svg>"))).ok, false);
  assert.equal(validateAvatarData("not!base64!").ok, false);

  // Size limit: exactly 12 KB passes, 12 KB + 1 byte fails
  const maxBuf = Buffer.alloc(MAX_AVATAR_BYTES);
  Buffer.from(jpgHdr(96, 96)).copy(maxBuf);
  const maxB64 = maxBuf.toString("base64");
  assert.equal(validateAvatarData(maxB64).ok, true);
  assert.equal(isMessageWithinAvatarLimit(JSON.stringify({ t: "avatar", data: maxB64 })), true);

  const overBuf = Buffer.alloc(MAX_AVATAR_BYTES + 1);
  Buffer.from(jpgHdr(96, 96)).copy(overBuf);
  assert.equal(validateAvatarData(overBuf.toString("base64")).ok, false);

  // Decompression bomb: küçük dosya ama dev boyut → reddedilir (T-68 inceleme)
  assert.equal(validateAvatarData(toB64(pngHdr(30000, 30000))).ok, false);
  assert.equal(validateAvatarData(toB64(pngHdr(256, 256))).ok, true);
  assert.equal(validateAvatarData(toB64(pngHdr(257, 10))).ok, false);
  assert.equal(validateAvatarData(toB64(jpgHdr(65000, 65000))).ok, false);
  assert.equal(validateAvatarData(toB64(webpL(((16383) | (16383 << 14)) >>> 0))).ok, false);
  // boyutu okunamayan (kesik) başlıklar reddedilir
  assert.equal(validateAvatarData(toB64([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00])).ok, false);

  // 10-second cooldown
  const avLimiter = new EmojiRateLimiter(AVATAR_COOLDOWN_MS);
  assert.equal(avLimiter.allow("c1", 10_000), true);
  assert.equal(avLimiter.allow("c1", 19_999), false);
  assert.equal(avLimiter.allow("c1", 20_000), true);
});

test("sig message validation and star-topology pairing (T-71)", async () => {
  const { validateSigMessage, isSigPairAllowed, isMessageWithinSigLimit, MAX_SIG_MESSAGE_BYTES, MAX_SIG_DATA_LEN } =
    await import("../dist/limits.js");
  assert.deepEqual(validateSigMessage({ t: "sig", to: 1, k: "offer", d: "v=0" }), { ok: true, to: 1, k: "offer", d: "v=0" });
  assert.equal(validateSigMessage({ t: "sig", to: 1, k: "bye" }).ok, true);
  assert.equal(validateSigMessage({ t: "sig", to: 4, k: "offer", d: "" }).ok, false);
  assert.equal(validateSigMessage({ t: "sig", to: 1.5, k: "offer", d: "" }).ok, false);
  assert.equal(validateSigMessage({ t: "sig", to: 1, k: "hack", d: "" }).ok, false);
  assert.equal(validateSigMessage({ t: "sig", to: 1, k: "ice", d: 5 }).ok, false);
  assert.equal(validateSigMessage({ t: "sig", to: 1, k: "offer", d: "x".repeat(MAX_SIG_DATA_LEN + 1) }).ok, false);
  // host <-> guest only
  assert.equal(isSigPairAllowed(true, false, 0, 1), true);
  assert.equal(isSigPairAllowed(false, true, 2, 0), true);
  assert.equal(isSigPairAllowed(false, false, 1, 2), false);
  assert.equal(isSigPairAllowed(true, true, 0, 0), false);
  assert.equal(isMessageWithinSigLimit("a".repeat(MAX_SIG_MESSAGE_BYTES)), true);
  assert.equal(isMessageWithinSigLimit("a".repeat(MAX_SIG_MESSAGE_BYTES + 1)), false);
});

test("parseP2PStart accepts only valid p2p mode/tpf/d (T-74)", async () => {
  const { parseP2PStart } = await import("../dist/limits.js");
  assert.deepEqual(parseP2PStart({ t: "start", mode: "p2p", tpf: 1, d: 4 }), { tpf: 1, d: 4 });
  assert.deepEqual(parseP2PStart({ t: "start", mode: "p2p", tpf: 3, d: 2 }), { tpf: 3, d: 2 });
  assert.equal(parseP2PStart({ t: "start" }), null);
  assert.equal(parseP2PStart({ t: "start", mode: "relay", tpf: 1, d: 4 }), null);
  assert.deepEqual(parseP2PStart({ t: "start", mode: "p2p", tpf: 2, d: 3 }), { tpf: 2, d: 3 });
  assert.equal(parseP2PStart({ t: "start", mode: "p2p", tpf: 4, d: 4 }), null);
  assert.equal(parseP2PStart({ t: "start", mode: "p2p", tpf: 1, d: 0 }), null);
  assert.equal(parseP2PStart({ t: "start", mode: "p2p", tpf: 1, d: 13 }), null);
  assert.equal(parseP2PStart({ t: "start", mode: "p2p", tpf: 1, d: 2.5 }), null);
});

test("validateTransportOrder accepts unique non-empty lan/p2p/relay lists and rejects invalid input", async () => {
  const { validateTransportOrder } = await import("../dist/limits.js");
  assert.deepEqual(validateTransportOrder(["lan", "p2p", "relay"]), ["lan", "p2p", "relay"]);
  assert.deepEqual(validateTransportOrder(["p2p"]), ["p2p"]);
  assert.deepEqual(validateTransportOrder(["relay", "lan"]), ["relay", "lan"]);
  assert.equal(validateTransportOrder([]), null);
  assert.equal(validateTransportOrder(["lan", "lan"]), null);
  assert.equal(validateTransportOrder(["lan", "p2p", "relay", "lan"]), null);
  assert.equal(validateTransportOrder(["ws"]), null);
  assert.equal(validateTransportOrder("p2p"), null);
});

test("parseDirectStart accepts both lan and p2p modes with valid tpf/d", async () => {
  const { parseDirectStart } = await import("../dist/limits.js");
  assert.deepEqual(parseDirectStart({ t: "start", mode: "lan", tpf: 1, d: 1 }), { mode: "lan", tpf: 1, d: 1 });
  assert.deepEqual(parseDirectStart({ t: "start", mode: "p2p", tpf: 1, d: 4 }), { mode: "p2p", tpf: 1, d: 4 });
  assert.deepEqual(parseDirectStart({ t: "start", mode: "p2p", tpf: 3, d: 2 }), { mode: "p2p", tpf: 3, d: 2 });
  assert.equal(parseDirectStart({ t: "start" }), null);
  assert.equal(parseDirectStart({ t: "start", mode: "relay", tpf: 1, d: 1 }), null);
  assert.deepEqual(parseDirectStart({ t: "start", mode: "lan", tpf: 2, d: 2 }), { mode: "lan", tpf: 2, d: 2 });
  assert.equal(parseDirectStart({ t: "start", mode: "lan", tpf: 4, d: 1 }), null);
  assert.equal(parseDirectStart({ t: "start", mode: "lan", tpf: 1, d: 0 }), null);
});
