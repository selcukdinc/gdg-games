# ADR-0003 — Web export ayarları

Durum: Kabul edildi · 2026-12-02 · Opus

## Karar
- **Thread support kapalı** (single-threaded). COOP/COEP gerekmez; Cloudflare, GitHub Pages ve başka bir sitedeki
  iframe'de ek ayar olmadan çalışır.
- GDExtension kapalı.
- **VRAM doku sıkıştırma kapalı**; dokular Lossy WebP (kalite 0.8) ile import edilir. Sebep: S3TC/ETC2 web'de
  tarayıcı/GPU'ya göre değişir ve indirme boyutunu artırır; oyunun dokuları küçük.
- `html/focus_canvas_on_start=true`, canvas resize policy "adaptive". Ok tuşları ve boşluğun üst sayfayı
  kaydırmasını engellemek için özel HTML kabuğunda `keydown` `preventDefault` (T-02'de Sonnet doğrular).
- Boyut stratejisi (özel şablon mu, R2 mi) T-02 ölçümünden sonra ADR-0004'te kesinleşir.
