# NETWORK — Çevrimiçi lobi ve maç protokolü (v1, BAĞLAYICI)

Sahibi: Opus (şef). Sunucu: Gemini "Net-Sunucu" (T-53). İstemci: Gemini "Net-İstemci" (T-54).
Değişiklik gerekiyorsa şefe sorulur; iki taraf da bu belgeye göre yazar.

## 1. Mimari

- **Barındırma:** mevcut Cloudflare Worker `gdg-games` (statik vitrin + oyun). Aynı Worker'a kod eklenir:
  `server/src/index.ts` (`main`), `/api/*` önce Worker'a gider (`assets.run_worker_first: ["/api/*"]`), geri kalanı statik.
- **Durum:** her lobi bir **Durable Object** (`LobbyRoom`, SQLite tabanlı, ücretsiz planda çalışır). Lobi listesi tek bir
  `LobbyIndex` Durable Object'te tutulur (id, ad, görünürlük, oyuncu sayısı, durum, son güncelleme). WebSocket Hibernation API.
- **Maç modeli: kilit adımlı (lockstep) komut senkronu.** `GameState` deterministiktir (CODE_CONTRACT §1). Sunucu oyun
  mantığı çalıştırmaz; yalnız girişleri toplar, sıraya koyar ve herkese aynı sırayla yayar. Her istemci aynı simülasyonu koşar.
- **Botlar** boş slotlarda her istemcide aynı tohumla deterministik çalışır (`BotBrain` seed = maç seed + slot × 7919).
- Bağımlılık yok: istemci Godot `WebSocketPeer` + `HTTPRequest`; sunucu yalnız Workers çalışma zamanı (npm paketi yok,
  `wrangler` dışında).

## 2. Kimlik ve sınırlar

- Hesap yok. İstemci ilk açılışta rastgele `client_id` (UUID) üretir ve `user://` içinde saklar; görünen ad (2–16 karakter,
  kırpılır, kontrol karakteri yok) kullanıcıdan alınır.
- Lobi: 2–4 oyuncu (`max_players`), boş slotlar isteğe göre bot (`fill_bots: true`).
- Parola: yalnız WebCrypto PBKDF2-SHA256 (60.000 yineleme, lobi başına 16 bayt rastgele tuz) özeti DO'da saklanır; düz metin loglanmaz.
- Sınırlar: mesaj ≤ 2 KB; istemci başına 3 sn pencerede ort. ≤ 40 mesaj/sn (≤ 120 mesaj/3 sn; kısa ağ takılması sonrası patlama tolere edilir; aşan bağlantı kapatılır, kod 4008); emoji ≤ 1/sn/oyuncu;
  lobi adı ≤ 24 karakter; boşta 10 dk kalan lobi kapanır; maç bitince lobi bekleme odasına döner.
- Kötüye kullanım sınırları (IP `CF-Connecting-IP` SHA-256 özeti ile, düz IP saklanmaz): IP başına lobi oluşturma ≤ 20/dk,
  aynı anda açık lobi ≤ 12, sunucu genelinde toplam açık lobi ≤ 200 (aşım → HTTP 429); IP başına eşzamanlı WS bağlantısı ≤ 48 (kampüs NAT: bir salon tek IP)
  (aşım → `err: rate`, kapatma kodu 4008). `LobbyIndex`'te 2 dk boyunca durum güncellemesi gelmeyen bayat lobiler listeden düşer.

## 3. HTTP uç noktaları (JSON)

| Yöntem | Yol | Gövde / Sorgu | Yanıt |
| --- | --- | --- | --- |
| GET | `/api/health` | — | `{ok: true, version}` |
| GET | `/api/lobbies` | — | `{lobbies: [{id, name, visibility, has_password, players, max_players, state, arena}]}` — yalnız `listed: true` olanlar |
| POST | `/api/lobbies` | `{name, visibility: "public"\|"private", password?: string, listed: bool, max_players: 2..4, arena: "hackathon"\|"campus", fill_bots: bool, v?: string}` | `{id, invite_code, invite_url, host_key}` |
| GET | `/api/lobbies/:id` | — | tek lobi özeti (listede olmasa da id bilen görür) |
| GET (WS) | `/api/lobbies/:id/ws` | `?client_id=&name=&v=` | WebSocket yükseltme (kimlik ilk `auth` mesajında gider; geriye uyum için bir sürüm daha sorgudaki `password`/`invite`/`host_key` kabul edilir) |

