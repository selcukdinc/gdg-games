#!/usr/bin/env bash
# CI build.yml ile aynı adımlar (tek doğruluk kaynağı). Çıktı: build/site/ (yayına hazır statik site).
#
# Kullanım: tools/build_site.sh [--skip-export]
#   GODOT=<ikili>                  Godot yolu (varsayılan: godot)
#   GODOT_WEB_TEMPLATE=<zip>       özel web şablonu (T-05a); yoksa kurulu hazır şablon kullanılır
#   --skip-export                  var olan build/web/<slug>/ çıktısını kullan (export'u atla)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
SKIP_EXPORT=0
[ "${1:-}" = "--skip-export" ] && SKIP_EXPORT=1

OUT=build/site
rm -rf "$OUT"
mkdir -p "$OUT"
# site/ kopyası (elle konmuş eski oyun çıktıları hariç; oyunlar aşağıda yerleştirilir)
cp -R site/. "$OUT/"
find "$OUT/games" -mindepth 1 -maxdepth 1 ! -name '.gitkeep' -exec rm -rf {} +

shopt -s nullglob
games=0
for proj in games/*/; do
	slug="$(basename "$proj")"
	[ -f "$proj/project.godot" ] || continue
	games=$((games + 1))
	if [ "$SKIP_EXPORT" = 0 ]; then
		tools/export_web.sh "$slug"      # SCRIPT ERROR denetimi script içinde
	else
		[ -s "build/web/$slug/index.wasm" ] || { echo "--skip-export için build/web/$slug yok" >&2; exit 1; }
	fi
	dest="$OUT/games/$slug"
	mkdir -p "$dest"
	cp -R "build/web/$slug/." "$dest/"
	python3 tools/hash_web_assets.py "$dest"   # index.* → index-<özet>.* (eski wasm önbelleği + yeni js karışmasın)
	cp "$proj/game.json" "$dest/game.json"
	if [ -f "$proj/thumb.webp" ]; then cp "$proj/thumb.webp" "$dest/thumb.webp"
	else echo "::warning::$slug için thumb.webp yok (T-31 gelene kadar beklenen)"; fi
done
[ "$games" -gt 0 ] || { echo "games/ altında proje yok" >&2; exit 1; }

python3 tools/build_games_json.py --out "$OUT/games.json"

for d in "$OUT"/games/*/; do python3 tools/check_size.py "${d%/}"; done

# thumb.webp yokken thumbnail hatası beklenir: o durumda uyarı, aksi halde sıkı.
missing=0
for d in "$OUT"/games/*/; do [ -f "$d/thumb.webp" ] || missing=1; done
if [ "$missing" = 1 ]; then
	python3 tools/check_links.py "$OUT" || echo "::warning::check_links hata verdi (thumb.webp eksik olabilir), thumb gelene kadar uyarı"
else
	python3 tools/check_links.py "$OUT"
fi
echo "Tamam: $ROOT/$OUT"
