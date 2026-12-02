#!/usr/bin/env python3
"""Godot export klasörünün boyut bütçesini kontrol eder.

Kurallar (Şef Görev Belgesi, Bölüm 5):
  - Hiçbir dosya 25 MiB'ı geçemez.
  - Her .pck dosyası 15 MiB'ın altında olmalı.
  - Tüm dosyaların toplam gzip boyutu 20 MiB'ın altında olmalı.

Not: "MB" değerleri 1024 * 1024 bayt (MiB) olarak hesaplanır.
Cloudflare Pages'in 25 MiB sınırı da bu birimle ölçülür.

Kullanım:
  python3 tools/check_size.py site/games/bug-bash-arena

Çıkış kodu:
  0 — tüm kurallar geçti
  1 — en az bir kural aşıldı
  2 — klasör bulunamadı veya boş
"""

import argparse
import gzip
import io
import os
import sys

MIB = 1024 * 1024
MAX_FILE_BYTES = 25 * MIB
MAX_PCK_BYTES = 15 * MIB
MAX_GZIP_TOTAL_BYTES = 20 * MIB


def gzip_size(path):
    """Dosyanın en yüksek sıkıştırmayla gzip edilmiş boyutunu döndürür."""
    buf = io.BytesIO()
    with open(path, "rb") as src, gzip.GzipFile(
        fileobj=buf, mode="wb", compresslevel=9, mtime=0
    ) as gz:
        for chunk in iter(lambda: src.read(1 << 20), b""):
            gz.write(chunk)
    return buf.getbuffer().nbytes


def collect_files(root):
    """Klasör altındaki tüm dosyaları (göreli yol, mutlak yol) olarak döndürür."""
    found = []
    for dirpath, _dirnames, filenames in os.walk(root):
        for name in filenames:
            full = os.path.join(dirpath, name)
            found.append((os.path.relpath(full, root), full))
    return sorted(found)


def mib(num_bytes):
    return f"{num_bytes / MIB:.2f}"


def main():
    parser = argparse.ArgumentParser(
        description="Godot export klasörünün dosya ve gzip boyut bütçesini kontrol eder."
    )
    parser.add_argument("folder", help="Kontrol edilecek export klasörü (ör. site/games/bug-bash-arena)")
    args = parser.parse_args()

    if not os.path.isdir(args.folder):
        print(f"HATA: klasör bulunamadı: {args.folder}", file=sys.stderr)
        return 2

    files = collect_files(args.folder)
    if not files:
        print(f"HATA: klasör boş: {args.folder}", file=sys.stderr)
        return 2

    rows = []
    failures = []
    total_gzip = 0

    for rel, full in files:
        size = os.path.getsize(full)
        gz = gzip_size(full)
        total_gzip += gz
        problems = []
        if size > MAX_FILE_BYTES:
            problems.append("25 MiB sınırını aşıyor")
        if rel.endswith(".pck") and size >= MAX_PCK_BYTES:
            problems.append(".pck 15 MiB sınırını aşıyor")
        status = "TAMAM" if not problems else "AŞIM"
        rows.append((rel, size, gz, status))
        for problem in problems:
            failures.append(f"{rel}: {problem}")

    if total_gzip >= MAX_GZIP_TOTAL_BYTES:
        failures.append(f"toplam gzip boyutu 20 MiB sınırını aşıyor ({mib(total_gzip)} MiB)")

    name_width = max(len("Dosya"), max(len(r[0]) for r in rows))
    print(f"{'Dosya':<{name_width}}  {'Boyut (MiB)':>12}  {'gzip (MiB)':>10}  Durum")
    print("-" * (name_width + 40))
    for rel, size, gz, status in rows:
        print(f"{rel:<{name_width}}  {mib(size):>12}  {mib(gz):>10}  {status}")
    print("-" * (name_width + 40))
    print(f"{'TOPLAM (gzip)':<{name_width}}  {'':>12}  {mib(total_gzip):>10}  "
          f"sınır {mib(MAX_GZIP_TOTAL_BYTES)} MiB")
    print()

    if failures:
        print("BAŞARISIZ:")
        for failure in failures:
            print(f"  - {failure}")
        return 1

    print("GEÇTİ: tüm boyut kuralları sağlandı.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
