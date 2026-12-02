#!/usr/bin/env python3
"""site/ klasörünü hem "/" hem "/GDG-Games/" altında sunan küçük yerel sunucu (yalnızca standart kütüphane).

Amaç: sitenin ve oyun sayfalarının alt yolda da çalıştığını yerelde denemek.
Tek bir port üzerinden iki yol da aynı içeriği verir:
  http://localhost:8000/                 -> site/
  http://localhost:8000/GDG-Games/       -> site/   (alt yol)
  http://localhost:8000/GDG-Games/games/bug-bash-arena/  -> site/games/bug-bash-arena/

Kullanım:
  python3 tools/serve_subpath.py                 # site/ , port 8000, önek /GDG-Games/
  python3 tools/serve_subpath.py --dir site --port 8000 --prefix /GDG-Games/

Durdurmak için Ctrl+C.
"""

import argparse
import http.server
import os
import sys
from urllib.parse import urlsplit

DEFAULT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "site")

# Godot web çıktısı için doğru MIME türleri (yerleşik tablo bunları içermeyebilir).
MIME_OVERRIDES = {
    ".wasm": "application/wasm",
    ".pck": "application/octet-stream",
    ".js": "text/javascript",
    ".mjs": "text/javascript",
    ".webp": "image/webp",
    ".ogg": "audio/ogg",
}


def make_handler(directory, prefix):
    class PrefixedHandler(http.server.SimpleHTTPRequestHandler):
        extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, **MIME_OVERRIDES}

        def __init__(self, *args, **kwargs):
            super().__init__(*args, directory=directory, **kwargs)

        def do_GET(self):
            self.path = self._strip_prefix(self.path)
            super().do_GET()

        def do_HEAD(self):
            self.path = self._strip_prefix(self.path)
            super().do_HEAD()

        def _strip_prefix(self, raw):
            parts = urlsplit(raw)
            path = parts.path
            bare = prefix.rstrip("/")
            if path == bare:
                path = "/"
            elif path.startswith(prefix):
                path = "/" + path[len(prefix):]
            return path + (("?" + parts.query) if parts.query else "")

        def log_message(self, fmt, *args):
            sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    return PrefixedHandler


def main():
    parser = argparse.ArgumentParser(
        description="site/ klasörünü hem / hem alt yol altında sunar (stdlib)."
    )
    parser.add_argument("--dir", default=DEFAULT_DIR, help="Sunulacak klasör (varsayılan: site/)")
    parser.add_argument("--port", type=int, default=8000, help="Port (varsayılan: 8000)")
    parser.add_argument("--prefix", default="/GDG-Games/", help="Alt yol öneki (varsayılan: /GDG-Games/)")
    parser.add_argument("--host", default="127.0.0.1", help="Bağlanılacak adres (varsayılan: 127.0.0.1)")
    args = parser.parse_args()

    directory = os.path.abspath(args.dir)
    if not os.path.isdir(directory):
        print(f"HATA: klasör bulunamadı: {directory}", file=sys.stderr)
        return 2

    prefix = args.prefix if args.prefix.startswith("/") else "/" + args.prefix
    if not prefix.endswith("/"):
        prefix += "/"

    handler = make_handler(directory, prefix)
    server = http.server.ThreadingHTTPServer((args.host, args.port), handler)
    print(f"Sunuluyor: {directory}")
    print(f"  http://{args.host}:{args.port}/")
    print(f"  http://{args.host}:{args.port}{prefix}")
    print("Durdurmak için Ctrl+C.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
