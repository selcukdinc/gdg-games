# Merge Conflict'i kendi vitrinine ekleme

> **Taslak.** Bu rehber T-33'te sıfırdan denenecek ve güncellenecek. Ekran görüntüleri Neon'un T-31 çıktısıyla eklenecek.

Bu rehber GDG on Campus Selçuk University vitrinine (Talha'nın sitesi) **Merge Conflict** oyununu eklemek için üç yol anlatır. En hızlısı Yol A'dır: kurulum gerektirmez ve üç adımdan oluşur. Süresi henüz ölçülmedi (T-33'te ölçülecek).

## Önce bilmeniz gerekenler

- Oyun tarayıcıda çalışır, indirmek veya kurmak gerekmez. Yalnızca klavye veya gamepad ile oynanır; mobilde oynanmaz.
- Oyun kendi klasöründe kendi kendine yeter. Sitenizin CSS'ine veya JS'ine bağımlı değildir.
- Sitenizin oyun listesi bir JavaScript dizisidir (`GAMES`). Yeni oyun, bu diziye tek bir nesne eklenerek görünür.

## Yol A: Zip'i indir, klasörü koy, bir kayıt ekle (önerilen)

Bu yolda oyun dosyalarını kendi reponuza koyarsınız. Oyun sizin sitenizin adresinde açılır.

### Adım 1: Oyun paketini indirin

Oyun paketi şu adresten indirilebilir:

https://github.com/selcukdinc/gdg-games/releases/latest/download/bug-bash-arena-web.zip

### Adım 2: Zip'i `games/` klasörüne açın

Zip'i sitenizin reposundaki `games/` klasörüne açın. Sonuçta şu yapı oluşur:

```
GDG-Games/
├─ index.html
└─ games/
   └─ bug-bash-arena/
      ├─ index.html        (oyunun web sürümü)
      ├─ thumb.webp        (kart görseli)
      ├─ game.json         (kayıt kaynağı, sitede kullanılmaz)
      └─ ...               (oyun dosyaları)
```

`games/` klasörü yoksa oluşturun.

### Adım 3: `GAMES` dizisine kayıt ekleyin

`index.html` dosyanızda `const GAMES = [ ... ];` dizisini bulun. Dizideki son kaydın kapanış `}` işaretinden sonra bir virgül ekleyin, ardından alttaki nesneyi yapıştırın:

```js
{
  title: 'Merge Conflict',
  desc: 'Masa üstü bir arenada fitilli bombalarla bug kutularını ve rakiplerini patlat. 1 kişi botlara karşı ya da 2–4 kişi aynı bilgisayarda oynayabilir.',
  category: 'Parti', emoji: '💣',
  url: 'games/bug-bash-arena/',
  accent: '#4285F4', image: 'games/bug-bash-arena/thumb.webp'
}
```

Kart, `url` alanına göre yeni sekmede oyunu açar. Bu yüzden `url` göreli yol olarak yeterlidir.

### Adım 4: Commit ve push

```sh
git add games/bug-bash-arena index.html
git commit -m "feat: Merge Conflict oyunu eklendi"
git push
```

Birkaç dakika içinde sitenizde "Parti" kategorisinde Merge Conflict kartı görünür.

## Yol B: iframe ile göm

Dosya taşımak istemezseniz oyunu doğrudan `games.selcukdinc.dev` üzerinden gömebilirsiniz. Oyun bizim sunucumuzda çalışır, sizin reponuza dosya eklenmez.

```html
<iframe src="https://games.selcukdinc.dev/games/bug-bash-arena/"
        width="960" height="540" allow="fullscreen; gamepad"
        style="border:0;aspect-ratio:16/9;width:100%"
        title="Merge Conflict"></iframe>
```

Not: Bu yol, `games.selcukdinc.dev` yayında olduğunda ve oyun sayfasının iframe'e izin verdiği doğrulandığında kullanılabilir.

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
| `path` (`games/bug-bash-arena/`) | `url` | Göreli yol; zip'in açıldığı klasöre göre |
| `accent` | `accent` | Kart rengi (`#4285F4`) |
| `thumbnail` (`games/bug-bash-arena/thumb.webp`) | `image` | Kart kapak görseli |
| `tagline`, `players`, `modes`, `engine`, `authors`, `tags`, `version`, `controls`, `lang`, `license` | — | Sizin kartınızda kullanılmaz; yalnızca bizim vitrin ve kayıt dosyalarında tutulur |

## Ekran görüntüleri

Kart ve oyun görünümleri (Neon T-31 çıktısı):

![Merge Conflict kartı](img/integration-01.png)

![Oyun içi görünüm](img/integration-02.png)

## Sık karşılaşılan sorunlar

- **Kart görünüyor ama oyun açılmıyor:** Zip'i `games/` içine açtığınızdan ve klasör adının `bug-bash-arena` olduğundan emin olun. `url` değeri `games/bug-bash-arena/` olmalı.
- **Kart kapak görseli yok, yalnızca emoji görünüyor:** `games/bug-bash-arena/thumb.webp` dosyası zip'te olmalı ve `image` yolu aynı olmalı.
- **iframe boş veya gri:** Tarayıcı iframe'de klavye ve gamepad'e izin vermiyor olabilir; `allow="fullscreen; gamepad"` özniteliğinin olduğundan emin olun.
- **Ok tuşlarında sayfa kayıyor:** Oyun ekranına bir kez tıklayın; oyun odağı kendi alır.

## Lisans ve krediler

Oyun MIT lisanslıdır. Kullanılan ses ve müzik dosyaları CC0 lisanslıdır; kaynakları [CREDITS.md](../CREDITS.md) dosyasında listelenmiştir.
