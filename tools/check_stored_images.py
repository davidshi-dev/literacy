#!/usr/bin/env python3
"""List every image the app stored (files, and blobs inside its SQLite stores) and fail if any is
larger than a crop: 600 px on the long side. Used by tools/test.sh for "no full screenshots
are ever stored".

    tools/check_stored_images.py <container> [<container> ...]    # the app's data and group containers
"""
import sqlite3
import struct
import sys
from pathlib import Path

LIMIT = 600


def dimensions(data: bytes):
    # SwiftData prefixes an inline blob with one flag byte.
    return _dimensions(data) or _dimensions(data[1:])


def _dimensions(data: bytes):
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", data[16:24])
    if data[:2] == b"\xff\xd8":
        i = 2
        while i + 9 < len(data):
            if data[i] != 0xFF:
                i += 1
                continue
            marker = data[i + 1]
            if marker in (0xC0, 0xC1, 0xC2):
                h, w = struct.unpack(">HH", data[i + 5:i + 9])
                return w, h
            i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    return None


def blobs(path: Path):
    try:
        db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
        for (table,) in db.execute("select name from sqlite_master where type='table'"):
            columns = [c[1] for c in db.execute(f'pragma table_info("{table}")')]
            for column in columns:
                for (value,) in db.execute(f'select "{column}" from "{table}" where typeof("{column}")=\'blob\''):
                    yield f"{path.name}:{table}.{column}", value
    except sqlite3.Error:
        return


def main(roots: list[Path]) -> int:
    found = []
    for root, path in ((r, p) for r in roots for p in r.rglob("*")):
        if not path.is_file() or path.stat().st_size < 1024:
            continue
        head = path.read_bytes()
        if (size := dimensions(head)):
            found.append((str(path.relative_to(root)), size))
        elif head[:15] == b"SQLite format 3":
            found += [(where, size) for where, value in blobs(path) if (size := dimensions(value))]
    big = [(where, size) for where, size in found if max(size) > LIMIT]
    for where, size in big:
        print(f"full-size image stored: {where} {size[0]}x{size[1]}")
    if found and not big:
        print(f"Stored-image check passed: {len(found)} stored images, all {LIMIT} px or less")
        return 0
    print(f"Stored-image check failed: {len(found)} stored images, {len(big)} over {LIMIT} px")
    return 1


if __name__ == "__main__":
    sys.exit(main([Path(a) for a in sys.argv[1:]]))
