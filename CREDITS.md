# Krediler

Bu repodaki dış içerikler ve lisansları. Tüm ses dosyaları **CC0 1.0 Evrensel (Kamu Malı)** lisanslıdır: ticari ve kişisel projelerde serbestçe kullanılabilir, kredi zorunlu değildir. Aşağıdaki kredi yine de teşekkür amacıyla verilmiştir.

Ses dosyaları `games/bug-bash-arena/assets/audio/` altındadır ve OGG Vorbis formatındadır. Dosyaların anahtar eşleştirmesi için [docs/AUDIO.md](docs/AUDIO.md) dosyasına bakın.

## Ses efektleri (`sfx_*`) ve müzik (`mus_*`)

Tüm oyun ses efektleri (22 adet `sfx_*.ogg`) ve kesintisiz döngü müzik parçaları (3 adet `mus_*.ogg`), bu proje için özgün olarak Python (`numpy` + `scipy` + `ffmpeg`) ile sentezlenmiş ve **CC0 1.0 Evrensel (Kamu Malı)** lisansıyla yayımlanmıştır.

- **Üretim betiği (yeniden üretilebilir):** `games/bug-bash-arena/assets/_src/audio/generate_audio.py`
- **Yazar:** Gemini Ses (GDG Games topluluk projesi, v1.1 ses yenileme — T-55)
- **Lisans:** CC0 1.0 Universal (https://creativecommons.org/publicdomain/zero/1.0/)
- **Format ve bütçe:** 44,1 kHz stereo OGG Vorbis; toplam SFX 294,5 KB, toplam müzik 826,3 KB (≤ 1,5 MB), genel toplam 1,09 MB (≤ 4 MB).

Dosya bazlı süre, boyut, kaynak fonksiyon ve olay eşleştirmesi için [docs/AUDIO.md](docs/AUDIO.md) dosyasına bakın.

## Fontlar

| Font | Yazar / kaynak | Lisans | Yollar | Lisans dosyası |
| --- | --- | --- | --- | --- |
| Press Start 2P | CodeMan38 · https://fonts.google.com/specimen/Press+Start+2P | SIL Open Font License 1.1 | `site/assets/fonts/press-start-2p-latin-400.woff2`, `site/assets/fonts/press-start-2p-latin-ext-400.woff2`; `games/bug-bash-arena/assets/ui/fonts/PressStart2P-Regular.ttf` | `site/assets/fonts/LICENSE-PressStart2P-OFL.txt`, `games/bug-bash-arena/assets/ui/fonts/LICENSE-PressStart2P-OFL.txt` |
| Roboto | Google · https://fonts.google.com/specimen/Roboto | Apache License 2.0 (lisans dosyasında) | `site/assets/fonts/roboto-latin-{400,500,700}.woff2`, `site/assets/fonts/roboto-latin-ext-{400,500,700}.woff2`; `games/bug-bash-arena/assets/ui/fonts/Roboto-Regular.ttf`, `Roboto-Bold.ttf` | `site/assets/fonts/LICENSE-Roboto.txt`, `games/bug-bash-arena/assets/ui/fonts/LICENSE-Roboto.txt` |

- Her iki font klasöründe de lisans dosyaları yer alır ve içerikleri aynıdır.
- Roboto için kartta "Apache 2.0 / OFL" yazıyordu; ilgili dosyada lisans Apache 2.0'dır, bu yüzden tabloda o şekilde yazıldı.
- `site/assets/fonts/` web sitesi için woff2 alt kümeleridir; `games/bug-bash-arena/assets/ui/fonts/` oyunun TTF dosyalarıdır.

## Oyun motoru

| Bileşen | Sürüm | Lisans | Kaynak ve resmi bildirim | Lisans metni |
| --- | --- | --- | --- | --- |
| Godot Engine | 4.7.2 (stable) | MIT | https://godotengine.org/ · üçüncü taraf bileşen bildirimleri: https://godotengine.org/license | `games/bug-bash-arena/LICENSE_GODOT.txt` (Godot'nun MIT metni) |

Oyun, Godot ile dışa aktarılmıştır; Godot'nun MIT metni `games/bug-bash-arena/LICENSE_GODOT.txt` dosyasında oyunla birlikte bulunur ve oyunun "Hakkında" ekranında gösterilmesi planlanmıştır (Sonnet'in işi; henüz eklenmedi).

## Test araçları

| Bileşen | Lisans | Yol | Not |
| --- | --- | --- | --- |
| GUT (Godot Unit Test) | MIT (Copyright (c) 2018 Tom "Butch" Wesley) | `games/bug-bash-arena/addons/gut/LICENSE.md` | Lisans dosyası mevcut. |

GUT'un `addons/gut/fonts/` klasöründeki fontlar:

