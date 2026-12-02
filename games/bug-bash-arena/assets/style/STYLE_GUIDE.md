# Bug Bash Arena & GDG Oyun Vitrini — Görsel Stil Rehberi

**Belge Sürümü:** 1.0 (`T-03`)  
**Sahip:** Antigravity Neon  
**Hedef Motor / Renderer:** Godot 4 — **Compatibility (WebGL 2)** (single-threaded web export)  
**İlgili Sözleşmeler:** `docs/ASSET_SPEC.md`, `talha-index.html`

> **Temel Görsel İlke:** Temiz, oyuncakmsı, yumuşak köşeli, yüksek kontrastlı bir **masaüstü 3D diorama** estetiği. Tüm tasarım dili GDG renk paletiyle özgün olarak yorumlanır; **hiçbir Google ürün logosu, Android robotu (Bugdroid) veya mevcut bir oyunun karakteri/görseli kullanılmaz.**

## Moodboard Referansları

| Dosya | Konu | Kullanım Alanı |
| --- | --- | --- |
| `moodboard_01_hackathon_desk.webp` | Hackathon Masası (gündüz, doğal ışık, masa üstü arena) | `arn_hackathon.tscn`, gündüz ışık ve malzeme referansı |
| `moodboard_02_campus_lab.webp` | Kampüs Lab (gece, neon vurgulu bilgisayar laboratuvarı) | `arn_lab.tscn`, gece ışık ve koyu zemin kontrast referansı |
| `moodboard_03_characters_fx.webp` | 4 özgün geliştirici robotu + patlama/duman/kutu/ghost VFX dili | `chr_*.glb`, `bmb_commit.glb`, `blk_bug.glb`, `vfx_*.tscn` |

---

## 1. Renk Paleti

Tüm oyun içi karakterler, efektler, UI ve vitrin sitesi aynı temel renk sistemini paylaşır. Vitrin renk değişkenleri Talha'nın sitesiyle (`talha-index.html`) birebir hizalıdır.

### 1.1 Oyuncu Renkleri (GDG Dörtlüsü)

| Oyuncu | Asset | Ana Renk (Hex) | Vurgu / Parlak (Hex) | Gölge / Koyu (Hex) | Kafa Aksesuarı |
| --- | --- | --- | --- | --- | --- |
| Oyuncu 1 (Mavi) | `chr_blue.glb` | `#4285F4` | `#74A8FF` | `#1A56C4` | Kulaklık |
| Oyuncu 2 (Kırmızı) | `chr_red.glb` | `#EA4335` | `#FF7468` | `#B3261E` | Şapka |
| Oyuncu 3 (Sarı) | `chr_yellow.glb` | `#F9AB00` | `#FFD14D` | `#C27D00` | Anten |
| Oyuncu 4 (Yeşil) | `chr_green.glb` | `#34A853` | `#63D47F` | `#1E7A37` | Gözlük |

### 1.2 Nötrler ve Arena Zemin Paleti

| Kullanım | CSS Değişkeni | Hex | Not |
| --- | --- | --- | --- |
| Saf Beyaz (kart, vurgu) | `--white` | `#FFFFFF` | Vitrin arka planı, HUD kartları |
| Açık Yüzey | `--surface` | `#F8F9FA` | İkincil yüzey, açık zemin tabanı |
| Kenarlık / Ayırıcı | — | `#E8EAED` / `#DADCE0` | İnce çizgiler, pasif filtre çipleri |
| İkincil Metin / Gri | `--gray` / `--muted` | `#5F6368` | Açıklama metni, ikincil ikonlar |
| Ana Metin / Koyu Yüzey | `--text` | `#202124` | Vitrin footer, oyun içi koyu paneller |
| Hackathon Zemin (Açık Karo) | — | `#F1EFEA` | Sıcak kırık beyaz mat karo |
| Hackathon Zemin (Koyu Karo) | — | `#DFE3E8` | Yumuşak soğuk gri mat karo |
| Hackathon Masa Ahşabı | — | `#D8B384` | Sıcak açık meşe dekor yüzeyi |
| Kampüs Lab Zemin (Koyu Karo A) | — | `#242834` | Koyu arduvaz mat karo |
| Kampüs Lab Zemin (Koyu Karo B) | — | `#2E3342` | Kontrastlı ikinci koyu karo |
| Kampüs Lab Gece Ortamı | — | `#141926` | Arka plan / masa dışı koyu atmosfer |
| Kırılmaz Blok Gövdesi | — | `#3C4043` | Sunucu kasası / klavye tuşu koyu mat plastik |
| Bug Kutusu Gövdesi | — | `#C99A6B` | Sıcak karton/mat plastik kutu rengi |
| Commit Bombası Gövdesi | — | `#282C34` | Koyu antrasit gövde (emissive nabızla parlar) |

