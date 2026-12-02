# ADR-0001 — Godot sürümü, dil ve renderer

Durum: Kabul edildi · 2026-12-02 · Opus

## Karar
- Motor: **Godot 4.7.2-stable** (2 Aralık 2026 itibarıyla en güncel kararlı). CI'da `GODOT_VERSION=4.7.2` ve
  `GODOT_RELEASE=stable` olarak sabitlenir; sürüm yükseltme yeni bir ADR ile yapılır.
- Dil: **GDScript**. Godot 4'te C# web export'u desteklenmiyor.
- Renderer: **Compatibility (WebGL 2)**. Godot 4 web'de yalnızca bunu destekler; editör de bu renderer'la
  açılır ki görülen sonuç web'deki ile aynı olsun.
- Test: GUT (Godot Unit Test) `addons/gut` altında, CI'da headless.

## Sonuç
Forward+/Mobile'a özgü özellikler (SDFGI, SSR, volumetric fog vb.) kullanılmaz. Görsel kararlar ASSET_SPEC §2'de.
