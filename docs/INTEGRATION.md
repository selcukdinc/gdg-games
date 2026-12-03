# Merge Conflict'i kendi vitrinine ekleme

> **Durum.** T-39'da bu rehberin Yol A'sı sıfırdan denendi (zip paketi, kök klasöre açma, `GAMES` kaydı, yerel sunucu, Playwright kontrolü). Bulunan pürüzler düzeltildi. Tam kabul provası T-33'te yapılacak.

Bu rehber GDG on Campus Selçuk University vitrinine (Talha'nın sitesi) **Merge Conflict** oyununu eklemek için üç yol anlatır. En hızlısı Yol A'dır: kurulum gerektirmez ve dört adımdan oluşur.

## Önce bilmeniz gerekenler

- Oyun tarayıcıda çalışır, indirmek veya kurmak gerekmez. Klavye veya gamepad ile oynanır; telefon ve tablette ekran üstü dokunmatik denetimler de vardır (bkz. [docs/CONTROLS.md](CONTROLS.md)).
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

Kart kapak görseli (`thumb.webp`) zip içinde yer alır; kart bu görseli gösterir.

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

`image` kart kapak görselinin yoludur. Zip açıldıktan sonra `games/bug-bash-arena/thumb.webp` bu yolda bulunur; yolu aynen kullanın.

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
| `thumbnail` (`games/bug-bash-arena/thumb.webp`) | `image` | Kart kapak görseli |
| `tagline`, `players`, `modes`, `engine`, `authors`, `tags`, `version`, `controls`, `lang`, `license` | — | Sizin kartınızda kullanılmaz; yalnızca bizim vitrin ve kayıt dosyalarında tutulur |

Kontrol tablosu (oyun içi tuşlar): [docs/CONTROLS.md](CONTROLS.md).

## Oyunda ne görürsünüz

- Oyun sayfası yüklenirken "Yükleniyor…" yazısı görünür; yükleme bitince "Oynamak için tıkla" düğmesi çıkar. Düğmeye tıkladıktan sonra oyunun açılış ekranı gelir: "Başlamak için tıkla / bir tuşa bas" (tarayıcı sesinin açılması için bir kez tıklamak veya tuşa basmak gerekir).

## Sık karşılaşılan sorunlar

- **Kart görünüyor ama oyun açılmıyor:** Zip'i `games/` klasörünün **içine** değil, sitenizin **kök** klasörüne açtığınızdan emin olun. `games/games/` gibi çift bir klasör oluştuysa taşıyın. `url` değeri `games/bug-bash-arena/` olmalı.
- **Kart kapak görseli yok, yalnızca emoji görünüyor:** Zip'te `games/bug-bash-arena/thumb.webp` var mı ve `image` yolu bununla birebir aynı mı kontrol edin.
- **Release bağlantısı 404 veriyor:** İlk sürüm (v1.0.0) henüz yayınlanmamıştır; zip'i proje sahibinden isteyin.
- **iframe boş veya gri:** Tarayıcı iframe'de klavye ve gamepad'e izin vermiyor olabilir; `allow="fullscreen; gamepad"` özniteliğinin olduğundan emin olun.
- **Ok tuşlarında sayfa kayıyor:** Oyun ekranına bir kez tıklayın; oyun odağı kendi alır.

## Çevrimiçi mod (v1.1): sunucu, API ve yayın

Oyunun çevrimiçi lobisi aynı Cloudflare Worker'da çalışır. Statik site (`./site`) ve `/api/*` isteklerini tek Worker sunar (`wrangler.jsonc`, `run_worker_first: ["/api/*"]`). Ayrıntılı protokol için [docs/NETWORK.md](NETWORK.md) dosyasına bakın.

### API

| Yöntem | Yol | Gövde / parametre | Yanıt |
| --- | --- | --- | --- |
| GET | `/api/health` | — | `{ok: true, version}` |
| GET | `/api/lobbies` | — | `{lobbies: [...]}`; yalnız `listed: true` lobiler |
| POST | `/api/lobbies` | `{name, visibility: "public" \| "private", password?, listed, max_players: 2..4, arena, fill_bots}` | `{id, invite_code, invite_url, host_key}` |
| GET | `/api/lobbies/:id` | — | Tek lobi özeti (listede olmasa da id'yi bilen görür) |
| GET (WS) | `/api/lobbies/:id/ws` | `?client_id=&name=&password=&invite=&host_key=` | WebSocket yükseltme |

Lobi türleri: **açık** (`public`, listelenir), **parolalı** (`password` dolu), **özel** (`private`, listelenmez; yalnız davet kodu, `host_key` veya parola ile girilir). `invite_url` biçimi: `https://games.selcukdinc.dev/games/bug-bash-arena/?join=<id>&invite=<invite_code>`.

### Durable Objects

- `LOBBY_INDEX` (`LobbyIndex`): lobi listesi ve IP başına sınırlar (tek örnek).
- `LOBBY_ROOM` (`LobbyRoom`): her lobi için ayrı oda; bekleme odası, kimlik doğrulama, ping, emoji, lockstep çerçeveleri, boşta kalma zaman aşımı.
- Sınıf tanımları `wrangler.jsonc` içinde `durable_objects` ve `migrations` altında yer alır. İlk etiket `v1` iki sınıfı `new_sqlite_classes` ile oluşturur.

### Yayın

```sh
tools/deploy_local.sh --preview <ad>   # önizleme: wrangler versions upload --preview-alias <ad>; URL yazdırılır
tools/deploy_local.sh --production     # ANA YAYIN: wrangler deploy (games.selcukdinc.dev); bayrak bilerek zorunlu
```

- Kimlik: `npx wrangler login`, ya da `CLOUDFLARE_API_TOKEN` ve `CLOUDFLARE_ACCOUNT_ID`.
- **Durable Object migrasyonu:** `--production` yayını, `wrangler.jsonc` içindeki henüz uygulanmamış migrasyon etiketlerini uygular. Mevcut etiketi (`v1`) değiştirmeyin. Yeni bir Durable Object sınıfı veya sınıf değişikliği için yeni bir etiket (`v2`, ...) ekleyin; aksi halde yayın sınıfları eşleyemez.
- Sürüm bilgisi `SERVER_VERSION` değişkeninden gelir (`wrangler.jsonc` `vars`).
- Yerel sunucu testi: `server/` içinde `npm test`; uçtan uca: `tools/net_e2e.py`.

## Lisans ve krediler

Oyun MIT lisanslıdır. Kullanılan ses ve müzik dosyaları CC0 lisanslıdır; fontlar, Godot motoru ve diğer dış bileşenlerin lisansları [CREDITS.md](../CREDITS.md) dosyasında listelenmiştir.