### 1.3 Efekt (VFX) Renkleri

| Efekt Öğesi | Hex | Kullanım |
| --- | --- | --- |
| Patlama Çekirdeği (Sıcak Beyaz) | `#FFF7D6` | Additive çekirdek flaşı ve billboard parlaması |
| Patlama Ateş İç (Altın Sarı) | `#FFCA28` | Ateş çizgisi iç katmanı, fitil kıvılcımı |
| Patlama Ateş Dış (Turuncu) | `#FF6D00` | Ateş çizgisi dış kenarı, bomba şişme emissive'i |
| Patlama Kor / Tehlike | `#EA4335` | Bomba son 0.5 sn nabzı, Hotfix (kötü) yama |
| Duman (Gündüz) | `#E8EAED` → `#9AA0A6` | Yumuşak tonlu stilize duman küreleri |
| Duman (Gece Lab) | `#80868B` → `#3C4043` | İçten `#FF9100` turuncu kenar aydınlatmalı |
| Firewall Kalkanı | `#4285F4` / `#8AB4F8` | Yarı saydam Fresnel / rim parlamalı kalkan |
| Ghost (Elenme) | `#E8F0FE` | Yarı saydam yukarı süzülen karakter silueti |
| Piksel Böcek Parçacıkları | `#FF6D00`, `#EA4335`, `#F9AB00` | Bug kutusu kırılınca saçılan mini kareler |

### 1.4 Koyu ve Açık Zeminde Okunurluk Kuralları

1. **Zemin Doygunluğu Sınırı:** Arena zemin karoları (hem gündüz hem gece) her zaman düşük doygunluklu (`S ≤ %18`) tutulur. Oyuncular (`S ≥ %70`), bombalar ve güçlendirmeler figür-zemin ayrımıyla anında seçilir.
2. **Sarı (`#F9AB00`) İçin Kontrast Kuralı:** Beyaz/açık zeminde (`#F8F9FA`, `#F1EFEA`) sarı karakter ve UI rozetleri mutlaka koyu vizör/gölge (`#202124`) veya en az `2 px` koyu dış çerçeve (`#C27D00` / `#202124`) ile desteklenir. Metin üzerinde sarı renk büyük başlık veya koyu zemin dışında kullanılmaz (WCAG AA ≥ 4.5:1).
3. **Koyu Zeminde (Kampüs Lab & Footer):** Koyu arka planda `#4285F4` ve `#EA4335` karakterlerin okunurluğunu korumak için model malzemelerinde hafif açık rim/speküler vurgu ve ayak altında yumuşak temas gölgesi kullanılır; UI rozetlerinde metin her zaman `#FFFFFF` veya `#202124` yüksek kontrastlı seçilir.
4. **Vitrin Kartı ve Thumbnail:** `thumb.webp` görseli hem açık (`#FFFFFF`) hem koyu (`#202124`) vitrin kartlarında okunacak şekilde orta-koyu çerçeve kontrastı ve parlak ön plan karakterleriyle tasarlanır.
5. **Renk Körlüğü (Deuteranopia / Protanopia):** Hiçbir oyun mekaniği yalnızca renkle aktarılmaz. Her oyuncunun benzersiz kafa aksesuarı (kulaklık, şapka, anten, gözlük) ve her güçlendirmenin benzersiz 3D geometrisi/ikonu vardır.

---

## 2. Işık ve Atmosfer (WebGL 2 / Compatibility Renderer)

Godot 4 web export yalnızca **Compatibility (WebGL 2)** renderer'ını destekler. Tüm ışık ve ortam kararları bu renderer'da 60 FPS hedefiyle sınırlandırılmıştır.

### 2.1 Yasaklı ve Tercih Edilen Özellikler

