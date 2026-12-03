#!/usr/bin/env python3
"""games/*/game.json dosyalarından site/games.json üretir.

- Her games/<slug>/game.json bir oyun kaydıdır. Dosyanın içindeki "slug"
  klasör adıyla aynı olmalıdır.
- Çıktı, slug'a göre sıralı bir JSON dizisidir.
- Zorunlu alanlar Şef Görev Belgesi Bölüm 3'te tanımlıdır. Ek alanlar
  (desc, category, emoji, accent, controls, lang, license ...) olduğu gibi
  çıktıya taşınır.

Kullanım:
  python3 tools/build_games_json.py                 # site/games.json yazar
  python3 tools/build_games_json.py --check         # yazmaz, mevcut dosyayla karşılaştırır
  python3 tools/build_games_json.py --root /yol/repo --out /tmp/x.json

Çıkış kodu:
  0 — başarılı (--check ile: çıktı mevcut dosyayla aynı)
  1 — hata (geçersiz/eksik alan, slug uyuşmazlığı, --check farkı)
"""

import argparse
import glob
import json
import os
import re
import sys

# "version" Godot oyunlarında game.json'da TUTULMAZ: tek kaynak games/<slug>/project.godot application/config/version
# (oyun içi sürüm etiketi de bunu okur). Godot projesi olmayan oyunlarda game.json "version" zorunlu kalır.
GODOT_VERSION_RE = re.compile(r'^config/version="([^"]*)"\s*$', re.MULTILINE)
SOURCE_FIELD = "version"

REQUIRED_FIELDS = [
    "slug",
    "title",
    "tagline",
    "thumbnail",
    "path",
    "players",
    "modes",
    "engine",
    "authors",
    "tags",
]

DEFAULT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def godot_version(project_godot):
    """project.godot içindeki application/config/version değerini döndürür (yoksa None)."""
    with open(project_godot, encoding="utf-8") as fh:
        text = fh.read()
    m = re.search(r"^\[application\]\s*$(.*?)(?=^\[|\Z)", text, re.MULTILINE | re.DOTALL)
    section = m.group(1) if m else ""
    v = GODOT_VERSION_RE.search(section)
    return v.group(1) if v else None


def load_games(root, errors):
    games = []
    seen = {}
    pattern = os.path.join(root, "games", "*", "game.json")
    for path in sorted(glob.glob(pattern)):
        folder = os.path.basename(os.path.dirname(path))
        rel = os.path.relpath(path, root)
        try:
            with open(path, encoding="utf-8") as fh:
                game = json.load(fh)
        except json.JSONDecodeError as exc:
            errors.append(f"{rel}: geçersiz JSON: {exc}")
            continue
        if not isinstance(game, dict):
            errors.append(f"{rel}: kök öğe bir nesne olmalı")
            continue

        missing = [field for field in REQUIRED_FIELDS if field not in game]
        if missing:
            errors.append(f"{rel}: eksik alan(lar): {', '.join(missing)}")
            continue
        project_godot = os.path.join(os.path.dirname(path), "project.godot")
        if os.path.isfile(project_godot):
            source = godot_version(project_godot)
            if not source:
                errors.append(f"{os.path.relpath(project_godot, root)}: application/config/version bulunamadı (sürümün tek kaynağı)")
                continue
            if SOURCE_FIELD in game and game[SOURCE_FIELD] != source:
                errors.append(f"{rel}: \"version\" ({game[SOURCE_FIELD]}) project.godot ({source}) ile çelişiyor; "
                              f"game.json'dan \"version\" alanını silin (sürüm tek kaynaktan gelir)")
                continue
            game[SOURCE_FIELD] = source
        elif SOURCE_FIELD not in game:
            errors.append(f"{rel}: eksik alan(lar): {SOURCE_FIELD} (Godot projesi yoksa game.json'da zorunlu)")
            continue
        if game["slug"] != folder:
            errors.append(f"{rel}: slug \"{game['slug']}\" klasör adıyla (\"{folder}\") aynı olmalı")
            continue
        if game["slug"] in seen:
            errors.append(f"{rel}: slug tekrarlanıyor: \"{game['slug']}\"")
            continue

        seen[game["slug"]] = rel
        games.append(game)

    games.sort(key=lambda g: g["slug"])
    return games


def render(games):
    return json.dumps(games, ensure_ascii=False, indent=2) + "\n"


def main():
    parser = argparse.ArgumentParser(
        description="games/*/game.json dosyalarından site/games.json üretir."
    )
    parser.add_argument(
        "--root",
        default=DEFAULT_ROOT,
        help="Repo kök klasörü (varsayılan: bu scriptin bulunduğu repo)",
    )
    parser.add_argument(
        "--out",
        default=None,
        help="Çıktı dosyası (varsayılan: <root>/site/games.json)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Dosya yazmadan, üretilecek içeriğin mevcut dosyayla aynı olup olmadığını kontrol et",
    )
    args = parser.parse_args()

    out_path = args.out or os.path.join(args.root, "site", "games.json")

    errors = []
    games = load_games(args.root, errors)
    if errors:
        print("HATA: oyun kayıtları geçersiz:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1

    content = render(games)

    if args.check:
        try:
            with open(out_path, encoding="utf-8") as fh:
                current = fh.read()
        except FileNotFoundError:
            print(f"FARK: {out_path} yok; önce 'python3 tools/build_games_json.py' çalıştırın.",
                  file=sys.stderr)
            return 1
        if current != content:
            print(f"FARK: {out_path} güncel değil; 'python3 tools/build_games_json.py' çalıştırın.",
                  file=sys.stderr)
            return 1
        print(f"TAMAM: {out_path} güncel ({len(games)} oyun).")
        return 0

    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(content)
    print(f"YAZILDI: {out_path} ({len(games)} oyun).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
