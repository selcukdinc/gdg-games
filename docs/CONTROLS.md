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
- Mobil cihazlarda dokunmatik kontrol v1 kapsamında değildir; oyun klavye veya gamepad gerektirir.
- Kontrol eşlemeleri `games/bug-bash-arena/game.json` içindeki `controls` alanıyla aynı olmalıdır.
