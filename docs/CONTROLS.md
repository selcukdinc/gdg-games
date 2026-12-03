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

## Dokunmatik kontrol (T-43 v0)

Telefon ve tablette ekran üstü denetimler, dokunmatik ekran algılandığında veya ilk dokunuşta görünür. Klavye veya gamepad girişi gelince gizlenir.

- Sol altta sanal joystick: dört yön.
- Sağ altta `Bomba` düğmesi, onun solunda `Eylem` düğmesi.
- Sağ üstte duraklat düğmesi. Çevrimiçi maçta emoji düğmesi onun solunda durur.
- Dokunmatik denetim, yerel maçta P1'i; çevrimiçi maçta o istemcinin yerel slotunu sürer.

## Notlar

- P3 ve P4 için gamepad takılı olmalıdır. Gamepad takılıysa her slot gamepad'e atanabilir.
- Tarayıcı, oyun ekranına ilk tıklamadan sonra tuş girdilerini alır. Ok tuşları ve Boşluk, üst sayfanın kaydırılmasına neden olmaz.
- Kontrol eşlemeleri `games/bug-bash-arena/game.json` içindeki `controls` alanıyla aynı olmalıdır.
