# PERF_ONLINE — Çevrimiçi yük testi (T-58)

Araç: `node tools/net_load.mjs --url <taban> --lobbies N --seconds 60 [--input-delay K] [--json dosya]` (Node 22+, bağımlılık yok).
Her lobi: `listed:false`, public, 4 yer, `fill_bots:true`; 2 insan istemci (ev sahibi + misafir) + 2 bot slotu. Her istemci aldığı her `fr`
için `in{f: fr.f + input_delay}` yollar (≈20 in/sn; gerçek istemcinin simüle ettiği kareye göre gönderme davranışı). 3 sn ısınma sonrası 60 sn ölçülür, sonunda `bye`.
Ölçüm makinesi: M1 Mac, ev/ofis Wi-Fi'ı, İstanbul çıkışlı; ping (sunucunun ölçtüğü RTT) canlıda ~90–115 ms. Sürüm: `1.1.0-dev`.

## Sonuçlar (60 sn, input_delay 2 = protokol varsayılanı)

| Ortam | Lobi (WS) | Lobi oluşturma p50 | start'a süre p50 | `fr` aralığı p50 / p95 / p99 / maks (ms) | Geç (null) girdi | Ping p50 / p95 (ms) | Kopma |
|---|---|---:|---:|---|---:|---|---:|
| yerel `wrangler dev` | 2 (4) | 17 ms | 7 ms | 52,0 / 53,1 / 54,0 / 88 | %0 | 1 / 3 | 0 |
| yerel | 5 (10) | 19 ms | 3 ms | 52,0 / 53,3 / 56,5 / 107 | %0 | 1 / 2 | 0 |
| yerel | 10 (20) | 13 ms | 2 ms | 52,0 / 57,0 / 72,1 / 99 | %0 | 1 / 3 | 0 |
| **canlı** games.selcukdinc.dev | 2 (4) | 415 ms | 159 ms | 50,0 / 64,3 / 89,9 / 183 | **%86,9** | 117 / 125 | 0 |
| canlı | 5 (10) | 369 ms | 108 ms | 49,9 / 63,7 / 93,3 / 174 | **%27,5** | 93 / 110 | 0 |
| canlı | 10 (20) | 397 ms | 112 ms | 50,0 / 63,5 / 90,7 / 286 | **%39,1** | 93 / 126 | 0 |

