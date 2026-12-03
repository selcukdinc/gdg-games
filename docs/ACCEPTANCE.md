# Kabul listesi — doğrulama rehberi

Bu belge, Şef Görev Belgesi Bölüm 9'daki her kabul maddesinin nasıl doğrulanacağını anlatır. Her madde için: adımlar, otomatik mi elle mi, kullanılan araç, sayısal geçme ölçütü ve mevcut durum.

Son sayfadaki tablo, doğrulama turu sırasında doldurulur.

## Hazırlık

```sh
# 1. Oyunu export et (Godot 4.7.2; GODOT ortam değişkeni binary yolunu gösterebilir)
tools/export_web.sh bug-bash-arena            # çıktı: build/web/bug-bash-arena/

# 2. Export'u site altına yerleştir (CI'da otomatik; yerelde)
mkdir -p site/games/bug-bash-arena && cp -R build/web/bug-bash-arena/. site/games/bug-bash-arena/
cp games/bug-bash-arena/game.json site/games/bug-bash-arena/   # thumbnail/path için

# 3. Sunucu: kök ve alt yol aynı portta
python3 tools/serve_subpath.py --dir site --port 8000 --prefix /GDG-Games/

# 4. Playwright (bir kez)
pip install playwright && python3 -m playwright install chromium

# 5. Otomatik duman testi
python3 tools/smoke_web.py --root http://localhost:8000/ \
    --subpath-root http://localhost:8000/GDG-Games/ \
    --screenshots build/smoke --json build/smoke/result.json
```

**Tür etiketleri:** `OTO` = betik çalıştırır, sonucu exit kodu verir. `YARI` = betik bir kısmını yapar, insan kalanını doğrular. `ELLE` = insan yapar.

---

## 9.1 Oyun

### 1. Chrome, Firefox ve Safari'nin güncel sürümlerinde açılıyor. Konsolda hata yok.
- **Adımlar:** Her tarayıcıda `http://localhost:8000/games/bug-bash-arena/` aç, "Oynamak için tıkla"ya tıkla, geliştirici konsolunu kontrol et.
- **Tür:** YARI. Chromium: `smoke_web.py` (`G:bug-bash-arena`) otomatik. Firefox: `--browser firefox` (önce `playwright install firefox`). Safari: ELLE (gerçek Safari; Playwright WebKit yaklaşıktır).
- **Ölçüt:** Konsolda `error` seviyesinde mesaj sayısı = 0; canvas 10 sn içinde oluşur.

### 2. Orta dizüstüde 1080p, 4 oyuncu + tüm efektlerle ~60 FPS; en kötü durumda 45 FPS'in altına düşmez.
- **Adımlar:** Referans makineyi kaydet (model, GPU, tarayıcı sürümü). 1080p tam ekran, 4 oyuncu (2 klavye + 2 gamepad), "Az efekt" KAPALI. Konsolda aşağıdaki ölçümü 60 sn çalıştır ve sonucu not et:
  ```js
  (() => { let n=0,t0=performance.now(),min=1e9,last=t0; const s=[];
    function f(t){ n++; const d=t-last; last=t; if(d>0) s.push(1000/d);
      if(t-t0<60000) requestAnimationFrame(f); else {
        s.sort((a,b)=>a-b); const avg=s.reduce((a,b)=>a+b,0)/s.length;
        console.log('FPS avg', avg.toFixed(1), 'p1(low)', s[Math.floor(s.length*0.01)].toFixed(1)); } }
    requestAnimationFrame(f); })();
  ```
- **Tür:** ELLE (ölçüm), ölçüm kodu yukarıda.
- **Ölçüt:** Ortalama FPS ≥ 55; alt %1 (p1) ≥ 45.

