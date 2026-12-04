// T-81: Cloudflare Realtime TURN — kısa ömürlü ICE kimlikleri.
// Anahtar (TURN_KEY_ID / TURN_KEY_API_TOKEN) yalnız Worker'da kalır; lobi üyesine `ice{servers}` ile yalnız
// süreli kullanıcı adı/parola gider. Kimlik alınamazsa istemci STUN ile devam eder (P2P olmazsa relay).

export interface TurnEnv {
  TURN_KEY_ID?: string;
  TURN_KEY_API_TOKEN?: string;
}

export interface IceServer {
  urls: string[];
  username?: string;
  credential?: string;
}

/** Kimlik ömrü: 4 saat; kalan süre 1 saatin altına inince yenilenir (her istemci en az 3 saatlik kimlik alır). */
export const TURN_TTL_SEC = 4 * 3600;
export const TURN_REFRESH_MARGIN_SEC = 3600;
export const TURN_FETCH_TIMEOUT_MS = 3000;
const MAX_URLS = 8;

/**
 * API yanıtını istemciye gidecek listeye çevirir.
 * - Yeni uç (`generate-ice-servers`) dizi, eski uç (`generate`) tek nesne döner: ikisi de kabul edilir.
 * - Port 53 adresleri atılır (tarayıcılar engeller, ICE toplamayı geciktirir; Cloudflare belgesinin önerisi).
 * - Yalnız stun:/turn:/turns: adresleri ve metin kullanıcı adı/parola geçer.
 */
export function normalizeIceServers(body: unknown): IceServer[] {
  if (!body || typeof body !== "object") return [];
  const raw = (body as { iceServers?: unknown }).iceServers;
  const list = Array.isArray(raw) ? raw : raw && typeof raw === "object" ? [raw] : [];
  const out: IceServer[] = [];
  for (const entry of list) {
    if (!entry || typeof entry !== "object") continue;
    const e = entry as { urls?: unknown; username?: unknown; credential?: unknown };
    const urlsRaw = Array.isArray(e.urls) ? e.urls : typeof e.urls === "string" ? [e.urls] : [];
    const urls = urlsRaw
      .filter((u): u is string => typeof u === "string" && /^(stun|turns?):/.test(u))
      .filter((u) => !/:53(\?|$)/.test(u))
      .slice(0, MAX_URLS);
    if (urls.length === 0) continue;
    const s: IceServer = { urls };
    if (typeof e.username === "string" && typeof e.credential === "string") {
      s.username = e.username;
      s.credential = e.credential;
    } else if (urls.some((u) => u.startsWith("turn"))) {
      continue; // kimliksiz TURN işe yaramaz
    }
    out.push(s);
  }
  return out;
}

export function turnConfigured(env: TurnEnv): boolean {
  return Boolean(env.TURN_KEY_ID && env.TURN_KEY_API_TOKEN);
}

type FetchFn = (input: string, init: RequestInit) => Promise<Response>;

/** İzole başına önbellek (DO örneği); süre dolmadan yeniden API çağrılmaz. */
export class TurnCredentialCache {
  private servers: IceServer[] = [];
  private expiresAtMs = 0;
  private inflight: Promise<IceServer[]> | null = null;

  constructor(private readonly fetchFn: FetchFn = (i, init) => fetch(i, init)) {}

  async get(env: TurnEnv, nowMs: number): Promise<IceServer[]> {
    if (!turnConfigured(env)) return [];
    if (this.servers.length > 0 && nowMs < this.expiresAtMs - TURN_REFRESH_MARGIN_SEC * 1000) {
      return this.servers;
    }
    if (!this.inflight) {
      this.inflight = this.fetchServers(env, nowMs).finally(() => {
        this.inflight = null;
      });
    }
    return this.inflight;
  }

  private async fetchServers(env: TurnEnv, nowMs: number): Promise<IceServer[]> {
    const url = `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(env.TURN_KEY_ID!)}/credentials/generate-ice-servers`;
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), TURN_FETCH_TIMEOUT_MS);
    try {
      const res = await this.fetchFn(url, {
        method: "POST",
        headers: { Authorization: `Bearer ${env.TURN_KEY_API_TOKEN}`, "Content-Type": "application/json" },
        body: JSON.stringify({ ttl: TURN_TTL_SEC }),
        signal: ctrl.signal,
      });
      if (!res.ok) {
        console.warn(`turn: kimlik alınamadı (HTTP ${res.status})`);
        return this.servers; // eldeki (süresi yaklaşan) kimlik varsa onu kullan
      }
      const servers = normalizeIceServers(await res.json());
      if (servers.length > 0) {
        this.servers = servers;
        this.expiresAtMs = nowMs + TURN_TTL_SEC * 1000;
      }
      return this.servers;
    } catch (err) {
      console.warn(`turn: kimlik isteği başarısız: ${String(err)}`);
      return this.servers;
    } finally {
      clearTimeout(timer);
    }
  }
}