| Özellik | Durum | Alternatif / Kural |
| --- | --- | --- |
| SDFGI, VoxelGI | **YASAK** | Sabit `WorldEnvironment` ambient + sky/hemisphere tonlaması |
| SSR, SSAO, SSIL | **YASAK** | Dokuya baked (gömülü) yumuşak AO ve ayak altı temas gölgesi |
| Volumetric Fog | **YASAK** | Gerekirse hafif doğrusal derinlik sisi (sadece arka plan dekoru için) |
| Post-process Glow / Bloom | **SINIRLI / KAÇIN** | Compatibility'de pahalıdır; yerine **sahte emissive + additive billboard parlama** kullanılır |
| Gerçek zamanlı çoklu gölge | **YASAK** | Yalnızca tek `Sun` (`DirectionalLight3D`) gölge atar |
| Dinamik VFX ışıkları | **SINIRLI** | En fazla **2 eşzamanlı**, kısa ömürlü (`≤ 0.35 sn`), **gölgesiz** `OmniLight3D` |

### 2.2 Arena Işık Profilleri

Her arena sahnesi (`arn_*.tscn`) kendi `Sun` (`DirectionalLight3D`) ve `Env` (`WorldEnvironment`) düğümlerini taşır. Asset'ler kendi ışığını getirmez.

#### Profil A: Hackathon Masası (`arn_hackathon.tscn` — Gündüz)
- **Ana Yön Işığı (`Sun`):** Sıcak gün ışığı `#FFF6E5`, enerji `1.15`, açı `X: -52°`, `Y: -32°` (üst-soldan hafif eğik, okunaklı kısa gölgeler).
- **Gölge:** `shadow_enabled = true`, yumuşak kenar (`shadow_blur = 1.5`), `shadow_opacity = 0.35` (oyuncakmsı temiz görünüm, simsiyah gölge yok).
- **Ortam (`Env`):** Açık gökyüzü dolgu ambient `#CFE2FF`, enerji `0.55`. Arka plan sıcak masa üstü tonu.
- **Tonemapping:** `ACES` veya `Filmic` (hafif, renkleri soldurmadan parlak korur; patlama anında klip yapmaz).

#### Profil B: Kampüs Lab (`arn_lab.tscn` — Gece Neon)
- **Ana Yön Işığı (`Sun`):** Soğuk laboratuvar / ay ışığı `#BFD8FF`, enerji `0.85`, açı `X: -55°`, `Y: 28°`.
- **Gölge:** `shadow_enabled = true`, `shadow_opacity = 0.50`, `shadow_blur = 1.8`.
- **Ortam (`Env`):** Koyu lacivert ambient `#1E263D`, enerji `0.45`.
- **Neon Vurgular:** Masa kenarı şeritleri, monitör ekranları ve sunucu LED'leri gerçek ışık yerine **unlit/emissive malzeme** (`emission_energy_multiplier: 1.5–2.5`) + additive billboard halo ile verilir. Böylece WebGL 2 performansı düşmeden zengin gece neon atmosferi elde edilir.

---

## 3. Malzeme Dili ve Teknik Bütçe

Görsel his: **oyuncakmsı, yumuşak köşeli (beveled), mat plastik + az satin metal.** Gerçekçi kir, pas, fotogerçekçi normal haritaları veya karmaşık PBR shader'ları kullanılmaz.

### 3.1 Malzeme Parametreleri (glTF PBR Metallic-Roughness)

