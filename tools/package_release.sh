#!/usr/bin/env bash
# release.yml ile aynı zip: build/<slug>-web.zip, kökte games/<slug>/ (export + thumb.webp + game.json).
#
# Kullanım: tools/package_release.sh [--no-build] [--upload vX.Y.Z]
#   --no-build        build/site/ hazırsa tools/build_site.sh çalıştırma
#   --upload vX.Y.Z   zip'leri `gh release create vX.Y.Z` ile yükle (yalnızca bu bayrakla; varsayılan sadece zip üretir)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
BUILD=1; TAG=""
while [ $# -gt 0 ]; do
	case "$1" in
		--no-build) BUILD=0 ;;
		--upload) shift; TAG="${1:?--upload için sürüm etiketi gerekli (ör. v1.0.0)}" ;;
		*) echo "Bilinmeyen argüman: $1" >&2; exit 2 ;;
	esac
	shift
done
[ "$BUILD" = 1 ] && tools/build_site.sh

SITE=build/site
STAGE=build/release-stage
shopt -s nullglob
zips=()
for d in "$SITE"/games/*/; do
	slug="$(basename "$d")"
	rm -rf "$STAGE" && mkdir -p "$STAGE/games/$slug"
	cp -R "$d." "$STAGE/games/$slug/"
	zip="$ROOT/build/${slug}-web.zip"
	rm -f "$zip"
	(cd "$STAGE" && zip -qr "$zip" games)
	unzip -l "$zip" | grep -q "games/${slug}/game.json" || { echo "zip içinde game.json yok: $zip" >&2; exit 1; }
	zips+=("$zip")
done
rm -rf "$STAGE"
[ ${#zips[@]} -gt 0 ] || { echo "build/site/games/ altında oyun yok" >&2; exit 1; }
ls -l "${zips[@]}"

if [ -n "$TAG" ]; then
	gh release create "$TAG" "${zips[@]}" --generate-notes
	echo "Release oluşturuldu: $TAG"
fi