### 3. İlk açılış 20 Mbps bağlantıda 15 sn'nin altında. Yükleme ilerleme çubuğu var.
- **Adımlar:** Geliştirici araçları → Network → Throttling → özel profil: indirme 20 Mbps (2.500 KB/s), gecikme 20 ms. Sayfayı yenile; "Oynamak için tıkla" görünene kadar geçen süreyi ölç. Ayrıca yükleme ilerleme çubuğunun göründüğünü doğrula.
- **Tür:** YARI. Süre ölçümü ELLE; ilerleme çubuğu ELLE.
- **Ölçüt:** Süre < 15 sn; ilerleme çubuğu yükleme boyunca görünür ve %100'e ulaşır.

### 4. 1 oyuncu + 3 bot, 2 oyuncu + 2 bot ve 4 insan oyuncu (2 klavye + 2 gamepad) maçları baştan sona oynanıyor.
- **Adımlar:** Üç senaryoyu sırayla, her biri bir maç bitene kadar oyna. Her maçta: ölüm, güçlendirme, tur sonu, maç sonu ekranlarını gör.
- **Tür:** ELLE.
- **Ölçüt:** 3 senaryo da maç sonu ekranına ulaşır; hiçbiri donmadan/hata vermeden biter.

### 5. Bot, 50 otomatik maç testinde Orta zorlukta kendi bombasıyla %10'dan az ölüyor. Kolay, Orta ve Zor arasındaki fark hissediliyor.
- **Adımlar:** Headless simülasyon (GameState, bot AI) üzerinde 50 maç çalıştır; her botun kendi bombasıyla öldüğü maç oranını hesapla. Zorluklar arası fark için her seviyede ayrı 50 maç.
- **Tür:** OTO (T-32 kapsamında; test betiği henüz yok) + ELLE (fark hissi).
- **Ölçüt:** Orta'da kendi bombasıyla ölüm oranı < %10; Kolay/Orta/Zor için ölüm oranları birbirinden anlamlı biçimde farklı (ör. ardışık seviyelerde en az 10 puan).

### 6. Zincirleme patlama, güçlendirmeler, sudden death ve 3 galibiyetle maç sonu doğru çalışıyor. GameState için GUT birim testleri CI'da geçiyor.
- **Adımlar:** Yerelde GUT testleri: `godot --headless --path games/bug-bash-arena -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`. CI'da aynısı. Oyun içinde zincirleme patlama ve sudden death'i elle kontrol et.
- **Tür:** OTO (GUT) + ELLE (oyun içi görünüm).
- **Ölçüt:** GUT çıkışı 0 hata/0 başarısız test; CI yeşil.

### 7. Oyun iframe içinde ve alt yolda çalışıyor. Ok tuşları üst sayfayı kaydırmıyor.
- **Adımlar:** `smoke_web.py` → `F:bug-bash-arena`, `S:bug-bash-arena`, `F:bug-bash-arena:keys`.
- **Tür:** OTO (iframe ve alt yol). Ok tuşu kontrolü **dolaylı**: Chrome klavye kaydırmasını odaklı iframe'e uygular; bu yüzden tam kanıt için ELLE kontrol de yap (sayfayı kaydırabildiğini ve oyun odaktayken ok tuşlarının sayfayı oynatmadığını gör).
- **Ölçüt:** Üç kontrol PASS; üst sayfa `scrollY` oyun odaktayken ok/boşluk sonrası değişmez.

### 8. "Az efekt" seçeneği kamera sarsıntısını ve yanıp sönmeleri kapatıyor. Oyuncular renk dışında aksesuarlarıyla da ayırt ediliyor.
- **Adımlar:** Ayarlardan "Az efekt"i aç; bir patlama ve bir elenme sırasında kamera sarsıntısı ve flaş olmadığını izle. Dört karakterin aksesuarlarını (kulaklık, şapka, anten, gözlük) gri tonda da ayırt edebildiğini (ekran görüntüsünü siyah-beyaza çevirip) kontrol et.
- **Tür:** ELLE.
- **Ölçüt:** Az efektte sarsıntı ve flaş yok; siyah-beyaz ekran görüntüsünde 4 karakter aksesuarlarla ayrılabiliyor.

