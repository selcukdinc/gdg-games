# GDG Games

GDG on Campus Selçuk University topluluğu için tarayıcıda kurulumsuz çalışan oyunların vitrini.

- **Canlı adres:** https://games.selcukdinc.dev
- **Son güncelleme:** 11 Aralık 2026 (`v3.0.1` — 4 oyunculu LAN performans ve tepki iyileştirmeleri, iPhone Safari/Chrome tam ekran desteği, Yılbaşı & Magma tema renk dengesi, patlama görsel-mantık eşleşmesi ve güncel 3B oyun içi mod GIF'leri)
- **İlk oyun:** Merge Conflict (slug: `bug-bash-arena`), Godot 4 ile yapılmış 3D bomba arena oyunu.
  - Tek kişi botlara karşı; 2–4 kişi aynı bilgisayarda (klavye + gamepad) ya da tablette iki kişi dokunmatik.
  - **Çevrimiçi:** 2–4 kişilik lobiler, davet linki, parolalı/özel oda, emoji, profil fotoğrafı; boş yerlere bot.
  - **P2P ev sahibi modu:** lobiyi kuran oyuncunun tarayıcısı maçın sunucusu olur, misafirler ona doğrudan (WebRTC) bağlanır.
    Aynı Wi-Fi'da ping neredeyse sıfıra iner; bağlantı kurulamazsa oyun kendiliğinden Cloudflare sunucusu üzerinden oynanır.
  - Maç içinde kopan ya da sayfayı yenileyen oyuncu aynı davet linkiyle maça geri döner.
- **Kontroller:** [docs/CONTROLS.md](docs/CONTROLS.md) (klavye, gamepad ve dokunmatik)

> Bu proje GDG on Campus Selçuk University topluluk projesi için yapıldı; resmi GDG sitesi değildir.

![Merge Conflict — GDG Oyun Vitrini](site/assets/img/og-image.png)

### Son Güncelleme (11 Aralık 2026)

- **4 Kişilik LAN Akıcılığı ve Karakter Tepkileri:** Tekil paket kaybında karakter frenlemesi kaldırıldı (son yön kısa süre korunur, bomba tekrarlanmaz), 1–3 kare geç kalan girdiler sıradaki kareye kurtarılıyor, ev sahibi yayını tüm misafirler için tek seferde serileştiriliyor, LAN misafir priming tamponu sıfırlandı ve yerel oyuncu görsel yumuşatması sıkılaştırıldı.
- **iPhone (Safari & Chrome) Tam Ekran:** iOS WebKit'te gizlenen tam ekran düğmesi her zaman görünür hale getirildi; üst çubuğu gizleyen `100dvh` iOS tam ekran modu ve çıkış düğmesi eklendi.
- **Tema Renk Dengesi:** Yılbaşı Diyarı'ndaki kırmızılar (dekor ve hediye kutuları) ile Magma Çekirdeği'ndeki lav/kor tonları göz yormayan, dengeli renklere yumuşatıldı.
- **Patlama Görsel-Mantık Eşleşmesi:** Patlamanın son 0.16 sn'lik solma kuyruğu ölümcül olmaktan çıkarılarak animasyon bitti sanılan karede hayalet ölüm sorunu giderildi.
- **Güncel 3B Görseller:** Tüm oyun modu önizleme GIF'leri (`site/assets/img/modes/*.gif`) ve oyun içi WebP rehberleri gerçek 3B oynanış kayıtlarıyla yenilendi.

![GDG Oyun Vitrini — açık tema](docs/img/site_home_light.webp)

![GDG Oyun Vitrini — koyu tema](docs/img/site_home_dark.webp)

## Ne var?

- Statik vitrin sitesi (`site/`): build adımı ve framework yok. Oyun kartları `site/games.json` dosyasından üretilir.
- Oyunlar (`games/<slug>/`): her oyun kendi Godot 4 projesidir ve kendi `game.json` kaydını taşır.
- Çevrimiçi sunucu (`server/`): aynı Cloudflare Worker içinde lobi API'si ve her lobi için bir Durable Object (WebSocket).
- Araçlar (`tools/`): yerel CI, export, boyut/link kontrolü, ağ uçtan uca ve tarayıcı duman testleri, yayın.

## Çevrimiçi mimari (kısa)

Maç **kilit adımlı (lockstep)** çalışır: oyun durumu deterministiktir, ağdan yalnız oyuncu girdileri geçer, her tarayıcı aynı simülasyonu koşar.
Girdileri toplayıp kareyi "kesinleştiren" bir otorite vardır; iki mod:

| Mod | Otorite | Ne zaman |
| --- | --- | --- |
| **P2P (varsayılan)** | Ev sahibinin tarayıcısı (`HostAuthority`), misafirler WebRTC DataChannel ile bağlı | Bekleme odasında tüm misafirler ev sahibine doğrudan bağlanabildiyse |
| **Relay** | Cloudflare Durable Object (`server/src/lobby_room.ts`) | P2P kurulamazsa (ör. ağ istemcileri birbirinden yalıtıyorsa) ya da `?net=relay` |

- Sinyalleşme (WebRTC el sıkışması) mevcut lobi WebSocket'i üzerinden `sig` mesajıyla yapılır; Supabase/ek servis yok.
- Odada misafir satırında **"P2P n ms"** görünüyorsa maç P2P oynanacaktır (n = ev sahibine doğrudan ping).
- Ev sahibinin sekmesi maç boyunca **önde ve açık** kalmalı; arka plana alınırsa maç donar (misafirde "Ev sahibi bekleniyor").
- Protokol: [docs/NETWORK.md](docs/NETWORK.md) (§10 P2P), plan ve kararlar: [docs/P2P_HOST_PLAN.md](docs/P2P_HOST_PLAN.md),
  ölçümler: [docs/PERF_ONLINE.md](docs/PERF_ONLINE.md).

![Mobil vitrin görünümü](docs/img/site_mobile_375.webp)

Yeni bir oyun eklemek için [CONTRIBUTING.md](CONTRIBUTING.md) dosyasına bakın.

## v3.0 — Merge Conflict Kapak, Macera Modu, Harita Şekilleri ve Oyun Modları (Gerçek 3D Oyun İçi GIF'ler)

![Merge Conflict Kapak](games/bug-bash-arena/thumb.webp)

v3.0 ile birlikte **4 yenilenmiş 3D GDG maskotu** (Dash, Android, Firebase Alev Robotu, Google Meet Kamera Karakteri), **4 temalı arena** (Hackathon Masası, Kampüs Lab, Yılbaşı Diyarı, Magma Çekirdeği), temadan bağımsız **5 harita şekli**, **21×17 Prosedürel Macera Modu (Zindan + Yakın Takip Kamerası + 4 Rastgele Olay)**, **stüdyo kalitesinde dinamik müzikler** ve lobi sahibinin özgürce kombinleyebildiği **6 oyun modu** eklendi:

| YENİ: Macera Modu *(Prosedürel Zindan + 4 Olay)* | Elektrik Kesintisi *(Zifiri Karanlık + Akustik Ses)* |
| --- | --- |
| ![Macera Modu](site/assets/img/modes/mode_adventure.gif) | ![Elektrik Kesintisi](site/assets/img/modes/mode_blackout.gif) |
| Her maçta benzersiz 21×17 prosedürel zindan (*Koridor Zindanı, Odalı Labirent, Mağara*), yakın takip kamerası ve tek tek açılıp kapatılabilen 4 olay: **Gizli Terminaller**, **Arena Kralı Aracı (radar + uzak bomba fırlatma)**, **Gezgin Rogue Bug** ve **Kısa Devre Kapısı**. | Arena tam karanlığa gömülür; çoklu ekranda (LAN/Online) yalnızca kendi fenerinin aydınlattığı alanı görürsün. Uzak patlamalar görünmez; kutular varken boğuk gelir, kutular kırıldıkça ses koridorları açılır. |

| Bellek Sızıntısı *(Kırmızı Yanıp Kaybolan Kareler)* | DDoS Fırtınası *(Gökten Düşen Bombalar)* |
| --- | --- |
| ![Bellek Sızıntısı](site/assets/img/modes/mode_memory_leak.gif) | ![DDoS Fırtınası](site/assets/img/modes/mode_ddos_storm.gif) |
| Rastgele kareler kırmızı yanıp sönerek uyarır, ardından geçici olarak boşluğa/lava/buza açılır. Üstünde kalan oyuncu kalkanı olsa bile düşerek elenir. | Kutuların yarısından fazlası patladığında duvar daralmasından önce uyarı halkalarıyla gökten rastgele aktif bombalar yağar. |

| Duvar Daralması *(Sudden Death)* | Overclock *(Hızlı Başlangıç)* |
| --- | --- |
| ![Duvar Daralması](site/assets/img/modes/mode_sudden_death.gif) | ![Overclock](site/assets/img/modes/mode_overclock.gif) |
| Son 30 saniyede ağır sunucu kasaları dıştan içe doğru sarmal olarak iner. Lobi ayarından kapatılabilir. | Tüm oyuncular ekstra hız, 2 bomba ve 2 menzil ile maça başlar. |

| Kaos Kutuları *(Loot Fiesta)* | Temel Savaş, Harita Şekilleri & Kutu Koruması |
| --- | --- |
| ![Kaos Kutuları](site/assets/img/modes/mode_loot_fiesta.gif) | ![Temel Savaş ve Harita Şekilleri](site/assets/img/modes/feature_combat.gif) |
| Kırılan kutulardan %80 oranla güçlendirme düşer. | Her tema *Klasik Izgara, Merkez Meydan, Koridor Labirent, Dört Ada/Köprü* veya *Rastgele* şekliyle oynanabilir. Kırılan kutu patlamayı emer ve arkasındaki oyuncuyu korur. |

- **Güçlendirmeler:** Menzil (`range`), Çoklu Bomba (`batch`), Hız (`cache`), Bomba Tekmeleme (`push`), Tek Patlama Kalkanı (`firewall`), Uzaktan Patlatma (`deploy`) ve Ters Kontrol (`hotfix`).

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
  scripts/net/         lockstep, NetClient (lobi/WS), MatchChannel (relay/host/guest), P2PMesh, transport/ (WebRTC)
server/                Cloudflare Worker + Durable Objects (TypeScript), test/ (node --test)
tools/                 ci_local.sh, export_web.sh, build_site.sh, deploy_local.sh, net_e2e.py, p2p_smoke.py, smoke_v11.py …
docs/                  ADR'ler, ASSET_SPEC.md, OWNERSHIP.md, CONTROLS.md
.github/workflows/     GitHub Actions iş akışları (şu an kapalı; bkz. CI bölümü)
```

Dosya sahipliği ve git akışı için [docs/OWNERSHIP.md](docs/OWNERSHIP.md) dosyasına bakın.
Oyun kontrolleri için [docs/CONTROLS.md](docs/CONTROLS.md) dosyasına bakın.

## Yerelde çalıştırma

Çevrimiçi dahil tam site (Worker + Durable Objects + statik dosyalar), önce `build/site` üretilir:

```sh
GODOT_WEB_TEMPLATE=<web şablonu zip> tools/build_site.sh
npx wrangler@4 dev --assets build/site --port 8787     # http://127.0.0.1:8787
```

Aynı ağdaki telefonla denemek için `--ip 0.0.0.0` ekleyip bilgisayarın yerel IP'sini açın (WebRTC/ses için tarayıcılar
güvenli bağlam ister; yerel IP'de çalışmayan özellik olursa canlı adresle deneyin).

Yalnız vitrini açmak için Python 3 yeterlidir:

```sh
python3 -m http.server -d site
```

Ardından tarayıcıda http://localhost:8000 adresini açın.

Oyun sayfaları (`site/games/<slug>/`) yalnızca export edildikten sonra oluşur. Export yerelde yapılır (GitHub Actions kapalıyken yerel araçlar esastır). Oyunu export etmek için:

```sh
tools/export_web.sh
```

> Godot sürümü [ADR-0001](docs/adr/ADR-0001-godot-surumu-ve-dil.md) ile sabitlenmiştir.

### Özel web şablonu

Hazır Godot web şablonu 25 MiB dosya sınırını aştığı için modülleri kısılmış özel şablon kullanılır
(`games/bug-bash-arena/custom.py`, ADR-0004). P2P modu için şablonda **WebRTC açık** olmalıdır (`module_webrtc_enabled = "yes"`);
WebRTC'siz şablonla da oyun çalışır, yalnız her maç relay ile oynanır.

```sh
# Godot 4.7.2 kaynağı + emsdk 4.0.11 + scons (≈ 16 dk, M serisi Mac)
scons platform=web target=template_release threads=no dlink_enabled=no \
  optimize=size_extra lto=full production=yes profile=<repo>/games/bug-bash-arena/custom.py
# çıktı: bin/godot.web.template_release.wasm32.nothreads.zip → GODOT_WEB_TEMPLATE
```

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

- **Testler:** Godot GUT (`godot --headless --path games/bug-bash-arena -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`),
  sunucu (`npm --prefix server test`), ağ uçtan uca (`python3 tools/net_e2e.py`, wrangler dev açıkken).
- **P2P tarayıcı testi:** `python3 tools/p2p_smoke.py --headed --rejoin` (iki ayrı tarayıcı: lobi, davet, WebRTC bağlantısı, P2P maç,
  kare hızı, geç girdi, sayfa yenileyip maça dönüş). `--relay` aynı akışı sunucu moduyla koşar.
- **Birleştirmeden önce:** `sh tools/ci_local.sh` (GUT testleri, export, games.json, boyut, link ve smoke testi; ilk hatada durur, sonunda özet yazar). Hızlı kontrol için `sh tools/ci_local.sh --quick` (yalnız testler, games.json ve mevcut build çıktısı üzerinde boyut ve link).
- **v1.1 tarayıcı regresyonu:** `npx wrangler dev --assets build/site --port 8787` (ayrı terminal; önce `sh tools/ci_local.sh` ile build/site üret), sonra `python3 tools/smoke_v11.py` (masaüstü, çevrimiçi, mobil 915×412, tablet 1180×820; konsol hatası 0; ekran görüntüleri `build/smoke_v11/`).
- Canlıda: `python3 tools/smoke_v11.py --url https://games.selcukdinc.dev` (çevrimiçi senaryo canlıya geçici bir lobi açar); `--only desktop,mobile`, `--headed` (gerçek GPU) seçenekleri var.
- Arayüz kayarsa `tools/smoke_v11.py` başındaki KOORDİNAT TABLOSU güncellenir (oyuna test köprüsü yok). Gerekli: `pip install playwright pillow && python3 -m playwright install chromium`.
- **Yayın (canlı vitrin):** `tools/deploy_local.sh --production`
- **Sürüm:** `tools/package_release.sh` ile zip'leri üretin, ardından `gh release create vX.Y.Z build/*-web.zip --generate-notes` (ya da tek adımda `tools/package_release.sh --upload vX.Y.Z`).

## Teknik notlar

- Godot sürümü: 4.7.2 (stable). Renderer: Compatibility (WebGL 2). Dil: GDScript.
- Web export tek iş parçacıklıdır (thread support kapalı); COOP/COEP başlıkları gerekmez.
- Barındırma: Cloudflare Workers (statik varlıklar + `/api/*` Worker'a), lobiler Durable Object (SQLite, WebSocket Hibernation).
- Tüm yollar göreli yazılmıştır. Site `/`, `/GDG-Games/` veya `/games/` alt yollarında değişiklik yapılmadan çalışmalıdır.
- Boyut sınırları: hiçbir dosya 25 MiB'ı geçemez, `.pck` 15 MiB'ın altında olmalı, toplam gzip boyutu 20 MiB'ın altında olmalı.

## Lisans

Bu repodaki kod ve belgeler [MIT Lisansı](LICENSE) altındadır.
Ses, müzik, font, motor (Godot), test aracı ve görsel lisansları [CREDITS.md](CREDITS.md) dosyasında listelenir.
