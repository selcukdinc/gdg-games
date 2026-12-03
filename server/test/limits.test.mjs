import test from "node:test";
import assert from "node:assert/strict";
import {
  EmojiRateLimiter,
  MAX_MESSAGE_BYTES,
  MAX_MESSAGES_PER_SEC,
  SlidingWindowRateLimiter,
  computeMedianPing,
  isMessageWithinSizeLimit,
  isValidEmojiKey,
  recordPingSample,
  sanitizeLobbyName,
  sanitizePlayerName,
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
