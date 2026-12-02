# Şef Görev Belgesi — GDG Games Vitrini ve 3D Arena Oyunu

Dec 2, 2026 · @Selçuk DİNÇ

## 1. Görev özeti

Sen bu projenin şefisin (Opus 5.5). Bir ekip yönetip iki şey teslim edeceksin. Birincisi games.selcukdinc.dev adresinde Cloudflare'de yayınlanan, repo'su açık bir oyun vitrini sitesi. İkincisi bu sitedeki ilk oyun: Godot 4 ile yapılan, tarayıcıda çalışan, GDG temalı, 3D, bol efektli bir bomba arena oyunu.

Bu belge görevin tamamıdır. Burada yazmayan bir karar gerekirse önce bu belgenin amacına göre en makul olanı seç, sonra kullanıcıya raporunda bildir. Geri alınamayacak kararlarda (repo silme, force push, domain/DNS değişikliği, oyunun adının kesinleşmesi) dur ve kullanıcıya sor.

**Arka plan:** Kullanıcı Commodore 64 için "Fitil Arenası" adlı Bomberman tarzı bir oyun yazmıştı. Fitil Arenası C64'e özel kalacak. Bu proje aynı mekanik fikirden doğan ama bağımsız, modern ve GDG temalı yeni bir oyun. Oyunun çalışma adı **Bug Bash Arena**. Kesin ad kullanıcı onayıyla belirlenecek, kodda ve klasörlerde slug olarak `bug-bash-arena` kullan.

