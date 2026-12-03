#!/usr/bin/env python3
"""Godot web çıktısındaki index.* dosyalarını içerik özetli adlara taşır (önbellek kırma).

Neden: index.wasm/index.pck tarayıcıda önbellekte kalıp yeni index.js ile karışınca
"_emscripten_stack_alloc is not a function" ile oyun açılmıyordu (mobil, 2026-12-03).
Her sürümde dosya adları değişir; index.html her açılışta yeniden doğrulanır.

Kullanım: tools/hash_web_assets.py build/site/games/<slug>
"""
import hashlib
import os
import sys

d = sys.argv[1]
html_path = os.path.join(d, "index.html")
h = hashlib.sha256()
for name in ("index.js", "index.wasm", "index.pck"):
    with open(os.path.join(d, name), "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
tag = "index-" + h.hexdigest()[:10]

html = open(html_path, encoding="utf-8").read()
renamed = []
for name in sorted(os.listdir(d)):
    if name.startswith("index.") and name != "index.html":
        new = tag + name[len("index"):]
        os.rename(os.path.join(d, name), os.path.join(d, new))
        html = html.replace('"' + name + '"', '"' + new + '"')
        renamed.append((name, new))

if '"executable":"index"' not in html:
    sys.exit("index.html içinde \"executable\":\"index\" bulunamadı")
html = html.replace('"executable":"index"', '"executable":"%s"' % tag)
open(html_path, "w", encoding="utf-8").write(html)

for old, new in renamed:
    if ('"' + old + '"') in html:
        sys.exit("index.html hâlâ eski ada başvuruyor: " + old)
print("önbellek kırma: %s (%d dosya)" % (tag, len(renamed)))