### 9. Dosya boyutu bütçesi aşılmıyor.
- **Adımlar:** `python3 tools/check_size.py site/games/bug-bash-arena`.
- **Tür:** OTO.
- **Ölçüt:** Exit kodu 0: hiçbir dosya > 25 MiB, `.pck` < 15 MiB, toplam gzip < 20 MiB.

---

## 9.2 Görsel

### 10. Her karakter, blok, güçlendirme ve efekt özgün. Hiçbir mevcut oyunun karakterine veya görseline benzemiyor. Google ürün logoları kullanılmamış.
- **Adımlar:** Asset listesini (`games/bug-bash-arena/assets/`) ve ekran görüntülerini yan yana koy; logo ve ürün adı aramak için dosya adlarını ve görsel metinlerini tara. Özgünlük için Neon'un konsept kayıtlarını ve referans karşılaştırmasını gözden geçir.
- **Tür:** YARI (dosya/metin taraması OTO benzeri; görsel özgünlük ELLE).
- **Ölçüt:** `assets/` altında "google", "android", "chrome" gibi marka adlı dosya yok; görsel incelemede benzerlik notu yok (şef onayı).

### 11. Tüm asset'ler ASSET_SPEC'teki birim, poligon ve doku sınırlarına uyuyor.
- **Adımlar:** Her GLB için üçgen sayısını ve doku boyutlarını ölç (ör. `gltf-transform inspect <dosya>.glb`). Pivot ve eksen kontrolünü ASSET_SPEC §1'e göre yap.
- **Tür:** YARI (ölçüm araçla, pivot/eksen ELLE). Araç yoksa ELLE.
- **Ölçüt:** Karakter ≤ 3.000 üçgen; blok ≤ 500; arena dekoru toplamı ≤ 60.000; doku ≤ 1024 px; pivot taban ortasında.

### 12. Ekran görüntüleri ve thumbnail, vitrin kartlarında koyu ve açık zeminde okunuyor.
- **Adımlar:** Thumbnail'i ve ekran görüntülerini açık ve koyu temalı vitrin kartlarında yerleştir; kontrast oranını ölç.
- **Tür:** YARI (kontrast ölçümü OTO için WCAG kontrast aracı; görsel kontrol ELLE).
- **Ölçüt:** Metin/ikon kontrastı ≥ 4.5:1 (WCAG AA); iki temada da görsel kesilmeden okunuyor.

---

## 9.3 Site ve entegrasyon

### 13. Site games.selcukdinc.dev'de HTTPS ile açılıyor. Mobilde düzgün görünüyor. Lighthouse performans ve erişilebilirlik puanları 90 ve üzeri.
- **Adımlar:**
  - HTTPS: `curl -sI https://games.selcukdinc.dev/ | head -1` (beklenen: `HTTP/2 200`).
  - Mobil: Chrome DevTools cihaz modu (ör. iPhone 14) ile görünüm; yatay kaymanın olmadığını kontrol et.
  - Lighthouse: `npx lighthouse https://games.selcukdinc.dev/ --only-categories=performance,accessibility --chrome-flags="--headless" --output=json --output-path=build/lh.json`.
- **Tür:** YARI. HTTPS OTO; Lighthouse OTO (Node gerekir); mobil ELLE.
- **Ölçüt:** HTTPS 200; Lighthouse performans ≥ 90 ve erişilebilirlik ≥ 90; mobilde yatay kayma yok.

