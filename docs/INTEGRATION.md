# Merge Conflict'i kendi vitrinine ekleme

> **Durum.** T-39'da bu rehberin Yol A'sı sıfırdan denendi (zip paketi, kök klasöre açma, `GAMES` kaydı, yerel sunucu, Playwright kontrolü). Bulunan pürüzler düzeltildi. Tam kabul provası T-33'te yapılacak.

Bu rehber GDG on Campus Selçuk University vitrinine (Talha'nın sitesi) **Merge Conflict** oyununu eklemek için üç yol anlatır. En hızlısı Yol A'dır: kurulum gerektirmez ve dört adımdan oluşur.

## Önce bilmeniz gerekenler

- Oyun tarayıcıda çalışır, indirmek veya kurmak gerekmez. Yalnızca klavye veya gamepad ile oynanır; mobilde oynanmaz.
- Oyun kendi klasöründe kendi kendine yeter. Sitenizin CSS'ine veya JS'ine bağımlı değildir.
- Sitenizin oyun listesi bir JavaScript dizisidir (`GAMES`). Yeni oyun, bu diziye tek bir nesne eklenerek görünür.

## Yol A: Zip'i indir, klasörü koy, bir kayıt ekle (önerilen)

Bu yolda oyun dosyalarını kendi reponuza koyarsınız. Oyun sizin sitenizin adresinde açılır.

### Adım 1: Oyun paketini indirin

Oyun paketi şu adresten indirilebilir:

https://github.com/selcukdinc/gdg-games/releases/latest/download/bug-bash-arena-web.zip

> **Not:** Bu bağlantı ilk sürüm (v1.0.0, T-34) yayınlanana kadar 404 verir. O zamana kadar zip'i proje sahibinden (Selçuk) isteyin.

Zip'in kök yapısı `games/bug-bash-arena/` klasörüdür; yani zip içinde doğrudan `games/` klasörü bulunur.

### Adım 2: Zip'i sitenizin kök klasöründe açın

Zip'i sitenizin reposunun **kök klasöründe** (`index.html`'in yanında) açın. **`games/` klasörünün içinde açmayın**: bu, `games/games/bug-bash-arena/` yapısı oluşturur ve oyun açılmaz.

`games/` klasörünüz zaten varsa zip içindeki dosyalar onun içine eklenir; diğer oyunlarınız etkilenmez.

Sonuçta şu yapı oluşur:

```
GDG-Games/                 (sitenizin kök klasörü)
├─ index.html
└─ games/
   └─ bug-bash-arena/
      ├─ index.html        (oyunun web sürümü)
      ├─ index.js, index.wasm, index.pck, ...   (oyun dosyaları)
      └─ game.json         (kayıt kaynağı, sitede kullanılmaz)
```

Kart kapak görseli (`thumb.webp`) bu zip'te **henüz yoktur**; T-31'de eklenecek. Şimdilik kart görseli yerine emoji gösterilir (bkz. Adım 3).

### Adım 3: `GAMES` dizisine kayıt ekleyin

`index.html` dosyanızda `const GAMES = [ ... ];` dizisini bulun. Dizideki son kaydın kapanış `}` işaretinden sonra bir virgül ekleyin, ardından alttaki nesneyi yapıştırın:

```js
{
  title: 'Merge Conflict',
  desc: 'Masa üstü bir arenada fitilli bombalarla bug kutularını ve rakiplerini patlat. 1 kişi botlara karşı ya da 2–4 kişi aynı bilgisayarda oynayabilir.',
  category: 'Parti', emoji: '💣',
  url: 'games/bug-bash-arena/',
  accent: '#4285F4', image: ''
}
```

`image` alanı şimdilik boş (`''`) bırakılmalıdır; kart emojiyi gösterir. `thumb.webp` zip'e eklendiğinde (T-31) `image: 'games/bug-bash-arena/thumb.webp'` yazarak kapak görselini etkinleştirin.

Kart, `url` alanına göre yeni sekmede oyunu açar. Bu yüzden `url` göreli yol olarak yeterlidir.

### Adım 4: Commit ve push

```sh
git add games/bug-bash-arena index.html
git commit -m "feat: Merge Conflict oyunu eklendi"
git push
```

Birkaç dakika içinde sitenizde "Parti" kategorisinde Merge Conflict kartı görünür.

![Oyun detay modalı](img/site_detail_modal.webp)