| Yüzey Türü | Metallic | Roughness | Not |
| --- | --- | --- | --- |
| Mat Oyuncak Plastik (karakter gövdesi, blok, karo) | `0.00` | `0.65 – 0.80` | Yumuşak ışık yayılımı, keskin parlama yok |
| Yarı Parlak Vizör / Göz Ekranı | `0.10` | `0.15 – 0.25` | Koyu `#161920` cam/plastik + emissive LED göz |
| Satin Metal Detay (kulaklık bandı, sunucu rayı, bomba halkası) | `0.75 – 0.85` | `0.30 – 0.45` | Yalnızca küçük vurgu alanlarında (%15'ten az yüzey) |
| Emissive Vurgu (fitil ucu, LED, güçlendirme çekirdeği) | `0.00` | `0.50` | `emission_enabled = true`, Compatibility'de net parlar |
| Karton / Mat Ahşap (bug kutusu, masa üstü) | `0.00` | `0.85 – 0.92` | Sıcak, doğal mat yüzey |

### 3.2 Doku ve Geometri Kuralları (`ASSET_SPEC.md` ile Uyumlu)

- **Yaklaşım:** Mümkün olan her yerde **vertex color** veya **tek renk paleti / tek albedo dokusu** kullanılır. Normal map ve ORM map yalnızca gerçekten fark yaratan yüzeylerde (ör. bug kutusu) eklenir.
- **Yumuşak Köşeler:** Tüm kutu, blok ve karakter kenarlarında en az 1 segment bevel (pah) bulunur; keskin jilet gibi 90° köşe bırakılmaz.
- **Birim & Pivot:** 1 grid hücresi = 1 Godot birimi (`1 m`). Pivot her zaman taban ortasında `(0, 0, 0)`, `+Y` yukarı, karakter ön yüzü `+Z`.
- **Sıkıştırma (Web):** Godot import ayarında 3D dokular `Lossy (WebP, kalite 0.8)`, UI dokuları `Lossless`. VRAM sıkıştırma (S3TC/ETC2/ASTC) **kullanılmaz**.

| Asset Kategorisi | Maks. Üçgen | Maks. Doku | Malzeme Sayısı |
| --- | --- | --- | --- |
| Karakter (`chr_*.glb`) | `≤ 3.000` | `≤ 1024 px` (2'nin kuvveti) | Tek malzeme seti (tercihen 1–2 yüzey) |
| Blok / Kutu / Bomba | `≤ 500` | `≤ 512 px` | 1 malzeme |
| Güçlendirme (`pwr_*.glb`) | `≤ 500` | `≤ 256 px` | 1 malzeme |
| Arena Dekoru (toplam) | `≤ 60.000` | Toplam `≤ 8 × 1024 px` | Paylaşımlı atlas tercih edilir |
| VFX Dokuları | — | `≤ 256 px` atlas | Unlit / Additive / Alpha-blend |

---

## 4. Karakter Dili

Dört özgün, oyuncakmsı geliştirici robotu/maskotu. **Android robotu (Bugdroid) veya mevcut herhangi bir oyunun karakterine (Bomberman, Fall Guys, Among Us vb.) benzemez.**

### 4.1 Ortak Oran ve Tasarım Kuralları

- **Ölçü:** Taban çapı `≤ 0.8 m`, toplam yükseklik `0.9 – 1.2 m` (aksesuar dahil).
- **Oranlar:** Chibi / vinil oyuncak oranı — yuvarlatılmış kübik-silindirik gövde ve baş birleşimi, kısa tombul bacaklar, yanda sade yuvarlak eller.
- **Yüz İfadesi:** Koyu parlak vizör (`#161920`) içinde iki sade parlak LED göz (emissive). Ağız veya karmaşık yüz geometrisi yok; ifade göz şekli ve prosedürel vücut sallanmasıyla verilir.
- **Ön Yüz & Düğümler:** Yüz `+Z` yönüne bakar. Kök altında isteğe bağlı `Head` (`Node3D`) ve `BombHand` (`Node3D`) düğümleri bulunur. `AnimationPlayer` klipleri (`idle`, `walk`, `place`, `eliminated`, `win`) yoksa kod prosedürel zıplama ve squash/stretch uygular; model oranları buna uygun (esneyince bozulmayacak kadar kompakt) tutulur.

### 4.2 4 Karakter Kimliği ve Siluet Kuralları

Kamera yukarıdan eğik (~50°–60°) baktığı için karakterler **yalnızca tepe siluetlerinden bile** ayırt edilebilir olmalıdır:

| Karakter | Dosya | Ana Renk | Kafa Aksesuarı | Üstten Siluet İmzası |
| --- | --- | --- | --- | --- |
| **Mavi Geliştirici** | `chr_blue.glb` | `#4285F4` | Büyük kulak üstü stüdyo kulaklık (beyaz ped + mavi yay) | İki yanda geniş yuvarlak kulaklık çıkıntıları |
| **Kırmızı Geliştirici** | `chr_red.glb` | `#EA4335` | Hafif yana/arkaya eğik beyzbol şapkası | Tek yöne uzanan belirgin siperlik çıkıntısı |
| **Sarı Geliştirici** | `chr_yellow.glb` | `#F9AB00` | Çift halkalı yaylı sinyal anteni + parlak küre uç | Tepeden yükselen ince dikey siluet ve parlayan nokta |
| **Yeşil Geliştirici** | `chr_green.glb` | `#34A853` | Kalın çerçeveli büyük yuvarlak gözlük (koyu çerçeve + açık cam parıltısı) | Ön yüzde iki belirgin yuvarlak halka çıkıntısı |

---

## 5. Nesne Dili (Bloklar, Bomba, Güçlendirmeler)

Tüm grid nesneleri `1×1 m` hücre içine temizce oturur, birbirine yapışmaz ve oyun alanı okunurluğunu korur.

### 5.1 Arena Blokları ve Kutular

- **Bug Kutusu (`blk_bug.glb` — Kırılabilir):** `0.94 × 0.90 × 0.94 m` yuvarlatılmış köşeli sıcak mat karton/plastik kutu (`#C99A6B`). Her yan ve üst yüzde koyu (`#3C4043`) veya turuncu vurgulu **piksel böcek simgesi** basılıdır. Kök altında `Body` mesh düğümü zorunludur.
- **Kırılmaz İç Blok (`blk_wall.glb`):** `0.98 × 0.95 × 0.98 m` koyu mat antrasit (`#3C4043`) mekanik klavye tuşu veya mini sunucu kasası formu. Üst kenarında ince açık gri bevel (`#5F6368`) ve minik pasif/emissive durum noktası.
- **Kenar Bloğu (`blk_border.glb`):** `blk_wall` ile aynı dilde, arena çerçevesini netleştiren hafif daha alçak ve kesintisiz kenar modülü.
- **Sudden Death Sunucu Kasası (`blk_server.glb`):** Son 30 saniyede yukarıdan düşerek arenayı daraltan ağır sunucu raf bloğu. Koyu metalik-mat gövde (`#202124`), ön yüzde kırmızı-turuncu uyarı LED şeridi (`#EA4335`).

### 5.2 Commit Bombası (`bmb_commit.glb`)

- **Form:** Çap `~0.70 m` yuvarlak, yumuşak pürüzsüz koyu antrasit (`#282C34`) küre gövde, üstte satin metal fitil yakası ve hafif kıvrımlı açık krem fitil ipi. Gövde üzerinde sade stilize git-branch/düğüm kabartması (hiçbir marka logosu yok).
- **Zorunlu Düğümler:**
  - `Body` (`MeshInstance3D`): `StandardMaterial3D` ve `emission_enabled = true`. Patlamaya yaklaşırken kod bu düğümü ritmik olarak ölçekler (squash/stretch şişme) ve emissive rengini `#FF6D00` → `#EA4335` yönünde artırır.
  - `FuseTip` (`Node3D`): Fitilin en ucunda; `vfx_fuse.tscn` buraya bağlanır.

### 5.3 7 Güçlendirme Simgesi (`pwr_*.glb` & `ico_*.png`)

> **Kesin Kural:** Hiçbir güçlendirmede Google ürün logosu (Cloud, Drive, Firebase, Android vb.) kullanılmaz. Tümü genel geliştirici metaforlarıyla özgün, oyuncakmsı 3D rozet/ikon olarak modellenir.

- **Ortak Sunum:** Her güçlendirme `≤ 0.60 m` küp içine sığar, zemin üzerinde `y = 0.25–0.35 m` yüksekte süzülür ve yavaşça döner. Altında ince yumuşak renkli halka gölge bulunur. Kötü güçlendirme (`pwr_hotfix`) kırmızı uyarı çerçevesiyle diğerlerinden anında ayrılır.

| Anahtar | Ad | Etki | 3D Simge Tasarımı | Vurgu Rengi | HUD İkonu (64×64) |
| --- | --- | --- | --- | --- | --- |
| `pwr_range` | **Range+** | Patlama menzili +1 | Stilize pofuduk bulut + etrafında tek sinyal halkası | `#4285F4` | `ico_range.png` |
| `pwr_batch` | **Batch+** | Aynı anda bomba +1 | Üst üste dizilmiş 3 yuvarlatılmış dosya/katman kartı | `#34A853` | `ico_batch.png` |
| `pwr_cache` | **Cache** | Hareket hızı artışı | Kalın, yuvarlatılmış köşeli parlak şimşek | `#F9AB00` | `ico_cache.png` |
| `pwr_push` | **Push** | Bombayı tekmeleyip kaydırma | Yukarı bakan kalın 3D ok + alt hız çizgileri | `#4285F4` | `ico_push.png` |
| `pwr_firewall` | **Firewall** | 1 patlamayı emen kalkan | Yuvarlatılmış beşgen koruyucu kalkan | `#34A853` | `ico_firewall.png` |
| `pwr_deploy` | **Deploy** | Uzaktan patlatma (süreli) | Oyuncakmsı tombul roket | `#FF6D00` | `ico_deploy.png` |
| `pwr_hotfix` | **Hotfix (Kötü)** | 10 sn ters kontroller | Kırmızı yama / bant + küçük ünlem/çarpı işareti | `#EA4335` | `ico_hotfix.png` |

---

## 6. Efekt (VFX) Dili

Efektler "bol efektli, tatmin edici ama okunaklı" olmalıdır. Tüm VFX sahneleri `ASSET_SPEC.md` §6 arayüzünü (`play(ctx)` / `stop()`) uygular, efekt başına **≤ 200 parçacık** ve **≤ 256 px** atlas kullanır.

### 6.1 Efekt Kataloğu

| Sahne | Tür | Görsel Dil & Compatibility Uygulaması |
| --- | --- | --- |
| `vfx_fuse.tscn` | Sürekli | `FuseTip` ucunda küçük altın-turuncu kıvılcım parçacıkları (`#FFCA28` → `#FF6D00`) + küçük additive billboard nokta parlaması. |
| `vfx_explosion.tscn` | Tek seferlik | `+` şeklinde `cells` boyunca uzanan stilize ateş çizgileri (emissive şerit/silindir), merkezde 0.12 sn additive billboard ışık parlaması (isteğe bağlı 1 gölgesiz `OmniLight3D`), üstte büyüyüp dağılan pofuduk stilize duman küreleri. |
| `vfx_crate_break.tscn` | Tek seferlik | 8–12 adet dönen küçük kutu parçası (`#C99A6B`) + dışa doğru zıplayıp kaybolan 10–16 adet renkli **piksel böcek** kare parçacığı. |
| `vfx_powerup_spawn.tscn` | Tek seferlik | Hücre merkezinden yükselen kısa additive ışık halkası + 8–12 küçük yıldız kıvılcımı. |
| `vfx_eliminate.tscn` | Tek seferlik | Elenen oyuncunun renginde (`ctx.color`) yarı saydam stilize **"ghost" (hayalet)** silueti; hafif sallanarak yukarı süzülür, küçük yıldızlarla solarak kaybolur. |
| `vfx_shield.tscn` | Sürekli | Oyuncuyu saran yarı saydam altıgen/küre kalkan (`#4285F4`), kenarlarda Fresnel benzeri parlak rim (Compatibility uyumlu basit `Spatial` shader veya çift katmanlı alpha mesh). |
| `vfx_server_drop.tscn` | Tek seferlik | Sudden death sunucu kasası yere çarpınca tabandan halka şeklinde yayılan mat toz bulutu parçacıkları. |
| `vfx_confetti.tscn` | Tek seferlik | Tur sonunda 4 GDG renginde (`#4285F4`, `#EA4335`, `#F9AB00`, `#34A853`) dönerek süzülen dikdörtgen kağıt konfetiler. |

### 6.2 "Az Efekt" (`reduced: true`) Modu Kuralları

Erişilebilirlik ve fotosensitivite güvenliği için ayarlardan açılan "Az efekt" modu `ctx.reduced = true` bilgisini VFX sahnelerine iletir:

| Özellik | Normal Mod (`reduced: false`) | Az Efekt Modu (`reduced: true`) |
| --- | --- | --- |
| Kamera sarsıntısı (kod tarafı) | Açık (patlama şiddetine göre) | **Tamamen kapalı** |
| Parlak patlama flaşı (additive billboard & `OmniLight3D`) | Açık | **Tamamen kapalı** |
| Bomba patlama öncesi hızlı yanıp sönme | Hızlı emissive nabız | **Kapalı** (yerine sabit yumuşak renk/ölçek artışı) |
| Parçacık sayısı (duman, kıvılcım, böcek, konfeti) | %100 (≤ 200) | **≤ %40** |
| Ateş çizgisi ve duman | Tam hareketli + parlama | Sadece net, sabit opaklıklı ateş şekli + hafif duman (oynanış okunurluğu korunur) |
| Elenme ghost & kalkan | Tam animasyon | Yavaş, yumuşak opaklık geçişi (ani parlama yok) |

---

## 7. UI ve Vitrin Dili

Oyun içi arayüz (`ui_theme.tres`) ve vitrin sitesi (`site/`), Talha'nın sitesiyle (`talha-index.html`) aynı görsel aileyi paylaşır.

### 7.1 Tipografi

Tüm fontlar dış bağımlılık olmadan yerel olarak (`assets/fonts/`) tutulur:

| Rol | Font | Ağırlık | Kullanım |
| --- | --- | --- | --- |
| Retro Vurgu / Başlık | `"Press Start 2P"` | 400 | `PRESS START ▮`, tur sayacı, "KO!", "TUR KAZANANI", HUD skor rakamları |
| Ana Başlık & Gövde | `Roboto` | 400, 500, 700 | Menü başlıkları, buton metinleri, kontrol ipuçları, vitrin kartları ve açıklamalar |

### 7.2 Bileşen ve Buton Stili

- **Köşe Yuvarlaklığı:** Kartlar ve paneller `12px` (`--radius`), filtre çipleri `20px`, ana aksiyon butonları `26px` (pill), footer/yardımcı butonlar `999px` (tam pill).
- **Ana Buton (`.btn-primary` / Godot Primary Button):** Arka plan `#4285F4`, metin `#FFFFFF` (`Roboto 700`), yumuşak mavi gölge `0 2px 10px rgba(66,133,244,0.40)`. Hover'da hafif yukarı kalkış (`-2px`) veya parlama; focus'ta `#F9AB00` (`3px`) erişilebilir odak halkası.
- **İkincil / Seçenek Butonu:** Beyaz (`#FFFFFF`) veya koyu panelde `#2E3342`, `2px` `#DADCE0` kenarlık; aktif durumda `#4285F4` dolgu.
- **Oyun Kartı (Vitrin):** Beyaz kart, üstte `5px` aksiyon/oyun vurgu şeridi (`--accent`), `12px` köşe, yumuşak gölge (`0 2px 8px rgba(0,0,0,0.12)`).

### 7.3 Oyun İçi HUD Düzeni

- **Minimal ve Çerçeve Dışı:** 13×11 arena ortada tamamen açık kalır; HUD yalnızca üst köşelerde ve ince üst şeritte yer alır.
- **Üst Orta:** Kalan tur süresi (`Press Start 2P`, son 30 sn sudden death'te `#EA4335` vurgu — Az efekt'te yanıp sönmeden sabit kırmızı) ve tur numarası.
- **4 Köşe / Üst Şerit Oyuncu Rozetleri:**
  - Oyuncu renginde üst şerit (`4px`) + kafa aksesuarı siluet ikonu (renk körlüğü için).
  - Galibiyet yıldızları (3 yıldıza kadar: dolu `#F9AB00`, boş `#DADCE0`).
  - Aktif güçlendirme ikonları (`64×64` PNG, `ico_<ad>.png`, keskin `Lossless` import).
  - Elenen oyuncu rozeti `%40` opaklığa düşer ve grileşir.
- **Menü & "Başlamak İçin Tıkla" Ekranı:** Yarı saydam koyu cam (`rgba(32, 33, 36, 0.84)`) üzerinde beyaz/açık kart (`#FFFFFF`, `12px` köşe), üstte 4 renkli GDG şeridi, `PRESS START ▮` ibaresi ve net `Oyna` pill butonu.
- **Oyun Sayfası Üst Çubuğu (`/games/bug-bash-arena/`):** Talha'nın sitesiyle uyumlu sade `Geri` ve `Tam ekran` pill butonları. Mobilde oyun canvas'ı yerine okunaklı *"Klavye veya gamepad gerekir"* bilgi kartı gösterilir.
- **Reduced Motion:** Vitrin CSS'inde `@media (prefers-reduced-motion: reduce)` ile tüm sürüklenme, yanıp sönme ve hover sıçramaları kapatılır; oyun içi `Az efekt` ayarıyla paralel çalışır.