- `visibility: "public"` → parolasız herkes katılır. `"private"` → `password` VEYA geçerli `invite` kodu gerekir.
- `listed`: private lobi de listede görünebilir (kilit simgesiyle); `false` ise yalnız davet linkiyle bulunur.
- `invite_url` = `https://games.selcukdinc.dev/games/bug-bash-arena/?join=<id>&invite=<invite_code>`. Oyun açılışta bu
  sorgu parametrelerini okur (web'de `JavaScriptBridge`) ve doğrudan katılma ekranına gider.
- `v`: istemcinin `NetProtocol.build_id()` değeri (`application/config/version` + BotBrain/MatchConfig/GameState FNV-1a özeti); sürüm uyuşmazlığında (`err: version` / kapatma kodu `4010`) istemci yenileme ekranı gösterir.
- `host_key` yalnız lobiyi açana döner; ev sahibi yetkisi (başlat, at, ayar) için ilk WS `auth` mesajında gönderilir.
- CORS ve Origin zorunluluğu: `/api/*` uç noktaları yalnız `https://games.selcukdinc.dev`, `https://*.selcukdinc2508.workers.dev` önizlemeleri ve yerel geliştirmede `http://localhost:*` / `http://127.0.0.1:*` kökenlerinden (`Origin`) kabul edilir; diğer kökenlere HTTP `403` dönülür (`GET /api/health` sağlık yoklamaları ve aynı kökenli tarayıcı `GET` istekleri hariç).

## 4. WebSocket mesajları (JSON, her mesajda `t` = tür)

İstemci → sunucu:

| t | Alanlar | Not |
| --- | --- | --- |
| `auth` | `{password?, invite?, host_key?}` | WS açılınca **ilk mesaj** olarak 3 sn içinde gönderilmelidir (aksi halde bağlantı `4001` ile kapatılır). Herkese açık lobide boş `{t: "auth"}` yeterlidir. |
| `pong` | `n` | sunucunun `ping.n` değerini geri yollar |
| `ready` | `on: bool` | bekleme odasında hazır |
| `settings` | `{arena?, max_players?, fill_bots?, visibility?, listed?, password?}` | yalnız ev sahibi |
| `kick` | `slot` | yalnız ev sahibi |
| `start` | — | yalnız ev sahibi; en az 2 insan ya da 1 insan + bot doluluğu |
| `in` | `f: int, c: [[mx, my, b, a], ...]` | maç girişi: `f` hedef kare, `c` o karedeki 3 tick'in komutları (aşağıya bak) |
| `emoji` | `k: string` | GDG emoji anahtarı (§6) |
| `avatar` | `data: string` | profil fotoğrafı (base64, ham ≤ 12 KB, yalnız WebP/JPEG/PNG; `""` = kaldır); yalnız bekleme odasında, 10 sn'de 1 (§6a) |
| `sig` | `to: slot, k: "offer"\|"answer"\|"ice"\|"bye", d: string` | WebRTC el sıkışması (T-71, P2P ev sahibi modu). Yalnız ev sahibi ↔ misafir (yıldız). `d` opak (SDP / ICE aday JSON'u), ≤ 7 KB; mesaj ≤ 8 KB (genel 2 KB sınırının istisnası); istemci başına 10 sn'de ≤ 80. Geçersiz hedef → `err: bad_msg`. |
| `bye` | — | çıkış |

Sunucu → istemci:

| t | Alanlar | Not |
| --- | --- | --- |
| `welcome` | `you: {client_id, slot, host: bool}, lobby: LobbyState` | bağlanınca |
| `lobby` | `LobbyState` | her değişiklikte ve 1 sn'de bir (ping güncellemesi) |
| `ping` | `n` | 1 sn'de bir; RTT sunucuda ölçülür |
| `start` | `seed, arena, slots: [{slot, kind: "human"\|"bot", client_id?, name, level?}], tick_rate: 60, ticks_per_frame: 3, input_delay: 3–6, start_frame: 0` | maç başlar |
| `fr` | `f: int, c: [[[mx,my,b,a]×3] \| null, ...4 slot]` | kesinleşmiş kare: her insan slot için 3 tick'lik komut (gelmediyse `null` = boş komut) |
| `sig` | `from: slot, k, d` | hedef oyuncuya aktarılan WebRTC el sıkışması (içerik değiştirilmez) |
| `emoji` | `slot, k` | herkese yayılır (bekleme odasında ve maçta) |
| `avatar` | `slot, data` | oyuncunun profil fotoğrafı (base64 veya `""`); değişiklikte herkese, yeni katılana `welcome` sonrası mevcut avatarlar tek tek gönderilir (§6a) |
| `left` | `slot, from_f?` | oyuncu ayrıldı; maçta WS kopunca 10 sn tolerans sonrası bota devredilir (`level: 1`), herkes aynı karede devralır: `from_f` alanıyla |
| `catchup` | `from_f, frames: [{f, c}, ...], events: [{t: "left", slot, from_f}, ...]` | maç içi (tolerans içinde) yeniden bağlanan oyuncuya kaçırılan kesinleşmiş kareler (son 30 sn / 600 kare tamponu) ve `from_f` sonrası diğer oyuncular için yayınlanan tüm `left` olayları |
| `end` | `reason` | maç bitti / lobi kapandı |
| `err` | `code, msg` | `bad_password`, `full`, `not_found`, `not_host`, `rate`, `bad_msg`, `desync`, `too_late`, `version` |

`LobbyState` = `{id, name, visibility, listed, has_password, max_players, arena, fill_bots, state: "waiting"|"playing",
players: [{slot, name, ping_ms, ready, host, connected}], invite_url?}` (`invite_url` yalnız ev sahibine).

## 5. Kilit adımlı maç akışı

- Simülasyon 60 Hz; ağ **karesi** = 3 tick (20 kare/sn). Kare `f`, tick `3f .. 3f+2`'yi kapsar.
- İstemci kendi girişini `input_delay` kare ileriye yollar (`in.f = f + input_delay`). Sunucu bunu maç başında en yüksek insan pinginden seçer: `clamp(ceil((rtt + 40) / 50) + (rtt > 200 ? 1 : 0), 3, 8)` (T-58 ölçümü: 2 kare ~100 ms RTT'de girdilerin çoğunu geç bırakıyordu).
  `c` = o karenin 3 tick'i için `[mx, my, b, a]` (mx,my ∈ {-1,0,1}, tek eksen; b,a ∈ {0,1} kenar tetikli).
- Sunucu her 50 ms'de bir sıradaki kareyi kesinleştirir: o kare için gelen tüm insan girişlerini toplayıp `fr` yayar.
  Geç gelen giriş bir sonraki kareye kaydırılmaz, **atılır** (`null`) — böylece kimse sunucuyu bekletemez.
- İstemci `fr.f` gelmeden o kareyi simüle etmez (gerekirse bekler; tampon 2–6 kare). Kare gelince 3 tick'i
  `GameState.step(TICK, cmds)` ile **tek tek** koşar; botların komutu her tick'te `BotBrain.command(state)` ile o anda üretilir.
  Görsel interpolasyon aynı kalır.
- Senkron kontrolü: her 60 karede (3 sn) istemci `in` mesajına `h` alanı ekler = `GameState` özet sağlaması (oyuncu konumları,
  bombalar, grid için basit FNV-1a). Sunucu farklı `h` görürse `err: desync` yayar; istemci "Senkron bozuldu" gösterip
  bekleme odasına döner. (v1'de düzeltme yok, yalnız tespit.)
- Tur/maç sonu sim'den gelir; sunucu `fr` yayınına devam eder. Maç bitince ev sahibi `start` ile yenisini başlatabilir.
- **Kopuş toleransı ve maç içi yeniden bağlanma:** Maç sırasında WS beklenmedik biçimde kapanırsa sunucu oyuncuyu hemen
  bota devretmez; **10 sn** bekler (istemcinin 1+2+4 sn = 7 sn'lik 3 yeniden bağlanma denemesini karşılar; bu sürede oyuncunun
  kare girdileri `null` kesinleşir). Oyuncu 10 sn içinde aynı `client_id` ile dönerse sırayla `welcome` + `start` (aynı
  `seed`/`slots`) + `catchup {from_f, frames, events}` gönderilir (`events` alanı `from_f` sonrası diğer oyuncular için
  yayınlanan tüm `left` olaylarını içerir). 10 sn içinde dönülmezse `left {slot, from_f}` yayılır ve bot devri **kalıcı**
  olur; bu noktadan sonra (veya 30 sn / 600 kare tamponu aşıldığında) gelen yeniden bağlanma isteği `err: too_late` (kapatma
  kodu `4009`) ile reddedilir.

## 6. Emoji

- Anahtarlar sabit liste, `games/bug-bash-arena/assets/ui/emoji/<k>.png` (Neon-2, T-52): GDG'ye özgü 12 çıkartma.
  İstemci listede olmayan anahtarı göstermez; sunucu yalnız `^[a-z0-9_]{1,24}$` geçirir.
- Gösterim: bekleme odasında oyuncu satırında, maçta ilgili karakterin üstünde 1,5 sn yükselip sönen balon. Herkes görür.
- Kısayol: masaüstünde 1–8 tuşları (yalnız çevrimiçi maçta), dokunmatikte sağ üstte emoji düğmesi → ızgara.

## 6a. Profil fotoğrafı (avatar)

- İstemci bekleme odasında (`state == "waiting"`) `{t: "avatar", data: "<base64>"}` yollar (`data: ""` mevcut fotoğrafı kaldırır).
- Boyut sınırları: genel 2 KB WS mesaj sınırı korunur; yalnız `avatar` türü için ham JSON mesajı ≤ 16,5 KB (16.896 B) ve çözülmüş görüntü ≤ 12 KB (12.288 B; 96×96 kare kırpılmış WebP/JPEG önerilir) kabul edilir.
- Tür doğrulaması (magic byte): yalnız **WebP** (`RIFF....WEBP`), **JPEG** (`FF D8 FF`) veya **PNG** (`89 50 4E 47 0D 0A 1A 0A`) geçirilir; diğer tüm içerikler ve bozuk base64 `err: bad_msg` ile reddedilir. Başlıktan okunan görüntü boyutu **en çok 256×256 px** olmalıdır (küçük dosyada dev boyut bildiren "decompression bomb" istemcide bellek tüketmesin); boyutu okunamayan başlıklar reddedilir.
- Hız ve aşama sınırı: oyuncu başına 10 sn'de en fazla 1 değişiklik (aşım → `err: rate`, bağlantı kapanmaz). Maç sürerken (`state == "playing"`) `avatar` mesajı `err: bad_msg` ile reddedilir; kilit adımlı `fr` akışını etkilemez.
- Depolama ve yaşam döngüsü: yalnız `LobbyRoom` Durable Object belleğinde tutulur (kalıcı depolama yok; 1 sn'lik `lobby` yayınına girmez). Değişiklikte herkese `{t: "avatar", slot, data}` yayılır; lobiye yeni katılana `welcome` hemen ardından mevcut oyuncuların avatarları tek tek gönderilir. Oyuncu lobiden çıkınca veya lobi kapanınca silinir.

## 7. Ping

- Sunucu 1 sn'de bir `ping{n}` yollar, `pong{n}` ile RTT ölçer, son 5 ölçümün medyanını `ping_ms` olarak `LobbyState`'e koyar.
- İstemci her oyuncunun `ping_ms` değerini bekleme odasında ve maçta HUD kartında gösterir
  (≤ 80 ms yeşil, ≤ 160 sarı, üstü kırmızı).

## 8. Test

- Sunucu: `server/test/` altında Workers çalışma zamanına bağımlı olmayan saf mantık testleri (kare kesinleştirme, hız sınırı,
  parola, davet) — `node --test` ile; ve `wrangler dev` üzerinde 2 sahte istemcili uçtan uca betik `tools/net_e2e.py`.
- İstemci: GUT — komut kodlama/çözme, kare tamponu, aynı `fr` dizisini iki ayrı `GameState`'e uygulayınca aynı özet
  (determinizm testi, botlu 4 oyuncu, 2000 tick).

## 9. Çalıştırma

### Yerel geliştirme
```bash
# 1. Sunucu geliştirme bağımlılıklarını kur (yalnız @cloudflare/workers-types ve typescript)
npm --prefix server install

# 2. Yerel Worker + Durable Objects + statik site sunucusunu başlat (varsayılan http://127.0.0.1:8787)
npx --yes wrangler@4 dev
```

### Testler ve derleme doğrulama
```bash
# Saf mantık birim testleri (Workers çalışma zamanına bağımlı değil)
npx tsc -p server
node --test server/test

# Uçtan uca test (wrangler dev üzerinde 2 sahte istemci, yalnız Python 3 stdlib)
python3 tools/net_e2e.py

# Worker paketleme doğrulaması (canlıya yükleme yapmaz)
npx --yes wrangler@4 deploy --dry-run --outdir /tmp/gdg-games-worker-dryrun
```


## 10. P2P ev sahibi modu (T-71..T-79, taslak — ayrıntı: docs/P2P_HOST_PLAN.md)

- Bekleme odasında ev sahibi her misafire WebRTC DataChannel açar (`sig` ile; teklif ev sahibinden). Ping 5 Hz (`{t:"p"|"po", ts}`).
- Tüm misafirler hazırsa ev sahibi `start{mode:"p2p", tpf: 1|3, d}` yollar (RTT p95 ≤ 60 ms → tpf=1). DO seed/slotları üretir,
  `start`'a `mode`, `host_slot`, `ticks_per_frame`, `input_delay` ekler ve **kare zamanlayıcısı çalıştırmaz**. Değilse bugünkü relay.
- Kareyi ev sahibinin tarayıcısı (`HostAuthority`) kesinleştirir: ev sahibinin girdisi aynı tick'te, misafirinki `in{f,c}` ile.
  Bağlantı mesajları: `in`, `h{f,h}` (özet, f = sim karesi), `fr`, `left`, `abort{reason}`.
- Misafir bağlantısı koparsa slot bota devredilir; ev sahibi 30 sn sessiz kalırsa / bağlantı koparsa misafirde maç biter.
- Web şablonunda `module_webrtc_enabled=yes` gerekir; desteklenmeyen ortamda (headless, eski şablon) otomatik relay. `?net=relay` P2P'yi kapatır.

### 10.1 TURN (T-81)

- Worker'da gizli değerler: `TURN_KEY_ID`, `TURN_KEY_API_TOKEN` (`npx wrangler secret put …`; yerelde `.dev.vars`, repoya girmez).
- DO, `welcome`'dan hemen sonra (beklemeden) `{t:"ice", servers:[{urls:[…], username?, credential?}]}` yollar.
  Kimlik Cloudflare Realtime `…/credentials/generate-ice-servers` ile 4 saatlik üretilir, DO örneğinde önbelleklenir
  (kalan < 1 saat ise yenilenir); port 53 adresleri atılır. Anahtar yoksa ya da API hata verirse mesaj gönderilmez.
- İstemci listeyi doğrular (`NetProtocol.sanitize_ice_servers`: yalnız stun:/turn:/turns:, kimliksiz TURN atılır) ve
  `P2PMesh.ice_config()` ile RTCPeerConnection'a verir; gelmezse varsayılan STUN.
- `?net=turn`: yalnız TURN adayları (`iceTransportPolicy: "relay"`), tanı/test için. `__netStats.turn` kimliğin geldiğini gösterir.
