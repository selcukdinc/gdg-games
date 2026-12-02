# ASSET_SPEC — Merge Conflict (slug: bug-bash-arena) görsel asset sözleşmesi

Sahibi: Opus (şef). Değişiklik yalnızca şefin PR'ı ile yapılır.
Amaç: Neon (görsel) ve Sonnet (kod) birbirini beklemeden paralel çalışabilsin. Bir asset bu sözleşmeye
uyuyorsa, sahnelerde hiçbir şey değişmeden yerine oturur.

Kök: `games/bug-bash-arena/` (aşağıdaki tüm yollar buna göre, Godot'da `res://`).

## 1. Birim, eksen, pivot

| Kural | Değer |
| --- | --- |
| Birim | 1 grid hücresi = 1 Godot birimi (1 m) |
| Eksen | +Y yukarı, -Z "kuzey" (ekranda yukarı), +X sağ. glTF varsayılanı ile aynı. |
| Pivot | Taban ortası (x=0, y=0, z=0 modelin tabanının ortası) |
| Ölçü | Blok/kutu 1×1 taban, yükseklik ≤ 1.0. Karakter taban çapı ≤ 0.8, yükseklik 0.9–1.2. Bomba çap ~0.7. Güçlendirme ≤ 0.6 kutu. |
| Ön yüz | Karakterin yüzü **+Z**'ye (kameraya) bakar. Kod karakteri hareket yönüne döndürür. |

Grid → dünya: hücre `(x, y)` (x 0..12, y 0..10) merkezinin dünya konumu `Vector3(x - 6, 0, y - 5)`.
Arena 13×11, merkez dünya orijininde. Masa/dekor bu alanın dışında kalır.

## 2. Format ve renderer

- Model: **GLB** (glTF 2.0 binary). Malzemeler glTF PBR metallic-roughness. Dokular GLB'ye gömülü veya yanında.
- Doku: **PNG veya WebP**, en fazla **1024×1024**, 2'nin kuvveti.
- Godot import (web için sabit, `.import` dosyalarında): `compress/mode = Lossy (WebP, kalite 0.8)`
  — VRAM sıkıştırma (S3TC/ETC2/ASTC) **kullanılmaz**. Sebep: indirme boyutu ve tarayıcı uyumluluğu (ADR-0003).
  UI dokuları `Lossless`.
- Renderer: **Compatibility (WebGL 2)**. Kullanılamaz: SDFGI, VoxelGI, SSR, SSAO, SSIL, volumetric fog,
  GPU parçacıklarının compute gerektiren özellikleri. **Glow** Compatibility'de çalışır ama pahalıdır; parlama
  efektlerinde emissive + additive billboard tercih edilir. Parçacık için `GPUParticles3D` (Compatibility'de
  destekli) veya `CPUParticles3D` serbest; parçacık sayısı efekt başına ≤ 200.
- Gölge: tek `DirectionalLight3D` gölgesi (arena sahnesinde). Asset'ler kendi ışığını getirmez
  (VFX'teki kısa ömürlü `OmniLight3D` hariç, en fazla 2 eşzamanlı, gölgesiz).

## 3. Bütçeler

| Asset | Üçgen | Doku |
| --- | --- | --- |
| Karakter | ≤ 3.000 | ≤ 1024 px, tek malzeme seti |
| Blok / kutu / bomba | ≤ 500 | ≤ 512 px |
| Güçlendirme | ≤ 500 | ≤ 256 px |
| Arena dekoru (toplam, bir arena) | ≤ 60.000 | toplam ≤ 8 doku × 1024 px |
| VFX | — | ≤ 256 px atlas |

Toplam `.pck` hedefi < 15 MB (tüm asset'ler + ses). Tek dosya > 10 MB olan PR reddedilir.

## 4. Adlandırma ve sabit yollar

Tüm dosya adları küçük harf, `snake_case`, ASCII.

| Önek | Tür | Yol |
| --- | --- | --- |
| `chr_` | karakter | `assets/models/chr_<renk>.glb` |
| `blk_` | blok / kutu | `assets/models/blk_<ad>.glb` |
| `bmb_` | bomba | `assets/models/bmb_<ad>.glb` |
| `pwr_` | güçlendirme | `assets/models/pwr_<ad>.glb` |
| `arn_` | arena sahnesi | `assets/arenas/arn_<ad>.tscn` |
| `vfx_` | efekt sahnesi | `assets/vfx/vfx_<ad>.tscn` |
| `ui_` | arayüz | `assets/ui/…` |
| `sfx_` / `mus_` | ses | `assets/audio/sfx_<ad>.ogg`, `assets/audio/mus_<ad>.ogg` |

### Zorunlu asset listesi (v1)

| Anahtar | Dosya | Not |
| --- | --- | --- |
| chr_blue | `assets/models/chr_blue.glb` | Oyuncu 1, mavi #4285F4, aksesuar: kulaklık |
| chr_red | `assets/models/chr_red.glb` | Oyuncu 2, kırmızı #EA4335, aksesuar: şapka |
| chr_yellow | `assets/models/chr_yellow.glb` | Oyuncu 3, sarı #F9AB00, aksesuar: anten |
| chr_green | `assets/models/chr_green.glb` | Oyuncu 4, yeşil #34A853, aksesuar: gözlük |
| blk_wall | `assets/models/blk_wall.glb` | Kırılmaz iç blok (sunucu kasası / klavye tuşu) |
| blk_border | `assets/models/blk_border.glb` | Kenar bloğu (aynı dil, farklı varyant) |
| blk_bug | `assets/models/blk_bug.glb` | Kırılabilir bug kutusu |
| blk_server | `assets/models/blk_server.glb` | Sudden death'te düşen sunucu kasası |
| bmb_commit | `assets/models/bmb_commit.glb` | Commit bombası; fitil ucu düğümü zorunlu (bkz. §5) |
| pwr_range | `assets/models/pwr_range.glb` | Range+ (bulut + sinyal halkası) |
| pwr_batch | `assets/models/pwr_batch.glb` | Batch+ (üst üste dosyalar) |
| pwr_cache | `assets/models/pwr_cache.glb` | Cache (şimşek) |
| pwr_push | `assets/models/pwr_push.glb` | Push (yukarı ok) |
| pwr_firewall | `assets/models/pwr_firewall.glb` | Firewall (kalkan) |
| pwr_deploy | `assets/models/pwr_deploy.glb` | Deploy (roket) |
| pwr_hotfix | `assets/models/pwr_hotfix.glb` | Hotfix, kötü (kırmızı yama) |
| arn_hackathon | `assets/arenas/arn_hackathon.tscn` | Hackathon Masası |
| arn_lab | `assets/arenas/arn_lab.tscn` | Kampüs Lab |
| vfx_fuse | `assets/vfx/vfx_fuse.tscn` | Fitil kıvılcımı (sürekli; bombaya eklenir) |
| vfx_explosion | `assets/vfx/vfx_explosion.tscn` | Ateş çizgileri + duman + parlama |
| vfx_crate_break | `assets/vfx/vfx_crate_break.tscn` | Kutu parçaları + piksel böcekler |
| vfx_powerup_spawn | `assets/vfx/vfx_powerup_spawn.tscn` | Güçlendirme doğuşu |
| vfx_eliminate | `assets/vfx/vfx_eliminate.tscn` | Ghost (yukarı uçan karakter) |
| vfx_confetti | `assets/vfx/vfx_confetti.tscn` | Tur sonu konfeti |
| vfx_shield | `assets/vfx/vfx_shield.tscn` | Firewall kalkanı (sürekli; oyuncuya eklenir) |
| vfx_server_drop | `assets/vfx/vfx_server_drop.tscn` | Sudden death kasa düşüşü tozu |
| ui_theme | `assets/ui/ui_theme.tres` | Godot `Theme` |
| ui_icons | `assets/ui/icons/ico_<ad>.png` | HUD simgeleri, 64×64, güçlendirme adlarıyla aynı (`ico_range.png` …) |
| thumb | `assets/ui/thumb.webp` | Vitrin kartı, 1280×720, ≤ 150 KB |

## 5. Düğüm adları (kod bunlara güvenir)

- **Karakter GLB:** kök altında en az bir `MeshInstance3D`. İsteğe bağlı düğümler:
  `Head` (Node3D; aksesuar + bakış için), `BombHand` (Node3D; bomba koyma anında efekt noktası).
  İsteğe bağlı `AnimationPlayer` içinde klipler: `idle`, `walk`, `place`, `eliminated`, `win`.
  **Klip yoksa kod prosedürel animasyon uygular** (zıplama, squash/stretch, sallanma). Neon rig/animasyon
  üretemiyorsa bu kabul edilebilir.
- **Oyuncu rengi:** her karakter kendi rengiyle gelir. Kod renk değiştirmez.
- **bmb_commit:** fitil ucunda `FuseTip` adlı `Node3D` zorunlu (vfx_fuse buraya eklenir). Gövde mesh'i
  `Body` adında olmalı (kod patlamadan önce bunu ölçekler ve emissive'ini artırır; malzeme
  `StandardMaterial3D` ve `emission_enabled = true` olmalı).
- **blk_bug:** gövde `Body` adında.
- **Arena sahnesi (`arn_*.tscn`):** kök `Node3D`. İçinde:
  - `Decor` (Node3D): masa, laptop, kupa vb. Arena alanının (x ∈ [-6.5, 6.5], z ∈ [-5.5, 5.5]) **dışında**.
  - `Floor` (Node3D): 13×11 zemin; üst yüzeyi y = 0.
  - `Sun` (DirectionalLight3D, gölgeli) ve `Env` (WorldEnvironment).
  - `CameraRig` (Marker3D): varsayılan kamera konumu ve bakışı. Kod kamerayı buradan alır.
  - Arena **bloklar içermez**; bloklar kodla, model dosyalarından yerleştirilir.

## 6. VFX sahne arayüzü

Her `vfx_*.tscn` kök düğümü bir script taşır ve şu arayüzü uygular (Neon yazar, `assets/vfx/` altında):

```gdscript
## Tek seferlik efektler (explosion, crate_break, powerup_spawn, eliminate, confetti, server_drop):
func play(ctx: Dictionary) -> void   # kendi kendini başlatır, bitince queue_free() eder
## Sürekli efektler (fuse, shield):
func play(ctx: Dictionary) -> void   # başlar, stop() çağrılana kadar sürer
func stop() -> void                   # söner ve queue_free() eder
```

`ctx` anahtarları (efekt hangisini kullanıyorsa):

| Anahtar | Tür | Anlam |
| --- | --- | --- |
| `cells` | `Array[Vector3]` | Patlamanın dünya konumları (merkez dahil) — explosion |
| `center` | `Vector3` | Efekt merkezi |
| `color` | `Color` | Oyuncu rengi — eliminate, confetti, shield |
| `kind` | `String` | Güçlendirme anahtarı (`range`, `batch` …) — powerup_spawn |
| `reduced` | `bool` | **Az efekt** açık: yanıp sönme/flaş yok, parçacık sayısı ≤ %40 |

Kamera sarsıntısını **efekt yapmaz**; kod `explosion_started` sinyaline göre yapar (Az efekt'te kapalı).
Efekt sahnesi oyun durumuna erişmez, global singleton'a dokunmaz.

## 7. Yer tutucu (greybox) kuralı

Sonnet'in kodu asset'leri **yalnızca** `Assets` autoload'u üzerinden ister:

```gdscript
Assets.model("chr_blue")        # -> Node3D (GLB varsa onu, yoksa greybox)
Assets.vfx("vfx_explosion")     # -> Node3D (sahne varsa onu, yoksa sessiz yer tutucu)
Assets.arena("arn_hackathon")   # -> Node3D
```

Dosya yoksa `Assets` aynı anahtarla, aynı düğüm adlarıyla (`Body`, `FuseTip`, `Head` …) bir greybox üretir.
Neon dosyayı sözleşmedeki yola koyduğu an greybox'ın yerini alır; sahnelerde ve kodda değişiklik gerekmez.

## 8. Kabul kontrolü (her görsel PR)

- [ ] Yol ve ad bu tabloyla birebir aynı.
- [ ] Üçgen ve doku bütçesi aşılmıyor (PR açıklamasında sayılar yazılı).
- [ ] Pivot taban ortası, +Y yukarı, karakter +Z'ye bakıyor.
- [ ] Zorunlu düğüm adları mevcut.
- [ ] Compatibility renderer'da (editörde Project → Renderer: Compatibility) ekran görüntüsü PR'da.
- [ ] Hiçbir Google ürün logosu, Android robotu veya mevcut oyun karakteri yok.
