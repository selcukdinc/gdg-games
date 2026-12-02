#!/usr/bin/env bash
# Yerelden Cloudflare Workers statik varlıkları yayını (CI deploy.yml ile aynı komutlar). ADR-0004.
#
# Kullanım:
#   tools/deploy_local.sh --preview <ad>   önizleme: `wrangler versions upload --preview-alias <ad>`, URL'yi yazdırır
#   tools/deploy_local.sh --production     ANA YAYIN: `wrangler deploy` (games.selcukdinc.dev). Bilerek açık bayrak ister.
#   --skip-export                          build_site.sh'a iletilir (var olan build/web çıktısını kullan)
# WORKERS_SUBDOMAIN=<hesap>  önizleme URL'sini wrangler yazdırmazsa kurmak için (<alias>-gdg-games.<hesap>.workers.dev).
# Kimlik: `npx wrangler login` veya CLOUDFLARE_API_TOKEN + CLOUDFLARE_ACCOUNT_ID.
# Varlıklar build/site (wrangler.jsonc'deki ./site, --assets ile geçersiz kılınır).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
MODE=""; ALIAS=""; BUILD_ARGS=()
while [ $# -gt 0 ]; do
	case "$1" in
		--preview) MODE=preview; shift; ALIAS="${1:?--preview için ad gerekli}" ;;
		--production) MODE=production ;;
		--skip-export) BUILD_ARGS+=(--skip-export) ;;
		*) echo "Bilinmeyen argüman: $1" >&2; exit 2 ;;
	esac
	shift
done
[ -n "$MODE" ] || { echo "--preview <ad> veya --production gerekli" >&2; exit 2; }
[[ "$ALIAS" =~ ^[a-z0-9][a-z0-9-]*$ ]] || [ "$MODE" != preview ] || { echo "Alias küçük harf/rakam/tire olmalı: $ALIAS" >&2; exit 2; }

tools/build_site.sh ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"}

WRANGLER=(npx --yes wrangler@4)
LOG="$(mktemp)"; trap 'rm -f "$LOG"' EXIT
if [ "$MODE" = preview ]; then
	"${WRANGLER[@]}" versions upload --assets build/site --preview-alias "$ALIAS" 2>&1 | tee "$LOG"
	url="$(grep -oiE 'Alias URL:[[:space:]]*https://[^[:space:]]+' "$LOG" | head -1 | grep -oE 'https://.*' || true)"
	[ -n "$url" ] || url="$(grep -oiE 'Version Preview URL:[[:space:]]*https://[^[:space:]]+' "$LOG" | head -1 | grep -oE 'https://.*' || true)"
	[ -n "$url" ] || url="$(grep -oE 'https://[^[:space:]]+\.workers\.dev[^[:space:]]*' "$LOG" | head -1 || true)"
	# wrangler 4.170 önizleme URL'sini yazdırmıyor olabilir: hesabın workers.dev alt alan adı verilirse URL kurulur
	# (ADR-0004: https://<alias>-<worker>.<hesap>.workers.dev). WORKERS_SUBDOMAIN=<hesap>
	if [ -z "$url" ] && [ -n "${WORKERS_SUBDOMAIN:-}" ]; then
		url="https://${ALIAS}-gdg-games.${WORKERS_SUBDOMAIN}.workers.dev"
	fi
	echo "ÖNİZLEME URL: ${url:-bulunamadı (wrangler yazdırmadı; WORKERS_SUBDOMAIN=<hesap> ver)}"
else
	"${WRANGLER[@]}" deploy --assets build/site
fi
