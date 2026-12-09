# Plan v2.0 — Görsel Cila, Modüler Oyun Modları ve Stüdyo Ses Mimarisi

**Oyun:** Merge Conflict (`games/bug-bash-arena`)  
**Tarih:** 2026-12-09  
**Durum:** Tasarım & Onay Aşaması (uygulamaya geçilmedi)  
**Mevcut Boyut Bütçesi:** `.pck` = **4,5 MiB** / 15 MiB sınır (**~10,5 MiB boş alan** — WebGL2 60 FPS ve Cloudflare 25 MiB dosya sınırı korunarak zenginleştirme için yeterli).

---

## 1. Kritik Simülasyon Bug Düzeltmeleri

Kaynak: `games/bug-bash-arena/scripts/sim/game_state.gd`

### 1.1 Kutunun Arkasında Patlamadan Can Kaybetme
- **Kök Neden:**
  1. `_blast_cells()` patlama ışınını `Tile.CRATE` üzerinde durduruyor ancak kırılan kutunun kendi hücresini de `cells` listesine ekliyor.
  2. `_detonate()` aynı tick içinde hem kutuyu `Tile.EMPTY` yapıp çarpışmayı anında kaldırıyor, hem de o hücreye `FIRE_TIME` (`0.5 sn`) boyunca ölümcül `_fire` yazıyor. Oyuncu kutuya yaslanmışsa anında boşalan hücreye adım atıp görünmez/sönen ateşte ölüyor.
  3. Birinci bomba kutuyu kırıp `Tile.EMPTY` yaptıktan `0.06 sn` (`CHAIN_DELAY`) sonra zincirleme ikinci bir bomba patlarsa, ikinci patlama artık boşalan kutu hücresinden **delip geçerek** arkasındaki oyuncuyu vuruyor.
