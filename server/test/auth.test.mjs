import test from "node:test";
import assert from "node:assert/strict";
import {
  PBKDF2_ITERATIONS,
  buildInviteUrl,
  checkApiOrigin,
  checkJoinAuth,
  generateHostKey,
  generateInviteCode,
  generateLobbyId,
  generateSalt,
  hashPassword,
  isAllowedOrigin,
  verifyPassword,
} from "../dist/auth.js";

test("password hashing uses PBKDF2-SHA256 (>=50k iterations) with 16-byte per-lobby salt", async () => {
  assert.ok(PBKDF2_ITERATIONS >= 50_000, `Expected >= 50000 iterations, got ${PBKDF2_ITERATIONS}`);
  const salt1 = generateSalt();
  const salt2 = generateSalt();
  assert.equal(salt1.length, 32); // 16 random bytes in hex
  assert.notEqual(salt1, salt2);

  const hash1 = await hashPassword("secret123", salt1);
  const hash2 = await hashPassword("secret123", salt2);
  assert.equal(hash1.length, 64); // 256-bit PBKDF2-SHA256 hex
  assert.notEqual(hash1, hash2);

  assert.equal(await verifyPassword("secret123", salt1, hash1), true);
  assert.equal(await verifyPassword("wrong", salt1, hash1), false);
});

test("checkJoinAuth handles public, private password, invite code, and host_key", async () => {
  const salt = generateSalt();
  const hash = await hashPassword("gdg2026", salt);
  const inviteCode = generateInviteCode();
  const hostKey = generateHostKey();

  // Public lobby allows anyone without password
  const pub = await checkJoinAuth({
    visibility: "public",
    passwordHash: null,
    passwordSalt: null,
    inviteCode,
    hostKey,
  });
  assert.deepEqual(pub, { ok: true, isHost: false });

  // Private lobby rejects missing credentials
  const noCreds = await checkJoinAuth({
    visibility: "private",
    passwordHash: hash,
    passwordSalt: salt,
    inviteCode,
    hostKey,
  });
  assert.equal(noCreds.ok, false);
  if (!noCreds.ok) assert.equal(noCreds.code, "bad_password");

  // Private lobby rejects wrong password
  const wrongPw = await checkJoinAuth({
    visibility: "private",
    passwordHash: hash,
    passwordSalt: salt,
    inviteCode,
    hostKey,
    providedPassword: "nope",
  });
  assert.equal(wrongPw.ok, false);

  // Private lobby accepts correct password
  const okPw = await checkJoinAuth({
    visibility: "private",
    passwordHash: hash,
    passwordSalt: salt,
    inviteCode,
    hostKey,
    providedPassword: "gdg2026",
  });
  assert.deepEqual(okPw, { ok: true, isHost: false });

  // Private lobby accepts invite code without password
  const okInvite = await checkJoinAuth({
    visibility: "private",
    passwordHash: hash,
    passwordSalt: salt,
    inviteCode,
    hostKey,
    providedInvite: inviteCode,
  });
  assert.deepEqual(okInvite, { ok: true, isHost: false });

  // Private lobby accepts host_key and marks isHost
  const okHost = await checkJoinAuth({
    visibility: "private",
    passwordHash: hash,
    passwordSalt: salt,
    inviteCode,
    hostKey,
    providedHostKey: hostKey,
  });
  assert.deepEqual(okHost, { ok: true, isHost: true });
});

test("buildInviteUrl matches NETWORK §3 format", () => {
  const id = generateLobbyId();
  const code = generateInviteCode();
  const url = buildInviteUrl(id, code);
  assert.equal(
    url,
    `https://games.selcukdinc.dev/games/bug-bash-arena/?join=${id}&invite=${code}`
  );
});

test("isAllowedOrigin and checkApiOrigin enforce allowed origins and return 403 otherwise", () => {
  assert.equal(isAllowedOrigin("https://games.selcukdinc.dev"), true);
  assert.equal(isAllowedOrigin("https://pr72-gdg-games.selcukdinc2508.workers.dev"), true);
  assert.equal(isAllowedOrigin("http://127.0.0.1:8789"), true);
  assert.equal(isAllowedOrigin("http://localhost:8787"), true);

  assert.equal(isAllowedOrigin("https://evil.example.com"), false);
  assert.equal(isAllowedOrigin("https://games.selcukdinc.dev.evil.com"), false);
  assert.equal(isAllowedOrigin("http://games.selcukdinc.dev"), false);
  assert.equal(isAllowedOrigin(null), false);

  // Allowed origin passes
  assert.equal(
    checkApiOrigin({ origin: "https://games.selcukdinc.dev", pathname: "/api/lobbies", method: "POST" }),
    true
  );
  // Disallowed origin fails even on /api/health
  assert.equal(
    checkApiOrigin({ origin: "https://evil.example.com", pathname: "/api/health", method: "GET" }),
    false
  );
  // Health check without Origin is allowed
  assert.equal(
    checkApiOrigin({ origin: null, pathname: "/api/health", method: "GET" }),
    true
  );
  // POST without Origin is rejected
  assert.equal(
    checkApiOrigin({ origin: null, pathname: "/api/lobbies", method: "POST" }),
    false
  );
  // Same-origin browser GET without Origin is allowed on allowed host
  assert.equal(
    checkApiOrigin({
      origin: null,
      pathname: "/api/lobbies",
      method: "GET",
      secFetchSite: "same-origin",
      hostname: "games.selcukdinc.dev",
    }),
    true
  );
  // Cross-site GET without Origin is rejected
  assert.equal(
    checkApiOrigin({
      origin: null,
      pathname: "/api/lobbies",
      method: "GET",
      secFetchSite: "cross-site",
      hostname: "games.selcukdinc.dev",
    }),
    false
  );
});

test("v1.2: yerel ağ kökeni yalnız ALLOW_LAN_ORIGIN=1 iken kabul edilir", async () => {
  const { isLanDevOrigin } = await import("../dist/auth.js");
  assert.equal(isLanDevOrigin("http://192.168.1.20:8787", "1"), true);
  assert.equal(isLanDevOrigin("http://10.19.126.186:8787", "1"), true);
  assert.equal(isLanDevOrigin("http://172.20.0.5:8787", "1"), true);
  assert.equal(isLanDevOrigin("http://192.168.1.20:8787", undefined), false, "canlıda kapalı");
  assert.equal(isLanDevOrigin("https://192.168.1.20", "1"), false);
  assert.equal(isLanDevOrigin("http://8.8.8.8", "1"), false);
  assert.equal(isLanDevOrigin("http://evil.com", "1"), false);
});
