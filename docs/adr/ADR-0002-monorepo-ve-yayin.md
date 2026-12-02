# ADR-0002 — Monorepo, statik vitrin ve yayın

Durum: Kabul edildi · 2026-12-02 · Opus

## Karar
- Tek açık repo (`selcukdinc/gdg-games`): `site/` build adımsız statik vitrin, `games/<slug>/` Godot projeleri.
- Export çıktıları commit'lenmez. GitHub Actions export eder, `site/games/<slug>/` altına koyar,
  `site/games.json`'ı `games/*/game.json`'lardan üretir, boyut/link kontrolü yapar, Cloudflare Pages'e yollar.
- Kart verisi Talha'nın sitesindeki `GAMES` dizisinin alanlarını (`title, desc, category, emoji, url, accent,
  image`) da taşır; böylece kayıt onun sitesine dönüştürülmeden kopyalanabilir (bkz. docs/INTEGRATION.md).
- Tüm yollar görecelidir; site `/`, `/GDG-Games/`, `/games/` altında değişmeden çalışır.

## Talha'nın sitesi (referans)
https://tkara0.github.io/GDG-Games/ — tek `index.html`, CSS ve JS gömülü, Google Fonts (Press Start 2P, Roboto).
Kopyası: `docs/reference/talha-site/`. Repo dışarıdan görünmüyor; kaynak yayınlanan sayfadan alındı.
Bizim sitemizde yazı tipleri yerel (`site/assets/fonts/`), dış bağımlılık yok.

> **Güncelleme:** Yayın hedefi ADR-0004 ile Cloudflare Workers statik varlıkları olarak değişti; görev belgesindeki `wrangler pages deploy` yerine `wrangler deploy` kullanılır.