| Font | Lisans dosyası | Durum |
| --- | --- | --- |
| Anonymous Pro | `addons/gut/fonts/OFL.txt` | SIL OFL metni ve Anonymous Pro telif satırı (Mark Simonson) mevcut. |
| Courier Prime | `addons/gut/fonts/OFL-CourierPrime.txt` | SIL OFL 1.1 (google/fonts kaynağından, telif satırıyla). |
| Lobster Two | `addons/gut/fonts/OFL-LobsterTwo.txt` | SIL OFL 1.1 (google/fonts kaynağından, telif satırıyla). |

## Görseller ve modeller

Oyunun görselleri ve 3B modelleri (`games/bug-bash-arena/assets/` altındaki UI, ikon, model, arena, VFX ve doku dosyaları) Neon (Antigravity) tarafından bu proje için özgün olarak üretildi. Repo lisansı MIT'tir ve bu varlıklar aynı lisans altında dağıtılır. **İstisna:** Google maskotu temalı modeller ve GDG emojileri aşağıdaki "Google maskotları ve GDG emojileri" bölümünde ayrıca belgelenmiştir.

- Konsept ve moodboard görselleri (`games/bug-bash-arena/assets/concepts/`, `games/bug-bash-arena/assets/style/`) **yapay zekâ ile üretilmiştir**.
- Site görselleri (`site/assets/img/`): `og-image.png`, `favicon-32.png`, `favicon.svg`, `hero-grid.svg` proje içindir. `gdg-logo.png` ise **istisnadır** (bkz. Açık noktalar).

## Google maskotları ve GDG emojileri (v1.1, T-50 / T-52)

GDG on Campus topluluk projesi olarak Google maskotları kullanıldı (proje sahibinin beyanı; resmi Google ürünü değildir).

| Varlık | Kaynak / Lisans | Atıf |
| --- | --- | --- |
| `games/bug-bash-arena/assets/models/chr_green.glb` — Android robotu (değiştirilmiş) | Google, CC BY 3.0; model proje tarafından `assets/_src/build_characters.py` ile yeniden üretildi | The Android robot is reproduced or modified from work created and shared by Google and used according to terms described in the Creative Commons 3.0 Attribution License. |
| `games/bug-bash-arena/assets/models/chr_blue.glb` — Dash'ten esinlenen mavi kuş | Proje tarafından `assets/_src/build_characters.py` ile özgün olarak modellendi; Dash'ten esinlenmiştir. Model dosyası MIT; Dash markası Google'a aittir. Kullanım: proje sahibi GDG on Campus kapsamında kullanım hakkını bildirdi (2026-12-03) | Flutter ve Dash, Google LLC'nin markalarıdır. Bu proje Google tarafından onaylanmamıştır. |
| `games/bug-bash-arena/assets/models/chr_red.glb`, `chr_yellow.glb` — GDG `<` ve `>` maskotları | Proje tarafından `assets/_src/build_characters.py` ile özgün olarak modellendi. Model dosyaları MIT; GDG adı ve `<` `>` işareti marka olarak Google'a aittir. Kullanım: proje sahibi GDG on Campus kapsamında kullanım hakkını bildirdi (2026-12-03) | GDG adı ve logosu Google'a aittir; topluluk kullanımı. |
| `games/bug-bash-arena/assets/ui/emoji/android_wave.png` — Android Selam | Android robotu temalı; üretici `assets/_src/generate_emoji.py` (T-52). Yukarıdaki CC BY 3.0 atfı geçerlidir | Aynı Android atfı. |
| `games/bug-bash-arena/assets/ui/emoji/dash_happy.png` — Dash Mutlu | Dash temalı; üretici `assets/_src/generate_emoji.py` (T-52). Yukarıdaki Dash notu geçerlidir | Flutter ve Dash, Google LLC'nin markalarıdır. |
| `gdg_heart.png`, `gdg_brackets.png` — GDG emojileri | GDG işaretleri; üretici `assets/_src/generate_emoji.py` (T-52) | GDG adı ve logosu Google'a aittir; topluluk kullanımı. |
| `games/bug-bash-arena/thumb.webp`, `assets/ui/thumb.webp`, `assets/ui/cover_1920.webp`, `site/assets/img/og-image.png` — Sinematik vitrin kapağı (T-62 / T-62b) | Oyunun kendi 3B modelleriyle (`chr_blue.glb` Dash, `chr_green.glb` Android, `chr_red.glb`, `chr_yellow.glb`, `bmb_commit.glb`, `arn_lab.tscn`) ve GDG emojileriyle (`thinking.png`, `fire.png`) Godot 4 Compatibility render'ı; kaynak: `assets/_src/cover_source_1920.png`, `render_cover.gd`, `compose_cover.py`. Yukarıdaki Android (CC BY 3.0) ve Dash / GDG atıfları geçerlidir | Flutter/Dash ve Android atıfları yukarıdaki satırlarla aynıdır. |
| `games/bug-bash-arena/assets/ui/badge_p1_blue.png`, `badge_p4_green.png` — 2B oyuncu/bot portre rozetleri (T-64) | Dash (mavi kuş) ve Android robotu temalı 192×192 (2x) 2B illüstrasyonlar; üretici `assets/_src/generate_ui_assets.py`. Yukarıdaki Android (CC BY 3.0) ve Dash atıfları geçerlidir | Flutter/Dash ve Android atıfları yukarıdaki satırlarla aynıdır. |

