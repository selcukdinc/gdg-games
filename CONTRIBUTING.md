# Katkı rehberi

Bu rehber iki şeyi anlatır: yeni bir oyunu vitrine nasıl ekleyeceğinizi ve bu repoda nasıl çalışacağınızı.

## 1. Yeni bir oyun ekleme

Bir oyun eklemek için tek bir klasör ve tek bir kayıt yeterlidir.

1. **Klasörü oluşturun:** `games/<slug>/`. `slug` küçük harf, rakam ve tire içermeli (ör. `bug-bash-arena`). Klasör adı ile `slug` aynı olmalıdır.
2. **Godot projesini ekleyin:** `project.godot`, `export_presets.cfg`, `scenes/`, `scripts/`, `assets/` gibi dosyalar bu klasörün içinde durur. Oyun kendi kendine yeter; vitrinin CSS'ine veya JS'ine bağımlı olmamalıdır.
3. **`game.json` kaydını yazın:** `games/<slug>/game.json`. Alanlar:

   | Alan | Açıklama |
   | --- | --- |
   | `slug` | Klasör adıyla aynı |
   | `title` | Oyunun adı |
   | `tagline` | Tek satırlık özet |
   | `thumbnail` | Kart görseli yolu, ör. `games/<slug>/thumb.webp` |
   | `path` | Oyunun klasör yolu, ör. `games/<slug>/` |
   | `players` | Oyuncu sayısı, ör. `1-4` |
   | `modes` | `bot` ve/veya `local` |
   | `engine` | Ör. `Godot 4` |
   | `authors` | Yazar listesi |
   | `tags` | Etiketler |
   | `version` | Sürüm, ör. `1.0.0`. **Godot oyunlarında yazılmaz**: tek kaynak `games/<slug>/project.godot` içindeki `application/config/version` (oyun içi etiket de bunu okur); `build_games_json.py` vitrin için buradan doldurur, `game.json`'da farklı bir `version` varsa hata verir. Godot projesi olmayan oyunlarda zorunludur |

   Ek alanlar (`desc`, `category`, `emoji`, `accent`, `controls`, `lang`, `license`) isteğe bağlıdır ve olduğu gibi vitrine aktarılır.

4. **`site/games.json` dosyasını üretin:**

   ```sh
   python3 tools/build_games_json.py
   ```

   Script tüm `games/*/game.json` dosyalarını okur (sürümü `project.godot`'tan ekler), eksik alan veya slug uyuşmazlığı varsa hata verir ve sonucu `site/games.json` dosyasına yazar. `tools/build_site.sh` de aynı dosyayı üretir; yerelde üretip değişikliği commit'lemeniz önerilir.

5. **Boyut ve link kontrollerini çalıştırın:**

   ```sh
   python3 tools/check_size.py site/games/<slug>
   python3 tools/check_links.py site
   ```

   Boyut kuralları: hiçbir dosya 25 MiB'ı geçemez, `.pck` 15 MiB'ın altında olmalı, toplam gzip boyutu 20 MiB'ın altında olmalı.

6. **Ses ve görsel lisanslarını belgeleyin:** Kullanılan tüm dış ses ve müzik `CREDITS.md` dosyasında listelenmelidir. Yalnızca CC0 veya özgün içerik kullanın.

Vitrin kartı, oyun sayfası ve "Bu oyunu sitene ekle" paneli `games.json` kaydından otomatik üretilir; ayrıca HTML düzenlemeniz gerekmez.

## 2. Branch ve commit

- **Branch adı:** `<sahip>/T-<no>-<kisa-ad>`. Örnek: `haiku/T-04-docs-tools`. Branch'i her zaman güncel `main`'den açın.
- **Commit mesajı:** `tip(kapsam): açıklama [T-no]`. Örnekler:
  - `feat(game): zincirleme patlama [T-12]`
  - `docs(site): entegrasyon rehberi [T-28]`
- Force push yapılmaz. `main` dalına doğrudan commit atılmaz.
- Repoya secret (token, API anahtarı, `.env`, `export_credentials.cfg` gibi) eklenmez.
- Tek bir dosya 10 MB'ı geçerse PR reddedilir.

## 3. Dosya sahipliği

Her yolun tek bir sahibi vardır ve çakışmayı önlemek için değişiklikler o sahibin branch'inden yapılır. Tam tablo [docs/OWNERSHIP.md](docs/OWNERSHIP.md) dosyasındadır.

Özet:

| Yol | Sahibi |
| --- | --- |
| `games/*/assets/`, `site/assets/css/`, `site/assets/img/` | Neon (görsel) |
| `games/*/scripts/`, `games/*/ai/`, `games/*/scenes/`, `games/*/tests/`, `site/assets/js/`, `site/index.html`, `.github/workflows/` | Sonnet (kod) |
| `site/games.json`, `games/*/game.json`, `docs/INTEGRATION.md`, `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `tools/` | Haiku (kayıtlar ve belgeler) |
| `project.godot`, `export_presets.cfg`, `docs/adr/`, `docs/ASSET_SPEC.md`, `docs/CODE_CONTRACT.md` | Opus (şef) |

Başka bir sahibin yoluna dokunmanız gerekiyorsa önce PR açıklamasında belirtin ve şefe danışın.

## 4. Pull request kuralları

- PR hedefi `main`, birleştirme yöntemi **squash merge**.
- PR açıklamasında task ID'si (`T-<no>`) ve kabul kriterleri bulunmalıdır. Görsel işlerde ekran görüntüsü veya kısa GIF eklenmelidir.
- Birleştirmeden önce `sh tools/ci_local.sh` yeşil olmalı (GitHub Actions kapalıyken yerel CI esas alınır).
- Merge işini şef yapar; PR'ı siz kendiniz birleştirmeyin.
- Kendi görevinizi, şefin review'u olmadan merge etmeyin.

## 5. Yerelde çalışma

Her katkıda bulunan kendi git worktree'sinde çalışır. Ayrıntılar `docs/OWNERSHIP.md` içindedir.
Sorularınız için issue açabilir veya şefe ulaşabilirsiniz.
