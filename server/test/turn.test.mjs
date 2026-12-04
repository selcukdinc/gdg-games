import test from "node:test";
import assert from "node:assert/strict";
import { TURN_TTL_SEC, TURN_REFRESH_MARGIN_SEC, TurnCredentialCache, normalizeIceServers } from "../dist/turn.js";

const API_BODY = {
  iceServers: [
    { urls: ["stun:stun.cloudflare.com:3478", "stun:stun.cloudflare.com:53"] },
    {
      urls: [
        "turn:turn.cloudflare.com:3478?transport=udp",
        "turn:turn.cloudflare.com:53?transport=udp",
        "turn:turn.cloudflare.com:3478?transport=tcp",
        "turns:turn.cloudflare.com:5349?transport=tcp",
        "turns:turn.cloudflare.com:443?transport=tcp",
      ],
      username: "u1",
      credential: "c1",
    },
  ],
};

test("normalizeIceServers: dizi biçimi, port 53 atılır, kimlik korunur", () => {
  const out = normalizeIceServers(API_BODY);
  assert.deepEqual(out, [
    { urls: ["stun:stun.cloudflare.com:3478"] },
    {
      urls: [
        "turn:turn.cloudflare.com:3478?transport=udp",
        "turn:turn.cloudflare.com:3478?transport=tcp",
        "turns:turn.cloudflare.com:5349?transport=tcp",
        "turns:turn.cloudflare.com:443?transport=tcp",
      ],
      username: "u1",
      credential: "c1",
    },
  ]);
});

test("normalizeIceServers: eski tek nesne biçimi, kimliksiz TURN ve çöp", () => {
  assert.deepEqual(
    normalizeIceServers({ iceServers: { urls: "turn:t.example:3478", username: "a", credential: "b" } }),
    [{ urls: ["turn:t.example:3478"], username: "a", credential: "b" }],
  );
  assert.deepEqual(normalizeIceServers({ iceServers: [{ urls: ["turn:t.example:3478"] }] }), [], "kimliksiz TURN");
  assert.deepEqual(normalizeIceServers({ iceServers: [{ urls: ["http://evil", 5] }] }), []);
  assert.deepEqual(normalizeIceServers(null), []);
  assert.deepEqual(normalizeIceServers({}), []);
});

function fakeFetch(responses) {
  const calls = [];
  const fn = async (url, init) => {
    calls.push({ url, init });
    const r = responses.shift();
    if (r instanceof Error) throw r;
    return { ok: r.status === 200, status: r.status, json: async () => r.body };
  };
  return { fn, calls };
}

const ENV = { TURN_KEY_ID: "abc123", TURN_KEY_API_TOKEN: "tok" };

test("TurnCredentialCache: anahtar yoksa çağrı yok", async () => {
  const f = fakeFetch([]);
  const c = new TurnCredentialCache(f.fn);
  assert.deepEqual(await c.get({}, 0), []);
  assert.equal(f.calls.length, 0);
});

test("TurnCredentialCache: tek çağrı, istek biçimi, önbellek ve yenileme", async () => {
  const f = fakeFetch([{ status: 200, body: API_BODY }, { status: 200, body: API_BODY }]);
  const c = new TurnCredentialCache(f.fn);
  const [a, b] = await Promise.all([c.get(ENV, 0), c.get(ENV, 0)]);
  assert.equal(f.calls.length, 1, "eşzamanlı istekler tek API çağrısında birleşir");
  assert.equal(a, b);
  assert.equal(f.calls[0].url, "https://rtc.live.cloudflare.com/v1/turn/keys/abc123/credentials/generate-ice-servers");
  assert.equal(f.calls[0].init.method, "POST");
  assert.equal(f.calls[0].init.headers.Authorization, "Bearer tok");
  assert.deepEqual(JSON.parse(f.calls[0].init.body), { ttl: TURN_TTL_SEC });
  const fresh = (TURN_TTL_SEC - TURN_REFRESH_MARGIN_SEC) * 1000 - 1;
  await c.get(ENV, fresh);
  assert.equal(f.calls.length, 1, "süre dolmadan önbellekten");
  await c.get(ENV, fresh + 2);
  assert.equal(f.calls.length, 2, "kalan süre 1 saatin altında: yenile");
});

test("TurnCredentialCache: API hatasında eldeki kimlik, hiç yoksa boş", async () => {
  const f = fakeFetch([{ status: 500, body: {} }, { status: 200, body: API_BODY }, new Error("ağ"), { status: 401, body: {} }]);
  const c = new TurnCredentialCache(f.fn);
  assert.deepEqual(await c.get(ENV, 0), [], "ilk istek 500");
  assert.equal((await c.get(ENV, 0)).length, 2, "sonraki istek başarılı");
  const late = (TURN_TTL_SEC - TURN_REFRESH_MARGIN_SEC) * 1000 + 1;
  assert.equal((await c.get(ENV, late)).length, 2, "ağ hatası: eldeki kimlik");
  assert.equal((await c.get(ENV, late)).length, 2, "401: eldeki kimlik");
});
