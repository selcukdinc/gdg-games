import test from "node:test";
import assert from "node:assert/strict";
import {
  buildInviteUrl,
  checkJoinAuth,
  generateHostKey,
  generateInviteCode,
  generateLobbyId,
  generateSalt,
  hashPassword,
  verifyPassword,
} from "../dist/auth.js";

test("password hashing uses per-lobby salt and verifies correctly", async () => {
  const salt1 = generateSalt();
  const salt2 = generateSalt();
  assert.notEqual(salt1, salt2);

  const hash1 = await hashPassword("secret123", salt1);
  const hash2 = await hashPassword("secret123", salt2);
  assert.equal(hash1.length, 64); // SHA-256 hex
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
