# GDG Games

GDG on Campus Selçuk University topluluğu için tarayıcıda kurulumsuz çalışan oyunların vitrini.

- **Canlı adres:** https://games.selcukdinc.dev
- **İlk oyun:** Merge Conflict (slug: `bug-bash-arena`), Godot 4 ile yapılmış 3D bomba arena oyunu. 1 kişi botlara karşı, 2–4 kişi aynı bilgisayarda oynanır.
- **Kontroller:** [docs/CONTROLS.md](docs/CONTROLS.md) (klavye ve gamepad tablosu)

> Bu proje GDG on Campus Selçuk University topluluk projesi için yapıldı; resmi GDG sitesi değildir.

![GDG Oyun Vitrini — açık tema](docs/img/site_home_light.webp)

![GDG Oyun Vitrini — koyu tema](docs/img/site_home_dark.webp)

## Ne var?

- Statik vitrin sitesi (`site/`): build adımı ve framework yok. Oyun kartları `site/games.json` dosyasından üretilir.
- Oyunlar (`games/<slug>/`): her oyun kendi Godot 4 projesidir ve kendi `game.json` kaydını taşır.
- Araçlar (`tools/`): boyut kontrolü, link kontrolü ve `games.json` üretici.

![Mobil vitrin görünümü](docs/img/site_mobile_375.webp)

Yeni bir oyun eklemek için [CONTRIBUTING.md](CONTRIBUTING.md) dosyasına bakın.

## Ekran görüntüleri

| Ana Menü | Oyuncu / Bot Seçimi |
| --- | --- |
| ![Ana menü](docs/img/game_menu.webp) | ![Oyuncu ve bot seçimi](docs/img/game_lobby.webp) |

| Hackathon Masası (4 Oyuncu + Güçlendirmeler) | Zincirleme Patlama |
| --- | --- |
| ![Maç anı](docs/img/game_match.webp) | ![Zincir patlama](docs/img/game_explosion.webp) |

| Sudden Death (Kampüs Lab) | Maç Sonu |
| --- | --- |
| ![Sudden death](docs/img/game_sudden_death.webp) | ![Maç sonu](docs/img/game_win.webp) |

## Klasör yapısı

```
site/                  statik vitrin (index.html, games.json, assets/)
  games/<slug>/        CI burada oyunun web export'unu yerleştirir (repoda commit edilmez)
games/<slug>/          Godot projeleri (project.godot, scenes/, scripts/, assets/, game.json)
tools/                 check_size.py, check_links.py, build_games_json.py, export_web.sh
docs/                  ADR'ler, ASSET_SPEC.md, OWNERSHIP.md, CONTROLS.md
.github/workflows/     GitHub Actions iş akışları (şu an kapalı; bkz. CI bölümü)
```

Dosya sahipliği ve git akışı için [docs/OWNERSHIP.md](docs/OWNERSHIP.md) dosyasına bakın.
Oyun kontrolleri için [docs/CONTROLS.md](docs/CONTROLS.md) dosyasına bakın.

## Yerelde çalıştırma

Siteyi yerelde açmak için Python 3 yeterlidir:

```sh
python3 -m http.server -d site
```

Ardından tarayıcıda http://localhost:8000 adresini açın.

Oyun sayfaları (`site/games/<slug>/`) yalnızca export edildikten sonra oluşur. Export yerelde yapılır (GitHub Actions kapalıyken yerel araçlar esastır). Oyunu export etmek için:

```sh
tools/export_web.sh
```

> Godot sürümü [ADR-0001](docs/adr/ADR-0001-godot-surumu-ve-dil.md) ile sabitlenmiştir. Export için `GODOT_WEB_TEMPLATE` ortam değişkeni gerekebilir; ayrıntılar `tools/export_web.sh` içindedir.

Export çıktısının boyutunu kontrol etmek için:

```sh
python3 tools/check_size.py site/games/bug-bash-arena
```

Site içindeki bağlantıları ve `games.json` yollarını kontrol etmek için:

```sh
python3 tools/check_links.py site
```

`site/games.json` dosyasını `games/*/game.json` kayıtlarından yeniden üretmek için:

```sh
python3 tools/build_games_json.py
```

Her script `--help` ile kullanımını gösterir.

## CI

GitHub Actions (`.github/workflows/`) şu an kapalıdır; fatura nedeniyle uzun süre kapalı kalacak. Workflow dosyaları silinmedi, Actions yeniden açıldığında kullanılabilir. Bu sürede kalıcı yol yerel araçlardır:

- **Birleştirmeden önce:** `sh tools/ci_local.sh` (GUT testleri, export, games.json, boyut, link ve smoke testi; ilk hatada durur, sonunda özet yazar). Hızlı kontrol için `sh tools/ci_local.sh --quick` (yalnız testler, games.json ve mevcut build çıktısı üzerinde boyut ve link).
- **v1.1 tarayıcı regresyonu:** `npx wrangler dev --assets build/site --port 8787` (ayrı terminal; önce `sh tools/ci_local.sh` ile build/site üret), sonra `python3 tools/smoke_v11.py` (masaüstü, çevrimiçi, mobil 915×412, tablet 1180×820; konsol hatası 0; ekran görüntüleri `build/smoke_v11/`).
- Canlıda: `python3 tools/smoke_v11.py --url https://games.selcukdinc.dev` (çevrimiçi senaryo canlıya geçici bir lobi açar); `--only desktop,mobile`, `--headed` (gerçek GPU) seçenekleri var.
- Arayüz kayarsa `tools/smoke_v11.py` başındaki KOORDİNAT TABLOSU güncellenir (oyuna test köprüsü yok). Gerekli: `pip install playwright pillow && python3 -m playwright install chromium`.
- **Yayın (canlı vitrin):** `tools/deploy_local.sh --production`
- **Sürüm:** `tools/package_release.sh` ile zip'leri üretin, ardından `gh release create vX.Y.Z build/*-web.zip --generate-notes` (ya da tek adımda `tools/package_release.sh --upload vX.Y.Z`).

## Teknik notlar

- Godot sürümü: 4.7.2 (stable). Renderer: Compatibility (WebGL 2). Dil: GDScript.
- Web export tek iş parçacıklıdır (thread support kapalı); COOP/COEP başlıkları gerekmez.
- Tüm yollar göreli yazılmıştır. Site `/`, `/GDG-Games/` veya `/games/` alt yollarında değişiklik yapılmadan çalışmalıdır.
- Boyut sınırları: hiçbir dosya 25 MiB'ı geçemez, `.pck` 15 MiB'ın altında olmalı, toplam gzip boyutu 20 MiB'ın altında olmalı.

## Lisans

Bu repodaki kod ve belgeler [MIT Lisansı](LICENSE) altındadır.
Ses, müzik, font, motor (Godot), test aracı ve görsel lisansları [CREDITS.md](CREDITS.md) dosyasında listelenir.