![Sitene ekle paneli](img/site_embed_panel.webp)

## Yol B: iframe ile göm

Dosya taşımak istemezseniz oyunu doğrudan `games.selcukdinc.dev` üzerinden gömebilirsiniz. Oyun bizim sunucumuzda çalışır, sizin reponuza dosya eklenmez.

```html
<iframe src="https://games.selcukdinc.dev/games/bug-bash-arena/"
        width="960" height="540" allow="fullscreen; gamepad"
        style="border:0;aspect-ratio:16/9;width:100%"
        title="Merge Conflict"></iframe>
```

![iframe gömme örneği](img/embed_example.webp)

Not: Bu yol, `games.selcukdinc.dev` yayında olduğunda ve oyun sayfasının iframe'e izin verdiği doğrulandığında kullanılabilir. Bu yol T-39 provasında **denenmedi**; T-33'te kontrol edilecek.

## Yol C: Fork

Repoyu fork'layarak hem vitrini hem oyunu kendi tarafınızda geliştirebilirsiniz. Yeni bir oyunun nasıl ekleneceği [CONTRIBUTING.md](../CONTRIBUTING.md) dosyasında adım adım anlatılmıştır.

## Alan eşleştirme tablosu

Oyunun `games/bug-bash-arena/game.json` kaydı ile sizin `GAMES` nesnenizin alanları şöyle eşleşir:

| Bizim `game.json` | Sizin `GAMES` | Not |
| --- | --- | --- |
| `title` | `title` | Aynen |
| `desc` | `desc` | İki cümle, Türkçe |
| `category` | `category` | `Parti`; filtre düğmesi bu değere göre çalışır |
| `emoji` | `emoji` | Kapak görseli yoksa gösterilir |
| `path` (`games/bug-bash-arena/`) | `url` | Göreli yol; zip'in açıldığı klasöre göre (kök) |
| `accent` | `accent` | Kart rengi (`#4285F4`) |
| `thumbnail` (`games/bug-bash-arena/thumb.webp`) | `image` | Kart kapak görseli; T-31'e kadar `''` |
| `tagline`, `players`, `modes`, `engine`, `authors`, `tags`, `version`, `controls`, `lang`, `license` | — | Sizin kartınızda kullanılmaz; yalnızca bizim vitrin ve kayıt dosyalarında tutulur |

Kontrol tablosu (oyun içi tuşlar): [docs/CONTROLS.md](CONTROLS.md).

## Oyunda ne görürsünüz

- Oyun sayfası yüklenirken "Yükleniyor…" yazısı görünür; yükleme bitince "Oynamak için tıkla" düğmesi çıkar. Düğmeye tıkladıktan sonra oyunun açılış ekranı gelir: "Başlamak için tıkla / bir tuşa bas" (tarayıcı sesinin açılması için bir kez tıklamak veya tuşa basmak gerekir).
- Oyun içindeki başlık, yeni sürüm yayınlanana kadar hâlâ "Bug Bash Arena" olabilir.

Ekran görüntüleri T-31'de (Neon) eklenecek.

## Sık karşılaşılan sorunlar

- **Kart görünüyor ama oyun açılmıyor:** Zip'i `games/` klasörünün **içine** değil, sitenizin **kök** klasörüne açtığınızdan emin olun. `games/games/` gibi çift bir klasör oluştuysa taşıyın. `url` değeri `games/bug-bash-arena/` olmalı.
- **Kart kapak görseli yok, yalnızca emoji görünüyor:** Bu beklenen davranıştır (T-31'e kadar). `thumb.webp` zip'e eklendikten sonra `image` alanını doldurun.
- **Release bağlantısı 404 veriyor:** İlk sürüm (v1.0.0) henüz yayınlanmamıştır; zip'i proje sahibinden isteyin.
- **iframe boş veya gri:** Tarayıcı iframe'de klavye ve gamepad'e izin vermiyor olabilir; `allow="fullscreen; gamepad"` özniteliğinin olduğundan emin olun.
- **Ok tuşlarında sayfa kayıyor:** Oyun ekranına bir kez tıklayın; oyun odağı kendi alır.

## Lisans ve krediler

Oyun MIT lisanslıdır. Kullanılan ses ve müzik dosyaları CC0 lisanslıdır; fontlar, Godot motoru ve diğer dış bileşenlerin lisansları [CREDITS.md](../CREDITS.md) dosyasında listelenmiştir.
