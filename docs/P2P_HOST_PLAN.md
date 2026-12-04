# P2P ev sahibi otoritesi: uygulama planı (taslak, 2026-12-04)

Durum: plan. Faz 0 (T-70) ve sinyalleşme aktarımı (T-74'ün `sig` parçası) `claude/p2p-host-net` dalında yapıldı.
Bağlayıcı protokol hâlâ `NETWORK.md`; bu belge onaylanınca §10 olarak oraya taşınır ve ADR-0006 yazılır.

## Amaç
Lobiyi kuranın tarayıcısı kare otoritesi olur, misafirler ona WebRTC DataChannel ile bağlanır.
Cloudflare DO lobi listesi, davet, parola, sürüm denetimi, `sig` aktarımı ve TURN kimliği üretimi için kalır.
Supabase kullanılmaz (Japonya bölgesi TR'den ~250–300 ms).
Hedef gecikme: aynı Wi-Fi'da ~1–10 ms RTT, ev sahibi 0 gecikme.

## Bulgular
1. Web şablonunda WebRTC kapalıydı. `custom.py` içinde açıldı; CI şablonu yeniden derler. Boyut, `tools/check_size.py` ile ölçülmeli.
2. Masaüstü, headless ve CI ortamlarında gerçek WebRTC yok (`webrtc-native` gerekiyor).
   - GUT testleri bellek içi `LoopbackLink` ile yazılır.
   - Çalışma anında `RtcLink.is_supported()` false dönerse oyun relay moduna düşer.
3. Gönderim saati ve senkron özeti karesi: T-70'te düzeltildi.
   - Gönderim karesi alınan son kareye yetişiyor.
   - Senkron özeti, hesaplandığı sim karesiyle ayrı bir pakette gidiyor.
4. "Sayaç 3'te donuyor": maç sahnesi yüklenirken gelen `fr` kareleri kayboluyordu. T-70'te düzeltildi (`NetClient` mesajları tamponluyor).
   - Açık kalan ikincil risk: maç sürerken deploy yapılırsa ya da DO sıfırlanırsa kare akışı durur.
   - Öneri: `resync{from_f}` → `catchup`.

## Temel kararlar
- **Taşıma katmanı:** `NetLink` (ws / rtc / loop) ve `MatchChannel` (relay / host / p2p_guest). `CommandSource.Online`, `NetClient` yerine `MatchChannel`'a bağlanır.
- **Kanallar:**
  - `ctl`: negotiated id 0, sıralı ve güvenilir, JSON.
  - `lk`: negotiated id 1, sırasız, `maxRetransmits:0`, ikili ve yedekli.
    - `fr` paketi son en çok 8 kareyi taşır.
    - `in` paketi son 4 kareyi ve `ack_f` değerini taşır.
    - Boşluk olursa `ctl need{from_f}` → `catchup`.
- **Teklif ve kod paylaşımı:** teklifi her zaman ev sahibi yapar. `HostAuthority`, `frame.ts`'nin GDScript portudur; `FakeServer` da aynı kodu kullanır.
- **Ev sahibinin girdisi:** 0 gecikme. Misafir başına gecikme: `d_i = clamp(ceil((rtt_p95 + faz + 15) / kare_ms), 1, 8)`.
- **Kare boyu:** P2P'de `max rtt_p95 ≤ 60 ms` ise `tpf=1` (60 Hz kare), değilse `tpf=3`. Relay modunda her zaman 3.
- **Senkron özeti:** referans ev sahibidir; uyuşmazlıkta sapan slot bilinir.
- **Emoji:** DO WS üzerinde kalır.
- **Geri düşme:** P2P bağlantısı bekleme odasında kurulur.
  - Kurulum 8 sn sürer, 1 kez yeniden denenir.
  - Başlatmada eksik bağlantı varsa en çok 3 sn beklenir, sonra **tüm lobi relay moduna** geçer.
  - Karma mod yok.
- **Ev sahibi gizlenirse** (rAF durur, maç donar):
  - `visibilitychange` olayında `pause` gönderilir.
  - Misafir "Ev sahibi bekleniyor" ekranını görür; 30 sn sonra odaya döner.
  - DO, ev sahibinin WS'i 15 sn yoksa `end{host_left}` gönderir.
  - Ev sahibi göçü yok (v1).
  - Mobil ev sahibi için varsayılan "Yalnız sunucu".
- **ICE:**
  - STUN: Cloudflare ve Google.
  - TURN: Cloudflare Realtime, kısa ömürlü kimlikler.
    - Worker üretir; gizli anahtarlar `wrangler secret put TURN_KEY_ID / TURN_KEY_API_TOKEN` ile girilir.
    - Kimlikler yalnız `welcome.ice` ile lobi üyesine gider.
    - `turns:…:443?transport=tcp` kampüs ağları için şart.
- **Güvenlik:**
  - Ev sahibi seçici gecikme uygulayabilir; seed seçemez, durumu gizlice değiştiremez.
  - GDG etkinliği için kabul edilebilir.
  - P2P'de IP adresinin görüneceğine dair bir not gösterilir; isteğe bağlı "Yalnız TURN" seçeneği.

## Görevler
| T | İş | Durum |
|---|---|---|
| T-70 | Erken kare tamponu, gönderim karesinin yetiştirilmesi, özetin kendi karesiyle gitmesi, regresyon testleri | **yapıldı** (`resync` açık) |
| T-71 | Taşıma soyutlaması (davranış değişmez): `NetLink`, `WsLink`, `FakeWsLink`, `MatchChannel(Relay)` | sırada |
| T-72 | `HostAuthority` (`frame.ts` portu); `FakeServer` bunu kullanır | |
| T-73 | İkili codec, `LoopbackLink`, `MatchChannelHost` / `P2PGuest`, misafir başına `d`, `tpf=1` | |
| T-74 | Sunucu: `sig` (**yapıldı**), `link`, `start.mode/tpf`, `match_over`, P2P'de DO davranışı, `welcome.ice` + TURN | kısmen |
| T-75 | `RtcLink`, `P2PMesh`, şablonda WebRTC (`custom.py` **yapıldı**), boyut kontrolü | kısmen |
| T-76 | Oda arayüzü: bağlantı simgesi, başlatma kuralı, "Otomatik / Yalnız sunucu", IP notu | |
| T-77 | Ev sahibi görünürlüğü: `pause` / `resume` / `end`, misafir bekleme ekranı | |
| T-78 | Uyarlamalı `tpf` / `d_i`, `?netdebug=1`, `window.__netStats` | |
| T-79 | Ölçüm: `p2p_smoke.py` (iki Playwright bağlamı), `p2p_probe.html`, kampüs Wi-Fi ölçümü, PERF_ONLINE, ADR-0006 | |
| T-80 | (isteğe bağlı) DO tüneli, ev sahibi göçü | |

**Sıra:** T-71 → T-72 → T-73. T-74, bunlarla paralel yürüyebilir. T-75, T-73 ve T-74'e bağlı; T-76 ile T-78 arası T-75'e bağlı.
Kampüs ölçümü T-75'ten hemen sonra yapılmalı (TURN/TLS gereksinimini erken öğrenmek için).

**Tahmin:** ~3.000–3.500 satır, 4–6 iş günü.

## Riskler
1. Web şablonu derlemesi (WebRTC açık, multiplayer modülü kapalı) ve boyut bütçesi.
2. Kampüs ağında client isolation varsa TURN gerekir; kazanç ölçülene kadar belirsiz.
3. Ev sahibinin sekmesi arka plana düşerse ya da makinesi zayıfsa maç donar.
4. `tpf=1`'de mobil ev sahibinde GDScript işlem yükü.
5. Safari / Firefox DataChannel farkları.
6. Cloudflare TURN API'sinin biçimi ve fiyatı doğrulanmalı.
7. DO ve ev sahibi otoritesi arasında anlam kayması: test vakaları iki dilde ortak tutulmalı.
