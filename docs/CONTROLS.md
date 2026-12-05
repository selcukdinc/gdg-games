# Merge Conflict (slug: bug-bash-arena) — kontrol tablosu

Oyun 2–4 oyuncuyu aynı bilgisayarda destekler. Boş slotlar isteğe bağlı olarak botla doldurulur.

| Oyuncu | Cihaz | Hareket | Bomba | Eylem |
| --- | --- | --- | --- | --- |
| P1 | Klavye 1 | `W` `A` `S` `D` | `Boşluk` | `E` |
| P2 | Klavye 2 | Ok tuşları | `Enter` | `Sağ Shift` |
| P3 | Gamepad | Sol çubuk / D-pad | `A` | `B` |
| P4 | Gamepad | Sol çubuk / D-pad | `A` | `B` |

Menü: `Esc` (klavye) veya `Start` (gamepad).

## Gamepad ataması (v1.1)

- İki gamepad takılıysa her biri ayrı bir slota atanabilir: **Gamepad 1** ve **Gamepad 2**. Atama seçenekleri: Boş, Klavye 1, Klavye 2, Gamepad 1, Gamepad 2, Dokunmatik, Bot.
- Atama yapılmamışsa takılı gamepad'ler boş slotlara (P3, P4) sırayla atanır.
- Gamepad takılıp çıkarıldığında atama güncellenir. Takılı değilse ilgili seçenek "(bağlı değil)" olarak görünür.
- Gamepad düğmeleri: sol çubuk veya D-pad hareket, `A` bomba, `B` eylem, `Start` menü. Menüde `A` onaylar.

## Çevrimiçi maç (v1.1)

Çevrimiçi maçta her istemci kendi cihazında **tek yerel oyuncu** oynar. Yerel girdi, klavye 1 ve takılıysa ilk gamepad üzerinden alınır; dokunmatik ekranda ekran üstü denetimler de çalışır.

**Emoji gönderme.** Bir emoji gönderildiğinde, karakterin üstünde 1,5 sn görünür ve tüm oyuncuların ekranında belirir. Gönderimler arasında 1 sn bekleme vardır.

Sayı tuşları `1`–`8` ilk sekiz emojiyi gönderir. Ekrandaki emoji düğmesi tüm 12 emojiyi ızgarada gösterir.

| Tuş | Emoji anahtarı | Oyunda yazı |
| --- | --- | --- |
| `1` | `gdg_heart` | `<3` |
| `2` | `gdg_brackets` | `< >` |
| `3` | `android_wave` | `DROID` |
| `4` | `dash_happy` | `DASH` |
| `5` | `bug` | `BUG!` |
| `6` | `merge_conflict` | `CONFLICT!` |
| `7` | `ship_it` | `SHIP IT` |
| `8` | `lgtm` | `LGTM` |

Dokuzuncu ile on ikinci emoji (`fire`, `gg`, `thinking`, `coffee`; yazıları sırasıyla `ATEŞ`, `GG`, `?`, `KAHVE`) için sayı tuşu yoktur; yalnız ızgaradan gönderilirler.

**Ping.** Çevrimiçi oda ekranında her oyuncunun yanında ping değeri ms cinsinden yazar. 80 ms ve altı yeşil, 81–160 ms sarı, üstü kırmızıdır.

## Güçlendirme açıklamaları ve Nasıl Oynanır (v1.2)

- Maçta bir güçlendirme aldığında ne işe yaradığı ekranın sağ kenarında 4,5 sn yazar. Yalnız bu cihazda oynayan
  oyuncuların aldıkları gösterilir (botların ve çevrimiçi rakiplerin perkleri gösterilmez). Kapatmak için:
  **Ayarlar > Görüntü > Güçlendirme açıklamaları**.
- **Ayarlar > Nasıl Oynanır**: amaç, bomba, kutular, sudden death, tüm güçlendirmeler simgeleriyle ve çevrimiçi oyun.
- Metinlerin tek kaynağı `scripts/ui/perk_info.gd` (değerler `GameState` sabitlerinden gelir).

## Telefonda çevrimiçi (v1.2)

- Ad, lobi adı ve parola alanına dokununca telefonun kendi klavyesiyle çalışan bir giriş kutusu açılır
  (`TextPrompt` + `web_shell.html` içindeki `#tin`). Godot'un web sanal klavyesi kullanılmaz.
- Bekleme odasında **Davet Linkini Paylaş** telefonun paylaş menüsünü açar; olmazsa panoya kopyalar, o da olmazsa
  linki seçili hâlde gösterir.
- Odadaki **Bağlantı:** satırı maçın nasıl oynanacağını söyler: "P2P doğrudan" (ev sahibinin cihazı kareyi kesinleştirir)
  ya da "sunucu üzerinden". Maçta ping şeridinin başında da **P2P** / **Sunucu** yazar.
- Oyun açıkken ekran kararmaz (Wake Lock). Ev sahibi maç boyunca oyun sekmesini önde tutmalıdır.
- Hiç lobi ekranı görünmüyorsa: aynı lobi herkese açıksa telefonda **Çevrimiçi** listesinde görünür, dokunmak yeter.

## Notlar

- P3 ve P4 için gamepad takılı olmalıdır. Gamepad takılıysa her slot gamepad'e atanabilir.
- Tarayıcı, oyun ekranına ilk tıklamadan sonra tuş girdilerini alır. Ok tuşları ve Boşluk, üst sayfanın kaydırılmasına neden olmaz.
- Mobil cihazlarda dokunmatik kontrol vardır (aşağıdaki bölüm).
- Kontrol eşlemeleri `games/bug-bash-arena/game.json` içindeki `controls` alanıyla aynı olmalıdır.

## Dokunmatik (telefon/tablet)

Katman (`TouchControls`) masaüstünde görünmez; dokunmatik ekran algılanınca ya da ilk dokunuşta açılır, klavye/gamepad girişi gelince kapanır. P1'i sürer; lobide slot 1 "Dokunmatik" görünür, yerel varsayılan 1 insan + 3 Orta bot.

| Kontrol | Eylem |
|---|---|
| Sol yarıda sürükle (yüzen çubuk) | Hareket — 4 yön, %25 ölü bölge, tek eksen (son/baskın eksen kazanır) |
| Sağ alttaki büyük düğme | Bomba (kenar tetikli: basılı tutmak tekrar tetiklemez) |
| Yanındaki küçük düğme | Eylem |
| Sağ üst | Duraklat (çevrimiçi maçta emoji düğmesi onun solunda) |

Çoklu dokunma desteklenir (çubuk + bomba aynı anda). Ayarlar > Görüntü: dokunmatik boyutu (Küçük/Orta/Büyük), opaklık, el (solak modunda çubuk sağa, düğmeler sola geçer). Dikey tutulunca "Telefonu yatay çevir" katmanı çıkar. Çevrimiçi maçta yerel oyuncuyu hem WASD hem oklar sürer.