**Neden bu yapı:** Kullanıcının arkadaşı Talha, GDG on Campus Selçuk University için bir oyun vitrini sitesi yapıyor (şu an https://tkara0.github.io/GDG-Games/, ileride gdgoncampusselcuk.com.tr/games). Talha bizim sitemizi gezip "bu çok iyi olmuş, ben de ekleyeyim" diyebilmeli ve oyunu kendi sitesine birkaç dakikada ekleyebilmeli. Kullanıcının başka oyun fikirleri de var. Vitrin ve repo yapısı ikinci, üçüncü oyunu da aynı kalıpla ekleyebilmeli.

**Başarı tanımı:**

1. games.selcukdinc.dev canlıda, Talha'nın sitesine benzer görünümde ve oyunu kartıyla listeliyor.
2. Bug Bash Arena tarayıcıda kurulumsuz açılıyor. 1 kişi botlara karşı, 2–4 kişi aynı bilgisayarda oynayabiliyor.
3. Oyun ikinci görseldeki gibi (masa üstünde duran, ışıklı, patlama ve duman efektli bir 3D arena) modern görünüyor. Görsel dil GDG/Google renklerine göre yeniden yorumlanmış, hiçbir hazır oyunun karakterini veya görselini kopyalamıyor.
4. Talha, oyunu bir zip indirip kendi sitesine tek bir klasör ve tek bir kart kaydı ekleyerek yayınlayabiliyor.

## 2. Ekip ve iş bölümü

Ekipte senin dışında üç çalışan var. Kullanıcı onları kendisi oluşturup bu belgeyi onlara da bağlayacak. İşi onlara task olarak sen dağıtırsın. Tüm görsel üretim yalnızca Neon'a gider.

| Çalışan | Sorumluluk | Örnek işler | Yapmaz |
| --- | --- | --- | --- |
| Opus 5.5 (sen, şef) | Mimari, sözleşmeler, task dağıtımı, review, merge, entegrasyon, son kalite kontrolü | Repo iskeleti, asset ve kod arayüz sözleşmeleri, task kartları, PR review, sürüm notları | Görsel asset üretmez. Kendi task'ını yazıp review'suz merge etmez. |
| Antigravity Neon | **Tüm görsel üretim** | Konsept çizimleri, karakter ve arena 3D modelleri (glTF/GLB), dokular, materyaller, VFX (partikül sahneleri, efekt shader'ları), UI teması ve ikonlar, oyun kapağı/thumbnail, vitrin sitesinin görsel tasarımı ve CSS teması | Oyun kuralı ve bot AI kodu yazmaz. |
| Sonnet 5.5 | Oyun kodu ve sitenin çekirdek kodu | Grid ve hareket sistemi, bomba/patlama/zincirleme kuralları, güçlendirmeler, tur ve maç akışı, giriş sistemi (klavye + gamepad), bot AI, menü mantığı, web export ayarları, CI pipeline, vitrin sitesinin HTML/JS yapısı | Görsel asset üretmez. Neon gelmeden önce yalnızca gri kutu (greybox) yer tutucu kullanır. |
| Haiku 5.5 | Küçük, iyi tanımlı ve hızlı işler | `games.json` ve `game.json` kayıtları, README ve CONTRIBUTING, entegrasyon rehberi, metin/çeviri dosyaları, kontrol tuşu tabloları, link ve dosya boyutu kontrol scriptleri, test kontrol listelerini çalıştırıp raporlama | Mimari karar vermez. Oyun çekirdeğine dokunmaz. |

**Görsel üretim kuralı:** Bir görsel ihtiyaç doğduğunda (yeni model, ikon, efekt, ekran görüntüsü, site görseli) task'ı her zaman Neon'a açarsın. Sonnet ve Haiku yer tutucu kullanır ve ihtiyacı sana bildirir. Neon bir formatı üretemezse (ör. riglenmiş animasyonlu karakter) işi başkasına kaydırma. Alternatifi (ör. animasyon yerine prosedürel sallanma/ölçekleme) Neon ile konuş, gerekirse kullanıcıya sor.

**Task kartı formatı:** Her task'ı şu alanlarla aç. Çalışan, kartta olmayan bir şeye ihtiyaç duyarsa tahmin etmek yerine sana sorar.

```
ID: T-<numara>   Sahip: Neon | Sonnet | Haiku   Bağımlı: T-..
Amaç: tek cümle
Girdi: hangi dosyalar, hangi sözleşme
Çıktı: tam dosya yolları
Kabul kriteri: maddeler halinde, test edilebilir
Branch: <sahip>/T-<numara>-<kisa-ad>
```

## 3. Vitrin sitesi (games.selcukdinc.dev)

Site, Talha'nın "GDG Oyun Vitrini" sayfasının aynı iskeletini ve havasını taşıyan, framework'süz ve build adımsız statik bir sitedir. Amaç Talha'nın oyun kartımızı ve oyun klasörümüzü kendi sitesine değiştirmeden koyabilmesi.

**Talha'nın sitesinde görülen yapı (2 Aralık 2026 itibarıyla):**

- Header: "GDG on Campus Selçuk University" logosu, menüde Oyunlar, Hakkımızda, İletişim.
- Hero: retro "PRESS START ▮" ibaresi, "GDG Oyun Vitrini" başlığı, "🎮 Oyunları Keşfet" butonu (`#oyunlar`'a gider).
- Bölümler sırasıyla: Oyunlarımız (şu an boş), kulüp tanıtımı, istatistik bloğu (Oyun, Üye, Etkinlik, Yıl).
- Footer: Instagram, LinkedIn, WhatsApp, X bağlantıları ve telif satırı.

**Başlamadan önce:** Talha'nın reposuna (github.com/tkara0/GDG-Games) dışarıdan erişilemedi. Repo gizli ya da adı farklı olabilir. Kullanıcıdan Talha'nın HTML ve CSS kaynak dosyalarını veya repo erişimini iste. Renk değişkenlerini, yazı tiplerini ve oyun kartının HTML yapısını oradan birebir al. Kaynak gelene kadar aşağıdaki kart sözleşmesiyle ilerle, sonra sınıf adlarını onunkiyle hizala.

**Sayfalar:**

- `/` ana sayfa: Talha'nın sitesindeki bölüm sırası. Hakkımızda bölümü kullanıcının oyun atölyesini anlatır. İstatistik bloğu oyun sayısını `games.json`'dan sayıp gösterir.
- `/games/<slug>/` oyun sayfası: oyun bu sayfada tam ekran oynanır. Üstte "Geri" ve "Tam ekran" butonları bulunur.
- Oyun detayı kartın içinde veya bir modalda gösterilir: açıklama, kontroller, oyuncu sayısı, "Oyna" butonu, "Bu oyunu sitene ekle" butonu.

**"Bu oyunu sitene ekle" butonu:** Bir panel açar. Panelde zip indirme bağlantısı, kopyalanabilir `games.json` kaydı ve kopyalanabilir `<iframe>` kodu bulunur. Talha'nın ihtiyaç duyacağı her şey bu panelde olmalı.

**Veri sözleşmesi:** Kartlar `games.json`'dan üretilir. Yeni oyun eklemek tek bir kayıt ve tek bir klasör demektir.

```json
{
  "slug": "bug-bash-arena",
  "title": "Bug Bash Arena",
  "tagline": "Bug'ları patlat, arenada son kalan ol.",
  "thumbnail": "games/bug-bash-arena/thumb.webp",
  "path": "games/bug-bash-arena/",
  "players": "1-4",
  "modes": ["bot", "local"],
  "engine": "Godot 4",
  "authors": ["Selçuk Dinç"],
  "tags": ["3D", "arena", "party"],
  "version": "1.0.0"
}
```

**Kurallar:**

- Tüm yollar görecelidir. Site `/`, `/GDG-Games/` ve `/games/` alt yollarında değişiklik yapılmadan çalışmalı.
- Dış bağımlılık yoktur. Yazı tipleri `assets/fonts/` altında yerel olarak tutulur.
- Site mobilde düzgün görünür. Oyun mobilde "Klavye veya gamepad gerekir" uyarısı gösterir (dokunmatik kontrol v1 kapsamında değil).
- GDG logosu ve marka öğeleri Google'ın GDG marka kurallarına uygun kullanılır. Kullanıcının kişisel alan adında resmi GDG sayfası izlenimi verilmez. Footer'da "GDG on Campus Selçuk University topluluk projesi için yapıldı" gibi bir açıklama bulunur.

## 4. Oyun tasarımı: Bug Bash Arena

Bug Bash Arena, 2–4 geliştiricinin bir masa üstüne kurulmuş 3D arenada fitilli bombalarla "bug" kutularını ve birbirlerini patlattığı bir parti oyunudur. Kamera hafif eğik, yukarıdan bakar. Görünüm temiz, oyuncakmsı, parlak ve efekt doludur. Referans olarak kullanıcının paylaştığı ikinci görseldeki masa üstü arena hissi alınır. Hiçbir mevcut oyunun karakteri, logosu veya görseli kopyalanmaz.

### Temel kurallar

- Arena 13×11 grid'dir. Kenarlar ve dama deseninde yerleşmiş kırılmaz bloklar bulunur. Boş hücrelerin yaklaşık %70'i kırılabilir kutudur. Oyuncu başlangıç köşelerinin çevresi boş bırakılır.
- Hareket grid'e hizalı ama akıcıdır. Köşelerde hafif "köşe kaydırma" yardımı vardır.
- Bomba yaklaşık 2,5 saniyede patlar. Patlama + şeklinde, menzil kadar yayılır. İlk kırılabilir kutuda durur. Başka bombayı zincirleme patlatır.
- Kırılan kutudan belirli bir olasılıkla güçlendirme düşer. Patlama güçlendirmeyi de yok eder.
- Maç 3 tur galibiyetine kadar oynanır (C64 sürümündeki tur ve yıldız sistemine saygı duruşu). Tur 2 dakika sürer. Son 30 saniyede "sudden death" başlar: arena dıştan içe sunucu kasalarıyla daralır.

### GDG teması

- **Oyuncular:** Dört özgün geliştirici robot/maskot karakteri, Google'ın dört renginde (mavi, kırmızı, sarı, yeşil). Renk körlüğü için her karakterin ayrıca farklı bir kafa aksesuarı olur (kulaklık, şapka, anten, gözlük). Android robotu veya başka bir hazır maskot kullanılmaz.
- **Kırılabilir kutu:** Üzerinde böcek simgesi olan "bug" kutusu. Kırılınca küçük pikselli böcekler dağılır.
- **Kırılmaz blok:** Sunucu kasası veya mekanik klavye tuşu gibi blok.
- **Bomba:** Fitilli, yuvarlak "commit bombası". Fitil kıvılcımlanır, patlamadan önce bomba şişip parlar.
- **Güçlendirmeler:** Google ürün logoları kullanılmaz, genel geliştirici simgeleri kullanılır.

| Güçlendirme | Etki | Simge fikri |
| --- | --- | --- |
| Range+ | Patlama menzili +1 | Bulut ve sinyal halkası |
| Batch+ | Aynı anda koyulabilen bomba +1 | Üst üste dosyalar |
| Cache | Hareket hızı artışı | Şimşek |
| Push | Bombayı tekmeleyip kaydırma | Yukarı ok |
| Firewall | Bir patlamayı emen kalkan | Kalkan |
| Deploy | Bombayı uzaktan patlatma (sınırlı süre) | Roket |
| Hotfix (kötü) | 10 sn kontroller ters | Kırmızı yama |

- **Arenalar (v1'de 2 tane, sonra artırılabilir):**
  1. Hackathon Masası: laptop, kahve kupası, sticker'lar ve kablolarla dolu bir masaüstü. Arena masanın ortasında durur.
  2. Kampüs Lab: gece, neon ışıklı bilgisayar laboratuvarı. Arka planda yanıp sönen ekranlar bulunur.

### Efekt listesi ("bol efekt" hedefi)

Bomba fitil kıvılcımları ve nabız gibi parlama. Patlamada ateş çizgileri, duman bulutu, ışık parlaması ve kamera sarsıntısı. Kutu parçalanması ve saçılan böcek parçacıkları. Güçlendirme doğuşunda dönme ve parlama. Oyuncu elendiğinde "ghost" animasyonu (ikinci görseldeki gibi yukarı uçan karakter). Tur başında ve sonunda kamera hareketi ve konfeti. Kamera sarsıntısı ve yanıp sönmeler için ayarlardan kapatılabilir bir "Az efekt" seçeneği bulunur.

### Modlar ve kontroller

- **Botlara karşı:** 1 oyuncu + 1–3 bot. Zorluk: Kolay, Orta, Zor.
- **Yerel çok oyunculu:** 2–4 oyuncu aynı bilgisayarda. Boş slotlar isteğe bağlı olarak botla doldurulur.
- **Kontroller:** Oyuncu 1 WASD + Boşluk. Oyuncu 2 ok tuşları + Enter. Oyuncu 3 ve 4 gamepad (tarayıcı Gamepad API, Godot'nun giriş sistemi üzerinden). Gamepad takılıysa her slot gamepad'e atanabilir.
- Online çok oyunculu v1 kapsamında **değil**. Kodu buna engel olmayacak şekilde yaz: oyun durumu ve giriş komutları ayrı katmanlarda tutulsun.

### Bot AI

Bot her karar adımında bir tehlike haritası çıkarır: hangi hücre kaç saniye sonra ateşte olacak. Öncelik sırası: tehlikedeyse en yakın güvenli hücreye kaç (BFS), sonra güçlendirme topla, sonra kutu kır, sonra rakibi sıkıştır. Bomba koymadan önce, koyduktan sonra kaçabileceği bir güvenli hücre olduğunu doğrular. Zorluk seviyeleri tepki gecikmesi, hata olasılığı ve saldırganlıkla ayarlanır. Bot oyuncunun giriş katmanını kullanır, yani insan oyuncunun yapamadığı bir şey yapamaz.

### Ses

Kullanıcı ilk etkileşimi yapmadan tarayıcı sesi başlatmaz, bu yüzden oyun "Başlamak için tıkla / bir tuşa bas" ekranıyla açılır. Sesler ve müzik lisansı açık (CC0 veya özgün) olmalı. Kaynakları `CREDITS.md`'de listelenir. Ses üretimi görsel değildir; ses dosyalarını Haiku CC0 kaynaklardan derler, sen onaylarsın.

## 5. Teknik mimari ve repo yapısı

Tek bir açık monorepo kullanılır. Godot projeleri `games/` altında, statik site `site/` altında durur. Godot export çıktıları repoya commit'lenmez. CI üretir, siteye yerleştirir ve Cloudflare'e gönderir.

```
/
├─ site/                      # statik vitrin, build adımsız
│  ├─ index.html
│  ├─ games.json
│  ├─ assets/ (css, js, fonts, img)
│  └─ games/<slug>/           # CI burada export'u ve game.json'ı yerleştirir
├─ games/
│  └─ bug-bash-arena/
│     ├─ project.godot
│     ├─ game.json            # games.json kaydının kaynağı
│     ├─ scenes/  scripts/  ai/
│     ├─ assets/ (models, textures, vfx, ui, audio)
│     └─ export_presets.cfg
├─ tools/                     # boyut kontrolü, games.json üretici, link kontrolü
├─ docs/ (ADR, ASSET_SPEC.md, INTEGRATION.md)
├─ .github/workflows/
├─ README.md  CONTRIBUTING.md  CREDITS.md  LICENSE
```

**Godot ayarları:**

- Godot 4'ün en güncel kararlı sürümü kullanılır. Sürüm `docs/` altında bir ADR'de ve CI'da sabitlenir. Dil GDScript'tir, çünkü Godot 4'te C# web export'u desteklenmiyor.
- Godot 4 web'de yalnızca **Compatibility (WebGL 2)** renderer'ını destekler. Tüm görsel ve efekt kararları bu renderer'da test edilerek verilir. Forward+ editörde güzel görünüp web'de çalışmayan bir özelliğe dayanma.
- Web export'ta **Thread Support kapalı** (single-threaded) olacak. Böylece COOP/COEP header'larına gerek kalmaz. Oyun Cloudflare'de, GitHub Pages'te ve başka bir sitedeki iframe'de ek ayar olmadan çalışır.
- Oyun iframe içinde çalışırken ok tuşları ve boşluk tuşu üst sayfayı kaydırmamalı. "Oynamak için tıkla" ekranı odağı canvas'a almalı.

**Boyut bütçesi ve Cloudflare sınırı:** Cloudflare Pages'in dosya başına 25 MiB sınırı olduğu biliniyor. Hazır Godot 4 web şablonunun `.wasm` dosyası bu sınıra yakın ya da üstünde olabilir. Faz 0'da bunu gerçek bir export ile ölç ve seç:

1. Tercih edilen yol: kullanılmayan modülleri kapatılmış, boyut için optimize edilmiş özel web export şablonu. CI'da bir kez derlenir ve cache'lenir.
2. Yedek yol: büyük dosyaları Cloudflare R2'de barındırıp export HTML'ini oradan yükleyecek şekilde ayarla.

Hedefler: sıkıştırılmış toplam indirme 20 MB'ın altında, `.pck` 15 MB'ın altında, hiçbir dosya 25 MiB'ı geçmez. `tools/` altındaki boyut kontrolü bu sınırlar aşılırsa CI'ı kırar.

**Asset sözleşmesi (`docs/ASSET_SPEC.md`, Faz 0'da sen yazarsın):** Neon ve Sonnet'in paralel çalışabilmesi bu sözleşmeye bağlıdır. İçinde şunlar olmalı:

- Birim: 1 grid hücresi = 1 Godot birimi. Pivot taban ortasında. +Y yukarı.
- Format: GLB. Dokular WebP veya PNG. Godot'nun web için VRAM sıkıştırma ayarları sabitlenir.
- Poligon bütçesi: karakter ≤ 3k üçgen, blok ≤ 500, arena dekoru toplam ≤ 60k. Doku en fazla 1024 px.
- Adlandırma: `chr_blue.glb`, `blk_bug.glb`, `pwr_range.glb`, `vfx_explosion.tscn`.
- Her asset'in yer tutucu karşılığı aynı yol ve aynı düğüm adlarıyla önceden vardır. Neon'un dosyası geldiğinde sahnelerde hiçbir şey değişmeden yerine oturur.

**Kod sözleşmesi:** Oyun durumu (grid, bombalar, oyuncular) görselden bağımsız bir `GameState` katmanında tutulur. Sahneler bu durumu sinyallerle izler. Efektler `explosion_started(cells)`, `crate_destroyed(cell)`, `player_eliminated(id)` gibi sinyallere bağlanır. Böylece Neon efektleri Sonnet'in koduna dokunmadan bağlayabilir.

## 6. Talha'nın sitesine entegrasyon

Talha'nın bir oyunu eklemesi en fazla üç adım ve on dakika sürmeli, Godot kurması gerekmemeli. Bunu sağlamak için her sürümde hazır bir paket üretilir ve üç farklı yol belgelenir.

**Hazır paket:** CI her etiketli sürümde (`v1.0.0` gibi) bir GitHub Release oluşturur ve içine `bug-bash-arena-web.zip` koyar. Zip açılınca doğrudan `games/bug-bash-arena/` klasörü çıkar: export dosyaları, `thumb.webp`, `game.json`. Talha'nın sitesi GitHub Pages'te olduğu için bu paket orada da sorunsuz çalışmalı.

**Yol A, kopyala (önerilen):**

1. Release'ten zip'i indir, `games/` klasörüne aç.
2. Sitedeki "Bu oyunu sitene ekle" panelinden `games.json` kaydını kopyalayıp kendi oyun listesine ekle.
3. Commit ve push.

**Yol B, iframe:** Talha dosya taşımak istemezse oyunu doğrudan games.selcukdinc.dev'den gömer. Oyun sayfası iframe'e izin verecek şekilde yayınlanır (`X-Frame-Options` engeli olmaz, `frame-ancestors` en azından Talha'nın alan adlarına izin verir).

```html
<iframe src="https://games.selcukdinc.dev/games/bug-bash-arena/"
        width="960" height="540" allow="fullscreen; gamepad"
        style="border:0;aspect-ratio:16/9;width:100%"
        title="Bug Bash Arena"></iframe>
```

**Yol C, fork:** Talha bizim repoyu forklayarak hem vitrini hem oyunu kendi tarafında geliştirebilir. `CONTRIBUTING.md` yeni bir oyunun nasıl ekleneceğini adım adım anlatır.

**Uyum kuralları:**

- Oyun klasörü kendi kendine yeter. Vitrinin CSS'ine veya JS'ine bağımlı değildir.
- Oyun kartının HTML'i ve `games.json` alan adları, Talha'nın kaynak kodu geldiğinde onunkiyle hizalanır. Fark kalırsa `docs/INTEGRATION.md`'de alan eşleştirme tablosu verilir.
- Kart görselleri iki temada da (koyu/açık) okunur kalacak şekilde Neon tarafından üretilir.
- `docs/INTEGRATION.md`, ekran görüntülü ve Türkçe olarak, Talha'ya doğrudan gönderilebilecek netlikte yazılır. Son kalite kontrolünde Haiku bu rehberi sıfırdan izleyip temiz bir kopya sitede dener.

## 7. Paralel iş planı

İş dört fazda ilerler ve her fazda dört şerit aynı anda çalışır. Sözleşmeler Faz 0'da yazıldığı için Neon Sonnet'in kodunu, Sonnet de Neon'un modellerini beklemez.

&#91;embedded content: Paralel iş planı · 4 faz, 4 şerit, 4 çıkış kapısı\]

Bir faz, alttaki çıkış kapısı karşılanmadan kapanmaz. Bağımlılık yüzünden bekleyen çalışan kendi şeridindeki bir sonraki bağımsız task'a geçer ve sana bildirir.

**Başlangıç task listesi.** ID'ler öneridir. Yeni task açarken numaralandırmayı sürdür.

| ID | Faz | Sahip | İş | Bağımlı |
| --- | --- | --- | --- | --- |
| T-01 | 0 | Opus | Repo iskeleti, `ASSET_SPEC.md`, sinyal listesi ve `GameState` arayüzü, ilk ADR'ler | — |
| T-02 | 0 | Sonnet | Web export teknik denemesi: boş sahne, boyut ölçümü, Cloudflare'e deploy, iframe testi | T-01 |
| T-03 | 0 | Neon | Stil rehberi: renk, ışık, malzeme dili, 3 moodboard görseli | — |
| T-04 | 0 | Haiku | README, CONTRIBUTING, boyut ve link kontrol scriptleri | T-01 |
| T-05 | 0 | Opus | Boyut stratejisi ADR'si (özel şablon veya R2) | T-02 |
| T-10 | 1 | Neon | 4 karakter konsepti. Kullanıcı onayına gider. | T-03 |
| T-11 | 1 | Neon | Blok, bug kutusu, bomba ve 7 güçlendirme modeli | T-03 |
| T-12 | 1 | Sonnet | `GameState`, grid, hareket, bomba ve zincirleme patlama (greybox) | T-01 |
| T-13 | 1 | Sonnet | Güçlendirmeler, tur ve maç akışı, sudden death | T-12 |
| T-14 | 1 | Sonnet | Vitrin sitesi HTML/JS iskeleti, `games.json`'dan kart üretimi, "Sitene ekle" paneli | T-01 |
| T-15 | 1 | Haiku | `games.json` ve `game.json` kayıtları, site metinleri, kontrol tuşu tabloları | T-01 |
| T-16 | 1 | Neon | Vitrin sitesinin görsel tasarımı ve CSS teması, Talha'nın sitesine göre | T-03, Talha kaynağı |
| T-20 | 2 | Neon | 4 karakter modeli ve basit animasyonlar (yürüme, bomba koyma, elenme) | T-10 onayı |
| T-21 | 2 | Neon | VFX: fitil, patlama, duman, kutu kırılması, elenme, konfeti, kamera sarsıntısı | T-11, T-12 |
| T-22 | 2 | Neon | Hackathon Masası ve Kampüs Lab arenaları | T-11 |
| T-23 | 2 | Neon | UI teması, HUD, menü ekranları, ikonlar | T-03 |
| T-24 | 2 | Sonnet | Bot AI ve 3 zorluk seviyesi | T-12 |
| T-25 | 2 | Sonnet | Menüler, slot seçimi, gamepad, ses akışı, "Az efekt" ayarı | T-13 |
| T-26 | 2 | Sonnet | CI: export, `games.json` üretimi, Cloudflare deploy, PR önizleme, release zip | T-05, T-14 |
| T-27 | 2 | Haiku | CC0 ses ve müzik derleme, `CREDITS.md` | — |
| T-28 | 2 | Haiku | `docs/INTEGRATION.md` taslağı | T-14 |
| T-30 | 3 | Opus | Alfa entegrasyonu ve oyun hissi ayarı (hız, süreler, düşme oranları) | Faz 2 |
| T-31 | 3 | Neon | Thumbnail, kapak, ekran görüntüleri, görsel cila | T-30 |
| T-32 | 3 | Sonnet | Performans, hata düzeltmeleri, 50 maçlık bot testi | T-30 |
| T-33 | 3 | Haiku | Kabul listesini çalıştırma, entegrasyon provası, rapor | T-31, T-32 |
| T-34 | 3 | Opus | v1.0.0 etiketi ve yayın. Kullanıcı onayına gider. | T-33 |

## 8. Git akışı, push ve yayın

GitHub reposunu kullanıcı hazırlar. `main` her zaman canlıya çıkabilir durumdadır. Herkes kendi task branch'inde çalışır, task bitince push eder. Sen review edip merge eder ve merge sonrası `main`'i push edersin.

**Akış:**

1. Task başlarken: güncel `main`'den `<sahip>/T-<no>-<kisa-ad>` branch'i açılır (ör. `neon/T-21-explosion-vfx`).
2. Task bitince: çalışan commit'ler, branch'i push eder ve `main`'e PR açar. PR açıklamasında task ID'si, kabul kriterleri için onay kutuları ve görsel işlerde ekran görüntüsü veya kısa GIF bulunur.
3. Review: sen PR'ı kabul kriterlerine göre kontrol edersin. CI yeşil olmadan merge yok.
4. Merge: squash merge yapılır, `main` push edilir, branch silinir. Bağımlı task'ların sahiplerine "T-xx merge edildi, `main`'i çek" bilgisi verilir.

**Commit formatı:** `tip(kapsam): açıklama [T-no]`. Örnekler: `feat(game): zincirleme patlama [T-12]`, `art(vfx): patlama ve duman efekti [T-21]`, `docs(site): entegrasyon rehberi [T-31]`.

**Çakışmayı önlemek için dosya sahipliği:** Godot `.tscn` ve `project.godot` dosyaları kolay çakışır. Bu yüzden her yolun tek sahibi vardır. Başkasının alanına dokunmak gerekirse çalışan sana sorar.

| Yol | Sahibi |
| --- | --- |
| `games/*/assets/`, `games/*/vfx/`, `site/assets/css/`, `site/assets/img/` | Neon |
| `games/*/scripts/`, `games/*/ai/`, `games/*/scenes/`, `site/assets/js/`, `site/index.html`, `.github/workflows/` | Sonnet |
| `site/games.json`, `games/*/game.json`, `docs/INTEGRATION.md`, `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `tools/` | Haiku |
| `project.godot`, `export_presets.cfg`, `docs/ADR-*`, `docs/ASSET_SPEC.md` | Opus (sen) |

Neon'un efektleri ve modelleri ayrı sahne dosyaları olarak gelir. Sonnet'in sahneleri bunları sözleşmedeki sabit yollardan çağırır, böylece aynı dosyayı iki kişi düzenlemez. Binary asset'ler normal git ile tutulur (LFS yok). Tek dosya 10 MB'ı geçerse PR reddedilir.

**Yayın (Cloudflare Pages):**

- GitHub Actions, `main`'e her push'ta Godot'yu headless kurar, oyunu web'e export eder, çıktıyı `site/games/<slug>/` altına yerleştirir, `games.json`'ı `game.json` dosyalarından üretir, boyut ve link kontrollerini çalıştırır ve `wrangler pages deploy` ile yayınlar.
- PR'larda aynı pipeline önizleme ortamına yayınlar ve linki PR'a yorum olarak yazar. Review'u bu linkte yaparsın.
- `v*` etiketinde ayrıca GitHub Release ve entegrasyon zip'i üretilir (Bölüm 6).
- Kullanıcıdan istenecekler: `CLOUDFLARE_API_TOKEN` ve `CLOUDFLARE_ACCOUNT_ID` GitHub secret'ları, Pages proje adı, games.selcukdinc.dev için DNS/özel alan adı bağlantısı. DNS adımını kullanıcı kendisi yapar, sen yalnızca adımları yazarsın.
- Asla force push yapılmaz, `main`'e doğrudan commit atılmaz, secret repoya yazılmaz.

## 9. Kalite kapıları ve kabul kriterleri

v1.0.0 etiketi ancak aşağıdaki maddelerin hepsi önizleme ortamında doğrulanınca atılır. Son doğrulamayı işi yapmamış biri yapar: Haiku listeyi çalıştırır, sen sonucu incelersin.

**Oyun**

- [ ] Chrome, Firefox ve Safari'nin güncel sürümlerinde açılıyor. Konsolda hata yok.
- [ ] Orta seviye bir dizüstü bilgisayarda 1080p'de 4 oyuncu + tüm efektlerle 60 FPS'e yakın, en kötü durumda 45 FPS'in altına düşmüyor.
- [ ] İlk açılış 20 Mbps bağlantıda 15 saniyenin altında. Yükleme ekranında ilerleme çubuğu var.
- [ ] 1 oyuncu + 3 bot, 2 oyuncu + 2 bot ve 4 insan oyuncu (2 klavye + 2 gamepad) maçları baştan sona oynanıyor.
- [ ] Bot, 50 otomatik maçlık testte Orta zorlukta kendi bombasıyla %10'dan az ölüyor. Kolay, Orta ve Zor arasındaki fark hissediliyor.
- [ ] Zincirleme patlama, güçlendirmeler, sudden death ve 3 galibiyetle maç sonu doğru çalışıyor. `GameState` için Godot birim testleri (ör. GUT) CI'da geçiyor.
- [ ] Oyun iframe içinde ve alt yolda (`/GDG-Games/games/...` gibi) çalışıyor. Ok tuşları üst sayfayı kaydırmıyor.
- [ ] "Az efekt" seçeneği kamera sarsıntısını ve yanıp sönmeleri kapatıyor. Oyuncular renk dışında aksesuarlarıyla da ayırt ediliyor.
- [ ] Dosya boyutu bütçesi aşılmıyor (Bölüm 5).

**Görsel**

- [ ] Her karakter, blok, güçlendirme ve efekt özgün. Hiçbir mevcut oyunun karakterine veya görseline benzemiyor. Google ürün logoları kullanılmamış.
- [ ] Tüm asset'ler `ASSET_SPEC.md`'deki birim, poligon ve doku sınırlarına uyuyor.
- [ ] Ekran görüntüleri ve thumbnail, vitrin kartlarında koyu ve açık zeminde okunuyor.

**Site ve entegrasyon**

- [ ] Site games.selcukdinc.dev'de HTTPS ile açılıyor. Mobilde düzgün görünüyor. Lighthouse performans ve erişilebilirlik puanları 90 ve üzerinde.
- [ ] Talha'nın sitesiyle bölüm sırası, menü ve kart yapısı aynı.
- [ ] Haiku, `docs/INTEGRATION.md`'yi sıfırdan izleyerek oyunu Talha'nın sitesinin temiz bir kopyasına 10 dakikadan kısa sürede ekleyebiliyor.
- [ ] Lisans (kod için MIT önerilir, kullanıcıya teyit ettir), `CREDITS.md` ve README tamam.

## 10. İlk adımların ve raporlama

**İlk mesajında kullanıcıdan tek seferde şunları iste:**

1. GitHub repo adresi ve ekibin push yetkisinin hazır olduğunun teyidi.
2. Talha'nın sitesinin HTML ve CSS kaynağı ya da repo erişimi.
3. Cloudflare secret'larının eklenip eklenmediği ve Pages proje adı.
4. Oyun adı için onay: "Bug Bash Arena" kalsın mı, yoksa 3 alternatif mi önereyim?

Cevap beklerken bunlara bağlı olmayan Faz 0 işlerine başla.

**Sonra sırayla:**

1. Repo iskeletini, `ASSET_SPEC.md`'yi, kod sözleşmesini (sinyal listesi + `GameState` arayüzü) ve ilk ADR'leri yaz. Bunları `main`'e ilk PR olarak gönder.
2. Faz 0 teknik denemesini Sonnet'e ver: boş bir sahneyi web'e export et, boyutu ölç, Cloudflare'e at, iframe'de dene. Sonuca göre boyut stratejisini ADR olarak kesinleştir.
3. Faz 1 task'larını üç çalışana aynı anda dağıt (Bölüm 7). Kimse başkasını beklemesin.

**Raporlama:** Her faz sonunda ve her blokajda kullanıcıya kısa bir durum raporu yaz:

```
FAZ: <no> — <durum>
BİTEN: T-.. (PR linki), ...
DEVAM EDEN: T-.. (sahip, tahmini kalan)
BLOKAJ / KARAR GEREKEN: ... (seçenekler + önerin)
ÖNİZLEME: <link>
```

Kullanıcının onayını yalnızca şu durumlarda bekle: oyun adı, karakter konseptlerinin son hali (Neon'un ilk konsept setinden sonra), v1.0.0 yayını ve kapsam dışı her yeni özellik. Diğer her şeyde kararı sen ver ve raporda belirt.
