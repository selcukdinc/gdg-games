#!/usr/bin/env python3
"""Site klasöründeki göreli bağlantıları kontrol eder.

Kontrol edilenler:
  - Tüm .html dosyalarında href / src / poster değerleri. Göreli yolların
    hedef dosyası (veya klasördeyse index.html'i) var olmalı.
  - site/games.json içindeki her kaydın "thumbnail" ve "path" alanları.
  - Mutlak "/..." yolları HATA sayılır: site /GDG-Games/ gibi bir alt yolda
    da çalışmalı, bu yüzden tüm yollar göreli olmalı.

Atlananlar: http(s)://, //, mailto:, tel:, data:, javascript: gibi dış
bağlantılar ve yalnızca #parça içeren bağlantılar.

Kullanım:
  python3 tools/check_links.py site

Çıkış kodu:
  0 — hata yok
  1 — en az bir hata bulundu
  2 — site klasörü bulunamadı
"""

import argparse
import json
import os
import re
import sys
from html.parser import HTMLParser

URL_ATTRS = {"href", "src", "poster"}
SCHEME_RE = re.compile(r"^[a-zA-Z][a-zA-Z0-9+.\-]*:")
SKIP_DIRS = {".git", ".wrangler", "node_modules"}


class RefCollector(HTMLParser):
    """HTML içindeki URL taşıyan öznitelikleri toplar."""

    def __init__(self):
        super().__init__()
        self.refs = []  # (satır, etiket, öznitelik, değer)

    def handle_starttag(self, tag, attrs):
        line, _col = self.getpos()
        for name, value in attrs:
            if name in URL_ATTRS and value is not None:
                self.refs.append((line, tag, name, value))


def is_external_or_anchor(value):
    v = value.strip()
    return v == "" or v.startswith("#") or v.startswith("//") or bool(SCHEME_RE.match(v))


def check_ref(site_root, base_dir, value):
    """Tek bir yolu denetler. Hata metnini ya da None döndürür."""
    v = value.strip()
    if is_external_or_anchor(v):
        return None
    if v.startswith("/"):
        return "mutlak yol (\"/...\") kullanılmış; alt yollarda kırılır, göreli yol kullanın"

    rel = v.split("#", 1)[0].split("?", 1)[0]
    target = os.path.normpath(os.path.join(base_dir, rel))
    root = os.path.normpath(site_root)
    if target != root and not target.startswith(root + os.sep):
        return "site klasörünün dışına çıkıyor"

    if rel == "" or rel.endswith("/") or os.path.isdir(target):
        target = os.path.join(target, "index.html")
    if os.path.isfile(target):
        return None
    return f"hedef bulunamadı: {os.path.relpath(target, root)}"


def iter_html_files(site_root):
    for dirpath, dirnames, filenames in os.walk(site_root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS and not d.startswith(".")]
        for name in sorted(filenames):
            if name.endswith(".html"):
                yield os.path.join(dirpath, name)


def check_html(site_root):
    errors = []
    checked = 0
    for html_path in iter_html_files(site_root):
        with open(html_path, encoding="utf-8", errors="replace") as fh:
            parser = RefCollector()
            parser.feed(fh.read())
        for line, tag, attr, value in parser.refs:
            if is_external_or_anchor(value):
                continue
            checked += 1
            problem = check_ref(site_root, os.path.dirname(html_path), value)
            if problem:
                rel = os.path.relpath(html_path, site_root)
                errors.append(f"{rel}:{line} <{tag} {attr}=\"{value}\">: {problem}")
    return errors, checked


def check_games_json(site_root):
    errors = []
    checked = 0
    games_path = os.path.join(site_root, "games.json")
    if not os.path.isfile(games_path):
        return [f"games.json bulunamadı: {games_path}"], 0
    try:
        with open(games_path, encoding="utf-8") as fh:
            games = json.load(fh)
    except json.JSONDecodeError as exc:
        return [f"games.json geçerli JSON değil: {exc}"], 0
    if not isinstance(games, list):
        return ["games.json bir dizi (list) olmalı"], 0

    for index, game in enumerate(games):
        slug = game.get("slug", f"#{index}") if isinstance(game, dict) else f"#{index}"
        if not isinstance(game, dict):
            errors.append(f"games.json [{index}]: kayıt bir nesne olmalı")
            continue
        for field in ("thumbnail", "path"):
            value = game.get(field)
            if value is None:
                errors.append(f"games.json [{slug}]: \"{field}\" alanı yok")
                continue
            checked += 1
            problem = check_ref(site_root, site_root, value)
            if problem:
                errors.append(f"games.json [{slug}] \"{field}\"=\"{value}\": {problem}")
    return errors, checked


def main():
    parser = argparse.ArgumentParser(
        description="Site klasöründe göreli href/src ve games.json yollarını kontrol eder."
    )
    parser.add_argument("site", help="Site klasörü (ör. site)")
    args = parser.parse_args()

    if not os.path.isdir(args.site):
        print(f"HATA: site klasörü bulunamadı: {args.site}", file=sys.stderr)
        return 2

    html_errors, html_checked = check_html(args.site)
    json_errors, json_checked = check_games_json(args.site)
    errors = html_errors + json_errors

    print(f"HTML bağlantıları denetlendi : {html_checked}")
    print(f"games.json yolları denetlendi: {json_checked}")
    print(f"Hata sayısı                  : {len(errors)}")
    if errors:
        print()
        print("HATALAR:")
        for error in errors:
            print(f"  - {error}")
        return 1

    print("GEÇTİ: kırık bağlantı yok.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
