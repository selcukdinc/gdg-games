# v1.1 Gemini penceresi incelemesi (T-57)

**Tarih:** 2026-12-03 · **Gözden geçiren:** Haiku · **Kapsam:** main'e birleşmiş #61–#71 (03:30–07:00 penceresi)
**Yöntem:** Her PR'ın `gh pr diff` çıktısı okundu. Derinlemesine okunan alanlar: sunucu kimlik doğrulama ve sınırlar (`server/src/auth.ts`, `limits.ts`, `index.ts`), çevrimiçi girdi ve atama (`input_router.gd`, `online_*.gd`, `touch_controls.gd`), perk dengesi, kredi dosyaları. Tüm binary dosyalar (ses, png, glb) yalnız boyut ve kredi açısından kontrol edildi. Satır satır tam denetim yapılmadı; kapsam dışı kalan kısımlar aşağıda "Doğrulanmadı" altında listelendi.
**Kod:** Bu incelemede kod değiştirilmedi. Yalnız belgeler (bu dosya, CONTROLS, INTEGRATION, CREDITS, ACCEPTANCE) güncellendi.

## Doğrulama koşuları

| Komut | Sonuç |
| --- | --- |
| `sh tools/ci_local.sh --quick` | GEÇTİ (GUT, games.json, boyut 10,10 / 20 MiB, bağlantılar 0 hata). Not: görev metni `--fast` diyor; betik yalnız `--quick` ve tam modu kabul eder. |
| `cd server && npm test` | GEÇTİ, 17/17 |

## PR başına bulgular

Her satır: doğruluk riski · sahiplik · eksik test · sır / büyük dosya.

- **#61** (yol haritası + NETWORK protokolü, docs): Yalnız belge; kod etkisi yok. Risk düşük · sahiplik uygun · test gerekmez · sır yok.
- **#62** (perk dengesi %30→%45, aksiyon ağırlıklı): Kod değerleri CODE_CONTRACT ile uyumlu. Drop testi 3000 örnek ve 0.41–0.49 bandı kullanıyor; tohum sabitlenmediği için nadir flaky riski var (doğrulanmadı). Sahiplik şef, uygun · test var · sır yok.
- **#63** (çevrimiçi lobi sunucusu, Workers + DO): ŞEF: lobi parolası tek geçiş SHA-256 ile tuzlanıyor (`auth.ts` `hashPassword`); parola tahmini için yavaş KDF (PBKDF2 / scrypt) önerilir. ŞEF: WS URL'si `password`, `invite` ve `host_key` değerlerini sorgu dizesinde taşıyor (`docs/NETWORK.md` §2); bunlar erişim loglarına düşebilir ve `host_key` ev sahibi yetkisi veriyor. `workers_dev: true` ile API ayrıca workers.dev'de açık; bilinçli mi? · test var (auth, frame, lobby_state) · `.gitignore`'a `server/dist/` eklendi, sır yok.
- **#64** (GDG karakterleri, 4 glb): ŞEF (lisans): `chr_blue` Dash'ten esinlenmiş bir model; Dash Flutter/Google markası. `chr_red`/`chr_yellow` GDG `<` `>` maskotları ve GDG logosu Google markası. CREDITS'te bu üçü "özgün (MIT)" olarak da geçiyordu; çelişki düzeltildi (bkz. CREDITS). Marka kullanımı: proje sahibi GDG on Campus kapsamında hakkı teyit etti (şef notu, 2026-12-03). Sahiplik T-50 (Neon) uygun · test yok (art; yalnız üretici betik ve bütçe) · glb boyutları check_size'dan geçti.
- **#65** (12 GDG emoji): CREDITS'te emoji satırı yoktu, `android_wave` ve `dash_happy` Google maskot temalıydı; CREDITS'e eklendi. ŞEF/düşük: `index.json` etiketleri ("GDG Kalbi", "Selam < >") ile `NetProtocol.EMOJIS` etiketleri ("<3", "< >") farklı; hangisinin gösterildiği tek kaynağa bağlanmalı. `generate_emoji.py` önizleme çıktısını sabit `/Volumes/KIOXIA/...` yoluna yazıyor (taşınabilirlik nit). · test yok (asset) · 12 png küçük.
- **#66** (çevrimiçi istemci, lobi UI, 2 gamepad; ~112 KB diff): Cihaz atama API'si okundu. Gamepad sıralaması (`pads[0]` → Gamepad 1, `pads[1]` → Gamepad 2) hotplug sırasında kayabilir (doğrulanmadı). `custom.py` websocket'i açıyor; gerekli ve belgeli. Sahiplik: `arena_view.gd` yalnız komut kaynağı soyutlaması olarak değişmiş, uygun · test: `test_net_client.gd` · sır yok.
- **#67** (kötüye kullanım sınırları, bayat lobi temizliği): Sınırlar: 20 oluşturma/dk/IP, 12 açık lobi/IP, 200 toplam, 48 WS/IP. Testler 3/5/8 değerlerini override ile sınıyor; varsayılan değerler (12/20/48) test edilmiyor (nit). IP, `CF-Connecting-IP` öncelikli; `X-Forwarded-For` yalnız yedek (Cloudflare altında güvenli, yerelde taklit edilebilir). · test var · sır yok.
- **#68** (ses yenileme, CC0 prosedürel): Kredi tutarlı: 22 `sfx_*` + 3 `mus_*` = 25 ogg, CREDITS ile eşleşiyor. Toplam ses 1,09 MB (bütçe 4 MB). Eksik test: GUT'ta ses/limiter/bus testi yok. · sahiplik uygun · sır yok.
- **#69** (UI yenileme + sürüm etiketi): `touch_controls.gd`'ye tek satır (`_root.visible = false`) eklendi; ROADMAP'e göre dokunmatik T-43 sahibinde (Sonnet). Küçük ve zararsız, ama sahiplik notu: T-43'e bildirilmeli. Sürüm etiketi `project.godot` `1.1.0-dev` değerinden okunuyor. Test: `test_view.gd` güncel · sır yok.
- **#70** (çevrimiçi cila: oda düzeni, 3 deneme yeniden bağlanma, catchup, ses bağları): Reconnect ve catchup akışı kısmen okundu. Ağ kesintisi senaryolarının tamamı doğrulanmadı. Test: `test_net_client.gd` güncellendi · büyük dosya yok.
- **#71** (yerel girdi slotu, ekran gezinme, davet akışı): Davet linki `?join=&invite=` taşıyor; `host_key` linke girmiyor (doğru). `host_key` istemcide bellekte tutuluyor; kalıcı depolamaya yazıldığı görülmedi (tam kontrol edilmedi). `touch_controls.gd` `set_slot` eklemesi çevrimiçi slot için gerekli. Test güncel · sır yok.

