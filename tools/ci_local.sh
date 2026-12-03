#!/usr/bin/env bash
# Yerel CI: .github/workflows/build.yml adımlarının tek komutluk karşılığı. GitHub Actions kapalıyken
# birleştirmeden önce çalıştırılır (README "CI" bölümü). İlk hatada durur, sonunda özet yazar.
#
# Kullanım: sh tools/ci_local.sh [--quick]
#   (varsayılan) tam mod: GUT → tools/build_site.sh (export, games.json, boyut, link) → smoke (yerel sunucu)
#   --quick      yalnız: GUT, games.json --check; boyut ve link YALNIZ mevcut build/ çıktısı varsa; export ve smoke yok
#   GODOT=<ikili>             Godot yolu (varsayılan: godot)
#   GODOT_WEB_TEMPLATE=<zip>  özel web şablonu; export_web.sh kullanır (tam modda)
#   SMOKE_PORT=<port>         yerel smoke sunucu portu (varsayılan: 8765)
if [ -z "${BASH_VERSION:-}" ]; then exec bash "$0" "$@"; fi   # `sh` ile de çalışsın
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

QUICK=0
case "${1:-}" in
	--quick) QUICK=1 ;;
	"") ;;
	*) echo "Kullanım: sh tools/ci_local.sh [--quick]" >&2; exit 2 ;;
esac

export GODOT="${GODOT:-godot}"
PORT="${SMOKE_PORT:-8765}"
SERVER_PID=""
STEP="(başlangıç)"
STEP_T=$SECONDS
T0=$SECONDS
SUMMARY=()

summary() {
	local mode="tam"; [ "$QUICK" = 1 ] && mode="quick"
	echo
	echo "=== ÖZET ($mode) — toplam $((SECONDS - T0)) sn ==="
	for line in ${SUMMARY[@]+"${SUMMARY[@]}"}; do echo "  $line"; done
}

on_err() {
	local rc=$?
	SUMMARY+=("FAIL  $STEP ($((SECONDS - STEP_T)) sn, çıkış $rc)")
	summary
	echo "BAŞARISIZ: $STEP" >&2
	exit "$rc"
}

cleanup() {
	if [ -n "$SERVER_PID" ]; then kill "$SERVER_PID" 2>/dev/null || true; fi
}

trap on_err ERR
trap cleanup EXIT

begin() { STEP="$1"; STEP_T=$SECONDS; echo; echo "══ $1"; }
pass()  { SUMMARY+=("PASS  $STEP ($((SECONDS - STEP_T)) sn)"); }
skip()  { SUMMARY+=("SKIP  $STEP — $1"); echo "::notice::$STEP atlandı: $1"; }

# ── 1. GUT testleri (build.yml ile aynı: önce --import, sonra gut_cmdln -gexit) ──
begin "GUT testleri"
gut_ran=0
for proj in games/*/; do
	proj="${proj%/}"
	[ -f "$proj/project.godot" ] || continue
	if [ -d "$proj/addons/gut" ] && [ -d "$proj/tests" ] && [ -n "$(ls -A "$proj/tests" 2>/dev/null)" ]; then
		echo "-- $proj"
		"$GODOT" --headless --path "$proj" --import || true
		"$GODOT" --headless --path "$proj" -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
		gut_ran=1
	else
		echo "   $proj için GUT/test yok, atlandı"
	fi
done
if [ "$gut_ran" = 1 ]; then pass; else skip "test içeren proje yok"; fi

# ── 2. games.json tutarlılığı (kaynak games/*/game.json ↔ site/games.json) ──
begin "games.json --check"
python3 tools/build_games_json.py --check
python3 tools/test_build_games_json.py   # sürüm tek kaynak (T-63)
pass

if [ "$QUICK" = 1 ]; then
	# ── 3q. Boyut: yalnız mevcut export çıktısı (build/web/<slug>) ──
	begin "boyut (build/web, mevcut çıktı)"
	found=0
	for d in build/web/*/; do
		[ -d "$d" ] || continue
		found=1
		python3 tools/check_size.py "${d%/}"
	done
	if [ "$found" = 1 ]; then pass; else skip "build/web yok; tam modda export edilir"; fi

	# ── 4q. Link: yalnız mevcut site paketi (build/site) ──
	begin "bağlantılar (build/site, mevcut paket)"
	if [ -f build/site/index.html ]; then
		python3 tools/check_links.py build/site
		pass
	else
		skip "build/site yok; tam modda üretilir"
	fi
else
	# ── 3. Site paketi: export + games.json + boyut + link (build_site.sh; GODOT_WEB_TEMPLATE ortamdan geçer) ──
	begin "site derle (export, games.json, boyut, link)"
	tools/build_site.sh
	pass

	# ── 4. Smoke: build/site yerel sunucuda, Playwright (başlatma düğmesi: web_shell.html #play) ──
	begin "smoke (yerel sunucu, port $PORT)"
	python3 tools/serve_subpath.py --dir build/site --port "$PORT" >/dev/null 2>&1 &
	SERVER_PID=$!
	up=0
	for _ in $(seq 1 40); do
		if curl -sf -o /dev/null "http://127.0.0.1:$PORT/"; then up=1; break; fi
		sleep 0.25
	done
	if [ "$up" != 1 ]; then
		echo "yerel sunucu $PORT üzerinde açılmadı" >&2
		false
	fi
	python3 tools/smoke_web.py --root "http://127.0.0.1:$PORT/" --timeout 15 --load-timeout 240 \
		--json build/smoke.json
	pass
fi

summary
echo
echo "TAMAM: ci_local ($( [ "$QUICK" = 1 ] && echo quick || echo tam ))"