- **Çözüm:**
  - Kırılan kutu patlamayı **emer**: kutu hücresine ölümcül `_fire` yazılmaz (yalnızca `crate_destroyed` VFX ve ses oynar).
  - Kutu hücresi kısa bir kırılma koruma penceresi (örn. `CRATE_SHIELD_WINDOW = 0.12 sn`, `CHAIN_DELAY`'den büyük) boyunca ikincil/zincir patlama ışınlarını bloke etmeye devam eder; böylece aynı patlama dalgasındaki ikinci bomba kutunun arkasındaki oyuncuya ulaşamaz.
  - Birim testleri (`tests/test_game_state_rules.gd`): tek bomba + kutu arkası yaslanma senaryosu ve zincirleme çift bomba + kutu arkası koruma senaryosu eklenir.

### 1.2 Patlamanın İçinde Bazen Etkilenmeme
- **Kök Neden:**
  1. `_check_fire_deaths()` yalnızca oyuncunun tam merkez hücresine (`roundi(pos)`) bakıyor. `PLAYER_HALF = 0.4` olduğundan karakterin gövdesinin neredeyse yarısı ateş hücresindeyken merkezi `0.01` yanda kalırsa hasar almıyor.
  2. `firewall` kalkanı patlamayı emip `SHIELD_GRACE = 0.6 sn` verdiğinde kırılma geri bildirimi hızlı aksiyonda yeterince belirgin değil.
- **Çözüm:**
  - Ateş temas kontrolünü görselle tutarlı, adil bir iç çarpışma kutusuyla (`FIRE_HIT_HALF = 0.26` hücre) yapmak (ne haksız köşe teması ne de alevin içinde hayatta kalma).
  - Firewall emilimi (`shield_consumed`) için belirgin kırılma halkası + kısa karakter parıltısı + belirgin ses katmanı eklemek.

---

## 2. Karakter Konseptleri ve 3D Yenileme

Hedef: Mevcut sade primitive/dokusuz modellerin (`assets/_src/build_characters.py`, toplam 436 KB) yerine yüksek karakterli, silüeti güçlü, stilize oyuncak-diorama kalitesinde 4 maskot.

### 2.1 Karakter Tasarım Brifleri
| Slot / Dosya | Karakter | Renk Paleti | Tasarım ve Animasyon Detayları |
| --- | --- | --- | --- |
| P1 (`chr_blue.glb`) | **Dash (Flutter Kuşu)** | `#42A5F5`, `#1A56C4`, `#FFF`, `#80D8FF` | Sevimli, anatomik olarak oturmuş yuvarlak gövde, katmanlı kanatlar, belirgin 3'lü tepe tüyü, ifadeli parlak gözler, sıcak turuncu-sarı gaga ve ayaklar, kısa kuyruk. Yürürken kanat çırpma ve zıplamalı ritim. |
| P2 (`chr_green.glb`) | **Android (Bugdroid)** | `#3DDC84`, `#1E7A37`, `#FFFFFF` | Kusursuz kubbe kafa, doğru açılı antenler, temiz gövde/boyun ayrımı, yuvarlatılmış eklemli kol-bacaklar, parlak derinlikli gözler, hafif satin-plastik malzeme ayrımı. |
| P3 (`chr_red.glb`) | **Firebase Alev Robotu** | `#EA4335`, `#FF6D00`, `#FFCA28`, `#282C34` | Baş/taç kısmında stilize çok katmanlı Firebase alevi (sarı-turuncu-kırmızı emissive çekirdek), zırh plakalı ve kor kanallı gövde, sıcak parıltılı vizör gözler. |
| P4 (`chr_yellow.glb`) | **Google Meet Kamera Karakteri** | `#F9AB00`, `#FFD14D`, `#202124` + 4 renk vurgu | Omuzda veya kafa üstü gimbal'da ikonik 4 renkli çerçeveli Meet kamera gövdesi ve derin cam lens, yanıp sönen kırmızı `REC` LED'i, sevimli ekran-vizör yüz. |

### 2.2 İki Aşamalı Üretim Hattı
1. **Aşama A — Konsept Tasarım (Google Görsel Üretme Aracı):**
   - Her karakter için 3/4 açı + ön/yan turnaround konsept görselleri üretilir ve `games/bug-bash-arena/assets/concepts/v2/` altına kaydedilir.
   - **Onay Kapısı:** Kullanıcı konseptleri onayladıktan/revize ettikten sonra Blender aşamasına geçilir.
2. **Aşama B — Yüksek Kaliteli Blender Modelleme & Animasyon:**
   - Üçgen bütçesi: WebGL2 60 FPS korunarak karakter başına **~4.500–6.000 üçgen** (mevcut ~2.000–3.000'den artış).
   - Malzeme & Doku: Baked AO + stilize 512×512 PNG/WebP albedo/roughness dokuları (detaylı gözler, dikiş/panel çizgileri, renk geçişleri).
   - Rig & Klipler: `Head, Body, ArmL, ArmR, LegL, LegR, BombHand` sözleşmesi korunur; `idle`, `walk`, `place`, `eliminated`, `win` klipleri çok daha akıcı squash-and-stretch ve ikincil hareketlerle (kanat/alev/kamera gimbal) yenilenir.
   - Otomatik lineup render doğrulaması (`verify_lineup.gd`) ile tüm 4 karakter yan yana kontrol edilir.

---

## 3. Arena Görsel Cilası ve Yeni Temalar

Mevcut [build_arenas.py](file:///Volumes/KIOXIA/Projects/gdg-games/games/bug-bash-arena/assets/_src/build_arenas.py) (2 arena, 0 doku) yerine yüksek kaliteli masaüstü diorama standartlarına çıkılır.

### 3.1 Mevcut Arenaların Cilalanması
- **Hackathon Masası (`arn_hackathon`):**
  - Zemin karolarına hafif dokulu yüzey ve kenar pahları; çevre dekorunda kod ekranlı açık laptoplar, buharlı kahve kupaları, GDG sticker'lı defterler, çalışma lambası, klavye/fare ve kablo detayları.
- **Kampüs Lab (`arn_lab`):**
  - Yanıp sönen sunucu rafları, animasyonlu kod monitörleri, dönen soğutma fanları, parlak neon zemin şeritleri ve derin gece laboratuvar atmosferi.

### 3.2 Yeni Temalı Arenalar
- **Yılbaşı / Kış Harikalar Diyarı (`arn_winter`):**
  - Kar kaplı sıcak ahşap & buz dokulu karolar, **hediye paketi** görünümlü tema-uyumlu kırılabilir kutular, kenarlarda ışıklı çam ağaçları, kar tanesi parçacıkları, sıcak sarı yılbaşı ışık zincirleri.
- **Sunucu Çekirdeği / Magma (`arn_core`):**
  - Kızıl ısı kanallı metal ızgara zemin, aşırı ısınmış sunucu kuleleri, yükselen kor/kıvılcım parçacıkları, endüstriyel uyarı şeritleri.
- *(Opsiyonel 5. Arena)* **Bulut Terası (`arn_cloud`):** Açık gökyüzü, yüzen platform hissi, bulut parçacıkları ve ferah gündüz paleti.

### 3.3 Tema-Uyumlu Prop Sistemi
Arenalar kendi kırılabilir kutu / duvar / düşen obje görsel varyantlarını tanımlayabilecek (ör. `arn_winter` → hediye kutusu & hediye-bomba; `arn_core` → aşırı ısınmış kasa & meteor-bomba). Mantık (`GameState`) bundan tamamen bağımsız kalır.

---

## 4. Kombinlenebilir Modüler Oyun Modları (Mutators)

**Temel Mimari İlke:** Harita = **Görsel Tema**, Mekanikler = **Bağımsız Açılıp Kapatılabilir Modifikatörler**.  
Lobi sahibi (Yerel kurulum, LAN ve Online oda) haritayı ve istediği modifikatör kombinasyonunu serbestçe seçer (ör. *Yılbaşı Haritası + Elektrik Kesintisi + DDoS Fırtınası*).

### 4.1 Çekirdek Kombinlenebilir Modlar

#### 1) Elektrik Kesintisi *(Kısıtlı Görüş & Akustik Gerilim Modu)*
- **Görüş Mekaniği:**
  - Tüm arena karanlığa gömülür; yalnızca canlı karakterin etrafında **~2.8–3.2 hücre yarıçaplı yumuşak fener ışığı** (WebGL2 dostu ekran/zemin shader maskesi) görünür.
  - Patlama anları, yanan bomba fitilleri ve güçlendirme parıltıları kısa süreliğine lokal ışık halesi oluşturur.
  - **Çoklu Ekran (Online / LAN):** Her oyuncu yalnızca **kendi karakterinin** fenerini görür — gerçek bilinmezlik ve korku/gerilim deneyimi!
  - **Tek Ekran (Yerel Çok Oyunculu):** Aynı cihazda oynanırken her canlı oyuncunun etrafında ayrı fener halkası açılır.
- **Mesafe ve Kutu Engeline Duyarlı Akustik Ses Sistemi (Yeni Özellik):**
  - `Elektrik Kesintisi` aktifken (özellikle çoklu ekran / tek yerel oyuncu perspektifinde) sesler **dinleyici konumuna göre** dinamik olarak işlenir:
    - **Mesafe zayıflaması:** Dinleyiciden uzak patlamalar, bomba koyma ve kutu kırılma sesleri belirgin biçimde kısılır (çok uzaktakiler neredeyse duyulmaz).
    - **Fiziksel Engel / Kutu Occlusion (Ses Yalıtımı):** Dinleyici ile ses kaynağı arasındaki grid hattı (Bresenham raycast) taranır; aradaki her `WALL` / `CRATE` / `SERVER` hücresi ek dB kaybı ve düşük-geçişli (boğuk) filtre uygular.
    - Maç ilerleyip **kutular kırıldıkça koridorlar açılır**, ses fiziksel olarak daha uzağa ve daha net ulaşmaya başlar!

#### 2) Bellek Sızıntısı *(Altı Kırmızı Yanıp Sönen & Kaybolan Kareler)*
- **Mekanik:**
  - Maç boyunca deterministik aralıklarla (ör. her 6–7 sn'de bir, `GameState.rng` ile) rastgele `3–5` boş kare seçilir (oyuncu doğma güvenliği ve tamamen kapanmazlık kuralıyla).
  - **Uyarı Fazı (1.8 sn):** Seçilen karelerin altı **kırmızı yanıp söner** ve hafif uyarı sesi verir.
  - **Sızıntı / Boşluk Fazı (2.8 sn):** Kareler geçici olarak kaybolur (`Tile.VOID` / aktif çukur). Üzerinde kalan veya yürüyerek giren oyuncu düşerek elenir (Firewall bunu emmez); üzerindeki bomba düşüp yok olur.
  - **Kurtarma Fazı:** Süre bitince kare tekrar yerine gelir.
- **Tema Uyumlu Görsel:** `arn_core`'da altından lav görünür, `arn_winter`'da kırılan ince buz ve soğuk su, `arn_hackathon`/`arn_lab`'da karanlık boşluk ve kırmızı glitch çerçevesi.
- **Bot Uyumu:** `BotBrain` hem kırmızı uyarı veren hem de açık olan kareleri `danger_map()` üzerinden okuyup güvenli rotaya kaçar.

#### 3) DDoS Fırtınası *(Sudden Death Öncesi Rastgele Bomba Yağmuru)*
- **Mekanik:**
  - Başlangıçtaki kırılabilir kutuların belirli bir oranı (ör. **%55'i**) kırıldığında (ve Sudden Death henüz başlamamışken) devreye girer.
  - Periyodik dalgalar halinde (ör. her 5–6 sn'de bir) rastgele `2–4` boş kare seçilir.
  - Önce hedef karelerde **0.9 sn'lik düşüş uyarı halkası** görünür, ardından haritanın temasına uygun görselle (Yılbaşı'nda hediye-bomba, Magma'da kor meteor, Hackathon'da uçan paket) gökten aktif fitilli bombalar iner ve normal zincirleme kurallarıyla patlar!
  - Sudden Death başladığında (veya ayarlandıysa birlikte) tempo doruğa çıkar.

### 4.2 Opsiyonel Ek Modifikatörler
- **Sudden Death (Duvar Daralması):** Açık / Hızlı / Kapalı.
- **Overclock (Hızlı Başlangıç):** Tüm oyuncular ekstra hız + 2 menzil + 2 bomba kapasitesiyle başlar.
- **Kaos Kutuları (Loot Fiesta):** Güçlendirme düşme şansı `%45 → %80`, aksiyon perkleri ağırlıklı.

### 4.3 Veri & Ağ Sözleşmesi
- `MatchConfig` içine `modifiers: Dictionary` (veya bitmask) eklenir:
  ```gdscript
  var modifiers: Dictionary = {
      "blackout": false,        # Elektrik Kesintisi
      "memory_leak": false,     # Bellek Sızıntısı
      "ddos_storm": false,      # DDoS Fırtınası
      "sudden_death": true,     # Duvar Daralması
      "overclock": false,       # Hızlı Başlangıç
      "loot_fiesta": false,     # Kaos Kutuları
  }
  ```
- Sunucu (`server/src/lobby_state.ts`, `limits.ts`) ve istemci (`scripts/net/protocol.gd`, `online_room.gd`, `menu.gd`) üzerinden `LobbyConfig`, `SettingsPatch` ve `StartMatchPayload` ile taşınır.
- Tüm rastgelelik `GameState.rng` üzerinden aktığı için Online/LAN lockstep determinizmi **%100 korunur**.

---

## 5. Stüdyo Kalitesinde Müzik & Dinamik Ses Mimarisi (Seçenek 1 + 3)

### 5.1 Üretim Hattı — SoundFont (SF2) + Çok Kanallı Mastering
Mevcut saf osilatör sentezinin (`generate_audio.py`) jenerik tınısı terk edilir:
- **Enstrüman Kaynağı:** Açık lisanslı (CC0 / MIT) yüksek kaliteli SoundFont (`.sf2`) enstrüman bankaları (sıcak Rhodes/elektrik piyano, slap/synth bas, crisp davul kitleri, brass, yılbaşı glockenspiel & çanları, gerilim yaylıları & sub-bass).
- **Render & Miksaj:**
  1. Her enstrüman kanalı (Davul, Bas, Akor/Pad, Melodi, Atmosfer/Gerilim) ayrı MIDI kanalından **FluidSynth** ile 44.1 kHz WAV olarak render edilir.
  2. Python/FFmpeg mastering betiğiyle kanal bazlı **EQ, sidechain compression (basın kick altında nefes alması), stereo genişletme, stüdyo reverb, peak limiter ve -14 LUFS mastering** uygulanır.
  3. Tam ölçü sınırında kesintisiz (seamless) loop OGG Vorbis (96–112 kbps) olarak dışa aktarılır.

### 5.2 Parça Listesi ve Dinamik Katmanlama (`AudioStreamSynchronized`)
| Parça / Tema | Kullanım | Dinamik Katmanlar |
| --- | --- | --- |
| `mus_menu` | Ana Menü & Lobi | Sıcak lo-fi funk / Rhodes + hafif perküsyon |
| `mus_arena_day` | Hackathon / Standart Arena | Temel groove + **Gerilim katmanı** (DDoS Fırtınası / son 2 kişi) |
| `mus_arena_winter` | Yılbaşı / Kış Arenası | Neşeli kış groove'u, çan/glockenspiel + **Gerilim katmanı** |
| `mus_blackout` | Elektrik Kesintisi Modu | Karanlık nabızlı sub-bass, gergin minimal arpej + **Kalp atışı/gerilim katmanı** |
| `mus_sudden_death` | Sudden Death | Yüksek tempolu final müziği |

- **SFX İyileştirmeleri:** Patlama, kutu kırılma, elektrik kesintisi açılış şalter sesi, bellek sızıntısı uyarı & düşme sesi, DDoS bomba düşüş ıslığı gibi yeni efektler de katmanlı ve stüdyo miksajlı üretilir.
- **Boyut Hedefi:** Toplam ses/müzik boyutu ~2,8–3,5 MiB (mevcut 1,13 MiB → `.pck` toplamı ~9–11 MiB civarında, 15 MiB sınırının rahatça altında).

---

## 6. Gelecek Vizyonu: Prosedürel Macera / Keşif Modu (Zemin Hazırlığı)

Bu sürümde (v2.0) doğrudan kodlanmayacak, ancak mimariyi buna uyumlu kurarak sonraki sürüm (v3.0) için sağlam temel atacağız:

- **Konsept:** Sabit 13×11 arena yerine **daha büyük prosedürel harita**, oyuncuyu yakından takip eden dinamik kamera, `Elektrik Kesintisi` fener görüşü ve akustik occlusion sistemiyle arkadaşlarınla temaya uygun keşif / hayatta kalma / görev odaklı oyun modu.
- **v2.0'da Atılacak Zemin Adımları:**
  1. **Fener / Fog-of-War Shader'ı:** Sabit arena koordinatlarına değil, dünya koordinatındaki dinamik ışık kaynakları dizisine bağlı çalışacak (büyük haritada ve hareketli kamerada doğrudan yeniden kullanılabilir).
  2. **Akustik Occlusion & Mesafe Sistemi:** Sabit 13×11 yerine `GameState.W / H` üzerinden çalışacak.
  3. **Modüler Arena Prop & Karo Setleri:** Yeni Blender karakter ve harita varlıkları (Yılbaşı, Lab, Magma) ileride prosedürel oda/koridor birleştirmeye uygun temiz pivot ve birim ölçekle (`1.0 m = 1 hücre`) üretilecek.

---

## 7. Aşamalı Uygulama Yol Haritası ve Onay Kapıları

Her faz kendi içinde test edilip doğrulanacak; görsel aşamalarda senin onayın alınarak ilerlenecek:

| Faz | Kapsam | Çıktı & Doğrulama |
| --- | --- | --- |
| **Faz 0** | **Bug Düzeltmeleri** | Kutu arkası patlama emilimi + zincir koruma + `FIRE_HIT_HALF` + Firewall VFX + GUT birim testleri. |
| **Faz 1** | **Karakter Konseptleri** | Google görsel üretme aracıyla 4 karakterin (Dash, Android, Firebase, Meet) konsept sayfaları → **Kullanıcı Onayı**. |
| **Faz 2** | **3D Karakter Modelleme** | Blender yüksek kalite modeller, dokular, animasyonlar (`chr_*.glb`) + lineup render doğrulaması. |
| **Faz 3** | **Arena Cilası & Yeni Haritalar** | `arn_hackathon` & `arn_lab` cilası + `arn_winter` (Yılbaşı) & `arn_core` (Magma) + tema kutu/prop sistemi. |
| **Faz 4** | **Modüler Mekanikler & Lobi** | `Elektrik Kesintisi` (fener + akustik occlusion), `Bellek Sızıntısı`, `DDoS Fırtınası`, opsiyonel modifikatörler + Yerel/LAN/Online Lobi UI + `BotBrain` + testler. |
| **Faz 5** | **Stüdyo Müzik & Dinamik Ses** | SoundFont + FluidSynth mastering pipeline + tema müzikleri + dinamik gerilim katmanları + yeni mod SFX'leri. |
| **Faz 6** | **Final Cila & Doğrulama** | Web export, `tools/check_size.py`, 60 FPS WebGL2 performans ölçümü, online E2E ve görsel kabul kontrolü. |
