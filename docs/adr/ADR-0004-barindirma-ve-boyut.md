# ADR-0004 — Barındırma ve boyut stratejisi

Durum: Kabul edildi (boyut kısmı T-05a ölçümüyle kesinleşecek) · 2026-12-02 · Opus

## Barındırma
- Cloudflare'in güncel "Pages" modeli = **Workers statik varlıkları**. Proje/Worker adı `gdg-games`,
  config `wrangler.jsonc` (kökte), varlık klasörü `site/`. Yayın: `npx wrangler deploy`.
  PR önizlemesi: `npx wrangler versions upload --preview-alias pr-<no>` (URL: `pr-<no>-gdg-games.<hesap>.workers.dev`).
- Özel alan adı `games.selcukdinc.dev` `routes[].custom_domain` ile bağlandı (kullanıcı onayıyla, 2026-12-02).
- `site/_headers` desteklenir (frame-ancestors, wasm content-type, cache).
- Dosya başına sınır **25 MiB** (Pages ile aynı).

## Boyut
- T-02 ölçümü: hazır `web_nothreads_release` şablonunda `index.wasm` = 37,7 MiB → sınırı aşıyor.
- Yol 1 (tercih): modülleri kapatılmış, `optimize=size` özel şablon (`games/bug-bash-arena/custom.py`), CI'da bir kez
  derlenip cache'lenir (T-05a, T-26).
- Yol 2 (yedek): `.wasm` R2'de (`gdg-games-assets` bucket) barındırılır, kabuk oradan yükler.
- Karar kuralı: özel şablon `.wasm` < 24 MiB ise Yol 1; değilse Yol 2.

## Doğrulamalar ve notlar (Haiku review'u, PR #9)
- `_headers` canlıda doğrulandı (2026-12-02): `/games/*` yanıtında `content-security-policy: frame-ancestors ...` geliyor.
- `workers_dev: true` ve `preview_urls: true` **bilerek açık**: PR önizleme URL'leri (`pr-<no>-gdg-games.<hesap>.workers.dev`)
  bunlara bağlı. Ana adres yine `games.selcukdinc.dev`.
- Özel alan adı kullanıcının açık onayıyla şef tarafından `wrangler deploy` ile bağlandı (DNS kaydını Cloudflare otomatik açtı).