(Yerelde ilk N=2 koşusunda tek seferlik 1,3 sn `fr` boşluğu görüldü, tekrarda çıkmadı; makine kaynaklı sayıldı, tablodaki tekrar koşudur.)
"Geç girdi" = insan slotları için `fr.c[slot] == null` oranı (sunucu geç `in`'i atıyor).

### input_delay denemesi (canlı, 30 sn; istemci `in.f = fr.f + K` yolladı)

| input_delay | 2 lobi (4 WS) geç girdi | 5 lobi (10 WS) geç girdi | ping p50 |
|---|---:|---:|---:|
| 2 (varsayılan; 60 sn koşulardan) | %86,9 | %27,5 | 93–117 |
| 3 | %10,9 | %4,9 | ~90 |
| 4 | %6,7 | %4,7 | 89–99 |

## Sonra: uyarlamalı input_delay (#77/#78) canlıda, N=5 (T-58b)

Aynı araç, canlı `games.selcukdinc.dev`, 5 lobi (10 WS) × 60 sn; istemci `in.f = fr.f + start.input_delay` kullanır (sunucunun gönderdiği değer; `--input-delay` verilmedikçe). Sunucu 4 koşunun hepsinde `input_delay = 3` seçti (ölçülen ping 88–95 ms → `ceil((rtt+40)/50)` = 3).

| N=5 canlı | input_delay | Geç (null) girdi | `fr` aralığı p50 / p95 / p99 / maks (ms) | Ping p50 / p95 (ms) | Kopma |
|---|---:|---:|---|---|---:|
| **önce** (T-58, 60 sn) | 2 | **%27,5** | 49,9 / 63,7 / 93,3 / 174 | 93 / 110 | 0 |
| sonra, koşu 2 | 3 | %7,6 | 50,0 / 63,3 / 91,2 / 178 | 93 / 120 | 0 |
| sonra, koşu 3 | 3 | %6,3 | 49,9 / 65,1 / 92,6 / 311 | 95 / 120 | 0 |
| sonra, koşu 4 | 3 | **%4,3** | 50,0 / 65,3 / 85,0 / 181 | 89 / 100 | 0 |
| **sonra ort. (3 koşu)** | 3 | **%6,0** | | | 0 |

Koşu 1 (ölçüm dışı): 16,7. sn'de 10 bağlantının hepsi aynı anda `1006` ile koptu (aynı anda hepsi → istemci tarafı ağ kesintisi gibi görünüyor; sunucu nedeni kanıtlanmadı); o koşuda kapanmadan önce geç girdi %18,7 idi, ama süre 17 sn olduğundan tabloya alınmadı.
**Sonuç:** geç girdi %27,5 → ≈%6 (tek denemede 4,9 beklenen civarı); T-58'deki "3 kare" tahminiyle (%4,9–11) uyumlu. Bu ağda (RTT ~90 ms) sunucu 3'ü seçiyor; 4+ yalnızca RTT > 110 ms'de devreye girer, o durum ölçülmedi (yüksek gecikmeli istemci denenmedi). Kalan ~%4–8 ağ takılmalarından (arada p99 ~90 ms, maks 180–310 ms) gelen kısa kümeler olarak yorumlanıyor, kümelenme doğrulanmadı.

## Yorum

- **Sunucu 50 ms kare bütçesini tutuyor.** Canlıda `fr` aralığı p50 = 50,0 ms, 20 kare/sn/istemci; 20 WS'e kadar (10 lobi) p99 ≈ 90 ms, kopma yok, hata yok; yük arttıkça belirgin bozulma yok (N=2→10 aynı). Yerel `wrangler dev`'de p50 ~52 ms (zamanlayıcı yükü) normal. Lobi oluşturma canlıda ~400 ms (TLS + DO oluşturma), start'a süre ~110–160 ms.
- **`input_delay = 2` bu bağlantıda YETMİYOR.** Kural: `in` ancak hedef kare kesinleşmeden sunucuya ulaşırsa kabul edilir; kare `f` istemciye ulaştığında (≈RTT/2) yollanan `f+2` girdisinin sunucuya dönüşü toplam ≈RTT sürer ve süre 2 kare = 100 ms. RTT ≈ 90–115 ms olduğundan girdilerin %27–87'si atılıyor (yerelde RTT ~1 ms → %0). Gerçek oyunda bu, oyuncunun komutlarının büyük kısmının görmezden gelinmesi demek. **Öneri (şefe / Net-Sunucu): `input_delay` varsayılanını 3 yap** (kayıp %5–11'e iniyor) ve ideali **lobi başında ölçülen en yüksek ping'e göre uyarlamalı** (`input_delay = clamp(ceil(max_ping_p95 / 50) + 1, 2, 5)`, `start` mesajında gönderilir; protokol zaten `input_delay` alanını taşıyor). 4'te kayıp %5–7'de kalıyor (artık gecikmeden değil ağ takılmalarının oluşturduğu kısa patlamalardan; doğrulanmadı), yani 3 → 4 getirisi küçük, ama dokunma gecikmesi +50 ms artar.
- **Hız sınırı tuzağı (gözlem, 1 kez):** `input_delay` 3/4 deneme turunun ilk denemesinde ağ ~6 sn takıldı (maks `fr` boşluğu 5998 ms), ardından biriken `fr`'lere her biri için bir `in` yollayan istemci 40 msg/sn sınırına çarptı: 4 (ve ikinci turda 10) istemcinin hepsi `err: rate` + kod 4008 ile kapatıldı. Tekrar çalıştırmada olmadı (nedeni tam kanıtlanmadı). **Net-İstemci için öneri:** ağ takılmasından sonra yetişirken (catch-up) her kare için ayrı `in` yollama; yalnızca en son kareye göre bir `in` yolla ya da gönderimi ≤ 30 msg/sn ile sınırla ve 4008'de kendiliğinden yeniden bağlan (3 deneme zaten var).
- Not: `server/src/limits.ts` WS sınırı aşıldığında mesaj metni "en fazla 8" diyor, sabit ve NETWORK.md 48 (yalnız metin tutarsızlığı).
- Sınırlar: tek istemci makine/ağ; bu sürüm 20 WS'e kadar denendi (IP başına 48'in altında); botsuz 4 insanlı lobiler, Safari/mobil ağ ve gerçek maç girdisi dağılımı ölçülmedi; `h` (senkron sağlaması) gönderilmedi.