## Şefe bildirilenler (ŞEF:)

1. **[önemli] Kimlik bilgileri WS sorgu dizesinde.** `host_key` ve lobi parolası `/api/lobbies/:id/ws?...&password=&host_key=` ile gidiyor. Öneri: bağlantıdan sonra ilk mesajda kimlik doğrulama, ya da `Sec-WebSocket-Protocol` başlığı. Karar şefte.
2. **[önemli / lisans] Google marka ve maskot kullanımı.** Dash esinli `chr_blue` ve GDG `<` `>` maskotları için kullanıcı teyidi verildi (2026-12-03, GDG on Campus). CREDITS güncellendi; kapandı.
3. **[orta] Parola hash'i.** Tek geçiş SHA-256. Yavaş KDF'ye geçiş önerilir.
4. **[düşük] Emoji etiketleri iki kaynakta.** `index.json` ve `NetProtocol.EMOJIS` farklı etiket veriyor.
5. **[düşük] Test kapsamı.** Sınır testleri override değerleri sınıyor; ses ve reconnect senaryoları testsiz; drop testinin tohumu belirsiz.
6. **[nit]** Görev metnindeki `--fast` bayrağı yok, `--quick` kullanılmalı. `server/src/index.ts` içinde hesap alt alanı sabit yazılı (`selcukdinc2508.workers.dev`). `generate_emoji.py` sabit `/Volumes/...` yolu kullanıyor.

## Doğrulanmadı / kapsam dışı

- #70 reconnect ve catchup'ın ağ kesintisi senaryoları (canlı test yapılmadı).
- #66 hotplug sırasında gamepad sıralama kayması (kod okuması ile şüphe; tekrarlanmadı).
- #62 drop testinin RNG tohumu (flaky riski için kontrol edilmedi).
- Sunucu canlı davranışı (`tools/net_e2e.py` çalıştırılmadı).
- Ses dosyalarının işitsel kalitesi ve glb model kalitesi (görsel/işitsel inceleme dışı).
