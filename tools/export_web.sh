#!/usr/bin/env bash
# Headless web export. Kullanım: tools/export_web.sh [oyun-slug]   (varsayılan: bug-bash-arena)
# Çıktı: build/web/<slug>/ (gitignore'da). GODOT ortam değişkeniyle ikili değiştirilebilir.
set -euo pipefail

SLUG="${1:-bug-bash-arena}"
GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT/games/$SLUG"
OUT="$ROOT/build/web/$SLUG"

[ -f "$PROJECT/project.godot" ] || { echo "Proje yok: $PROJECT" >&2; exit 1; }
rm -rf "$OUT"
mkdir -p "$OUT"

# İlk çalıştırmada .godot/ önbelleği ve import gerekir.
"$GODOT" --headless --path "$PROJECT" --import || true
LOG="$(mktemp)"
"$GODOT" --headless --path "$PROJECT" --export-release Web "$OUT/index.html" 2>&1 | tee "$LOG"
# Godot script derleme hatasında da çıkış kodu 0 döner; günlükten yakala.
if grep -qE "SCRIPT ERROR|Parse error|Failed to (load|create)" "$LOG"; then
	echo "Export günlüğünde script hatası var." >&2; rm -f "$LOG"; exit 1
fi
rm -f "$LOG"

# Godot hatayı bazen 0 döndürerek geçer; çıktıyı doğrula.
for f in index.html index.js index.wasm index.pck; do
	[ -s "$OUT/$f" ] || { echo "Eksik çıktı: $f" >&2; exit 1; }
done
echo "Tamam: $OUT"
ls -l "$OUT"