### 14. Talha'nın sitesiyle bölüm sırası, menü ve kart yapısı aynı.
- **Adımlar:** `docs/reference/talha-site/index.html` ile bizim sitenin bölüm sırasını karşılaştır: Hero → Oyunlarımız → Hakkımızda → İstatistik → Footer; menüde Oyunlar / Hakkımızda / İletişim; kart yapısı: kategori, başlık, açıklama, "Oyna →".
- **Tür:** YARI (DOM bölüm id'leri OTO ile listelenebilir; görsel eşleşme ELLE).
- **Ölçüt:** Bölüm sırası ve menü etiketleri birebir aynı; kart alanları (kategori, başlık, açıklama, CTA) mevcut.

### 15. Haiku, docs/INTEGRATION.md'yi sıfırdan izleyerek oyunu Talha'nın sitesinin temiz bir kopyasına 10 dakikadan kısa sürede ekleyebiliyor.
- **Adımlar:** Talha'nın sitesinin temiz kopyasını (ör. boş bir repo) hazırla. Rehberi sıfırdan izle, her adımı zamanla; hiçbir adımda belgenin dışına çıkma. Süreyi ve takıldığın yerleri kaydet.
- **Tür:** ELLE (zamanlı deneme).
- **Ölçüt:** Toplam süre < 600 sn; belgede eksik kalan adım sayısı = 0; oyun kartı açılıp oyun çalışıyor.

### 16. Lisans (MIT, kullanıcı teyidi), CREDITS.md ve README tamam.
- **Adımlar:** `LICENSE` MIT metnini kontrol et; `CREDITS.md`'de tüm ses dosyaları listeli mi bak (`assets/audio/` ile karşılaştır); README'de eski ad ve bağlantılar güncel mi bak; lisans kararını kullanıcıdan teyit al.
- **Tür:** YARI. Dosya varlığı ve ses listesi karşılaştırması OTO; lisans teyidi ELLE (kullanıcı).
- **Ölçüt:** `CREDITS.md` ↔ `assets/audio/*.ogg` birebir; README'de "Bug Bash Arena" (eski ad) yok; kullanıcı MIT'yi yazılı onaylamış.

## v1.1 maddeleri (T-57)

Bu maddeler v1.1 kapsamındaki çevrimiçi ve UI işlerini doğrular. Sayısal ölçütler, `docs/ROADMAP_v1_1.md` ve `docs/NETWORK.md` ile uyumludur.

### 17. Çevrimiçi lobi üç türde açılır: açık, parolalı, özel.
- **Adımlar:** Üç lobi oluştur: açık (`public`, `listed: true`), parolalı (`public` + `password`), özel (`private`, `listed: false`). `GET /api/lobbies` çıktısını kontrol et. Parolalı lobiye parolasız ya da yanlış parolayla katılmayı dene.
- **Tür:** YARI. API denetimi OTO (`tools/net_e2e.py`, `curl`); UI'da türlerin görünümü ELLE.
- **Ölçüt:** Listede yalnız `listed: true` lobiler görünür (özel lobi listede yok). Yanlış veya eksik parola ile parolalı lobiye girilemez.

### 18. Davet linki kopyalanır ve yeni sekmede "Davet ile Katıl" ekranını açar.
- **Adımlar:** Ev sahibi "Davet linkini kopyala" ile linki alır. Linki yeni sekmede aç. Ekranın başlığını ve `invite` alanının dolu gelip gelmediğini kontrol et.
- **Tür:** ELLE.
- **Ölçüt:** Link `?join=<id>&invite=<kod>` biçimindedir. Açılışta "Davet ile Katıl" ekranı gelir ve kod alanı önceden dolu gelir. Ev sahibinin `host_key` değeri linkte yoktur.

### 19. Oda ekranında her oyuncunun ping değeri ms olarak görünür.
- **Adımlar:** İki istemciyle odaya gir. Her oyuncunun yanındaki değeri oku.
- **Tür:** YARI (`ping_ms` alanı OTO, renk ve yazı ELLE).
- **Ölçüt:** Değer `N ms` biçimindedir. 80 ms ve altı yeşil, 81–160 ms sarı, üstü kırmızı. Değer, son 5 ölçümün medyanına eşittir.

### 20. Emoji: 12 GDG emoji, `1`–`8` tuşları ve dokunmatik ızgara, 1 sn bekleme.
- **Adımlar:** İki istemcide `1`'e bas; karşı ekranda görünmesini bekle. Hemen ardından `2`'ye bas. Ardından emoji düğmesinden 12 emojinin tamamının göründüğünü kontrol et.
- **Tür:** ELLE (zamanlı deneme). Bekleme süresi için birim testi OTO (`test_net_client.gd`).
- **Ölçüt:** Emoji karakterin üstünde 1,5 sn görünür. 1 sn'den önce gönderilen ikinci emoji engellenir. Tüm 12 emoji ızgarada görünür.

### 21. İki gamepad ile P1/P2 atanabilir ve bağlantı değişikliğine dayanır.
- **Adımlar:** İki gamepad tak. Cihaz atama menüsünde Gamepad 1 ve Gamepad 2 seçeneklerini P1 ve P2 için seç. Bir gamepad'i çıkar, yeniden tak.
- **Tür:** ELLE (donanım). Atama API'si OTO (`test_net_client.gd`).
- **Ölçüt:** İki gamepad aynı anda iki farklı slota atanabilir. Bağlantı kesilince atama güncellenir; çalışmaya devam eden slot etkilenmez.

### 22. Sürüm etiketi ana menüde ve "Hakkında" ekranında görünür.
- **Adımlar:** Ana menüyü ve "Hakkında" ekranını aç; etiketi oku.
- **Tür:** YARI (`UiKit.version_text()` OTO; görünüm ELLE).
- **Ölçüt:** Etiket `v` + `project.godot` içindeki `config/version` biçimindedir (şu an `v1.1.0-dev`). Her iki ekranda aynı değer görünür.

### 23. Aksiyon perkleri daha sık düşer: düşme oranı %45, aksiyon ağırlıklı.
- **Adımlar:** `tests/test_game_state_rules.gd` içindeki `test_drop_rate_about_45_percent_and_weighted` testini çalıştır.
- **Tür:** OTO (GUT).
- **Ölçüt:** Düşme oranı 0,41–0,49 bandında. Aksiyon perkleri (range, batch, push, deploy) toplamın en az %65'i. `deploy` > `hotfix` ve `range` > 2 × `hotfix`.

### 24. Sunucu kötüye kullanım sınırları devrededir.
- **Adımlar:** `cd server && npm test` çalıştır. Canlı ortamda `tools/net_e2e.py --url <adres>` ile sınır denetimini yap.
- **Tür:** OTO (birim testleri, `limits.test.mjs`); canlı denetim YARI.
- **Ölçüt:** Birim testleri geçer. Varsayılan sınırlar: 20 oluşturma/dk/IP, 12 açık lobi/IP, 200 toplam açık lobi, 48 WS/IP. Testlerin varsayılanları değil, override değerlerini sınadığına dikkat (bkz. `docs/REVIEW_v1_1.md`).

---

## Sonuç tablosu (doğrulama turunda doldurulur)

Durum sütunu: `GEÇTİ` / `KALDI` / `ATLANDI` (neden yazılır).

| Madde | Sonuç | Kanıt |
| --- | --- | --- |
| 1. Tarayıcılar, konsol | | |
| 2. FPS (1080p, 4 oyuncu) | | |
| 3. İlk açılış < 15 sn (20 Mbps) | | |
| 4. Üç maç senaryosu | | |
| 5. Bot %10 ölüm, zorluk farkı | | |
| 6. Zincirleme/güçlendirme/sudden death, GUT | | |
| 7. iframe, alt yol, ok tuşları | | |
| 8. "Az efekt", renk dışı ayrım | | |
| 9. Dosya boyutu bütçesi | | |
| 10. Özgünlük, Google logosu yok | | |
| 11. ASSET_SPEC sınırları | | |
| 12. Thumbnail/ekran görüntüsü kontrastı | | |
| 13. HTTPS, mobil, Lighthouse ≥ 90 | | |
| 14. Talha sitesiyle bölüm/menü/kart aynılığı | | |
| 15. INTEGRATION < 10 dk | | |
| 16. Lisans, CREDITS, README | | |
| 17. Lobi türleri (açık / parolalı / özel) | | |
| 18. Davet linki | | |
| 19. Ping ms | | |
| 20. Emoji (12, 1–8 tuşları, 1 sn bekleme) | | |
| 21. İki gamepad ataması | | |
| 22. Sürüm etiketi | | |
| 23. Perk oranı %45, aksiyon ağırlıklı | | |
| 24. Sunucu kötüye kullanım sınırları | | |
