# Merge Conflict (slug: bug-bash-arena) — kontrol tablosu

Oyun 2–4 oyuncuyu aynı bilgisayarda destekler. Boş slotlar isteğe bağlı olarak botla doldurulur.

| Oyuncu | Cihaz | Hareket | Bomba | Eylem |
| --- | --- | --- | --- | --- |
| P1 | Klavye | `W` `A` `S` `D` | `Boşluk` | `E` |
| P2 | Klavye | Ok tuşları | `Enter` | `Sağ Shift` |
| P3 | Gamepad | Sol çubuk / D-pad | `A` | `B` |
| P4 | Gamepad | Sol çubuk / D-pad | `A` | `B` |

Menü: `Esc` (klavye) veya `Start` (gamepad).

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
| Sağ üst | Duraklat |

Çoklu dokunma desteklenir (çubuk + bomba aynı anda). Ayarlar > Görüntü: dokunmatik boyutu (Küçük/Orta/Büyük), opaklık, el (solak modunda çubuk sağa, düğmeler sola geçer). Dikey tutulunca "Telefonu yatay çevir" katmanı çıkar. Çevrimiçi maçta yerel oyuncuyu hem WASD hem oklar sürer.