Diğer GDG emojileri (`bug`, `merge_conflict`, `ship_it`, `lgtm`, `fire`, `gg`, `thinking`, `coffee`) proje tarafından özgün olarak üretilmiştir (`generate_emoji.py`). Emoji anahtarları ve yazıları için [docs/CONTROLS.md](docs/CONTROLS.md) dosyasına bakın.

## Araç logoları ve geliştirici fotoğrafı (v1.1, T-67)

"Hakkında" ekranında (oyun içi ve sitenin altbilgisi) araç teşekkürü için iki logo gösterilir. Logolar ilgili markaların sahiplerine aittir; bu projenin lisansı (MIT) bu logolara uygulanmaz. Logolar yalnızca tanıtım ve teşekkür amacıyla, tek renk ve küçük boyutta kullanılır; resmi sayfalarına bağlanır. Google, Anthropic ya da bu markaların onayı yoktur.

| Dosya | Marka | Kaynak | Bağlantı |
| --- | --- | --- | --- |
| `games/bug-bash-arena/assets/ui/about/logo_antigravity.svg`, `site/assets/img/logo-antigravity.svg` | Antigravity (Google) | Tek renkli SVG, LobeHub simge paketi (`@lobehub/icons-static-svg`, MIT paket lisansı; marka hakları Google'a aittir) | https://antigravity.google |
| `games/bug-bash-arena/assets/ui/about/logo_claude.svg`, `site/assets/img/logo-claude.svg` | Claude (Anthropic) | Tek renkli SVG, Simple Icons paketi (CC0 paket lisansı; marka hakları Anthropic'e aittir) | https://claude.ai |

- Logolar tek renge (`#9AA0A6`) çevrildi; marka renkleri kullanılmadı.
- Logo dosyaları üçüncü taraf paketlerden alındı. Resmi marka varlıkları için kaynak sayfalar (`antigravity.google`, `anthropic.com`) esas alınmalı; kullanım koşulları değişebilir.

**Geliştirici fotoğrafı:** `games/bug-bash-arena/assets/ui/about/dev_avatar.webp` ve `site/assets/img/dev-avatar.webp`, proje sahibinin GitHub profil fotoğrafından (256×256 WebP) alındı. Çalışma anında dış kaynaktan çekilmez; proje sahibinin kendi fotoğrafıdır.

## Kod

Oyun ve vitrin kodu (GDScript, Python, shell, HTML/CSS/JS) Opus, Sonnet ve Haiku (Claude, Anthropic) ile birlikte Selçuk Dinç tarafından yazılmıştır ve MIT lisansı altındadır (repo `LICENSE` dosyasına bakın).

## Açık noktalar

Bu bölüm v1.0.0 öncesi çözülmesi gereken lisans boşluklarını listeler:

1. **`site/assets/img/gdg-logo.png` — GDG topluluk logosu: belge kuralına göre kullanılıyor.** Dosya, Talha'nın sitesinden (`docs/reference/talha-site/gdg-logo.png`) birebir kopyalandı (aynı SHA-256). Google / GDG markasıdır; MIT kapsamında değildir ve repo lisansı kapsamında sayılmaz. Görev belgesi (docs/GOREV_BELGESI.md) marka kurallarına uygun, "topluluk projesi" diliyle kullanıma izin veriyor. Site footer'ında (`site/index.html`, `footer.disclaimer` in `site/content/tr.json`) "GDG on Campus Selçuk University topluluk projesi için yapıldı; resmi GDG sitesi değildir." notu bulunuyor ve kalmalı.
2. ~~Courier Prime ve Lobster Two lisans metinleri~~ — eklendi (T-09). GUT web dışa aktarımına girmez (`exclude_filter` içinde `addons/gut/*`).
3. **Yeni dış içerik** eklendiğinde bu dosyaya kaynak, yazar, lisans ve URL ile birlikte satır eklenmelidir.
4. **Google maskot ve GDG marka kullanımı (v1.1) — teyit edildi.** Proje sahibi, GDG on Campus topluluk projesi olarak Dash, Android ve GDG `<` `>` maskotlarını/temalarını kullanma hakkı olduğunu bildirdi (2026-12-03). Modeller ve emojiler proje tarafından özgün üretildi (MIT); markalar Google LLC'ye aittir, proje Google tarafından onaylanmamıştır. Android robotu CC BY 3.0 atfı yukarıdadır.

## Lisans özeti

- Tüm ses içerikleri (`assets/audio/*.ogg`) `assets/_src/audio/generate_audio.py` ile özgün sentezlenmiş olup CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) lisanslıdır.
- Bu repoda kullanılmayan başka ses paketleri veya CC-BY içerikler yoktur. Yeni bir dış içerik eklenirse bu dosyaya eklenmelidir.
