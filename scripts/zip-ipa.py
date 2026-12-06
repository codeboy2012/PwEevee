#!/usr/bin/env python3
"""Pack an unpacked IPA tree into a reproducible .ipa.

`zip -r` records each file's current modification time and walks the directory in whatever order the
filesystem returns.  Two builds of the same source then differ even when every byte inside the payload
is identical.  This writer uses one fixed timestamp, sorted paths and a fixed compression level, so the
archive is a function of the tree alone.

Usage: scripts/zip-ipa.py <directory containing Payload> <output.ipa>
"""
from __future__ import annotations

import argparse
import os
import stat
import zipfile
from pathlib import Path

# 1980-01-01 is the earliest timestamp the ZIP format can represent.  A fixed value keeps the bytes
# independent of when the build ran.
FIXED_DATE = (1980, 1, 1, 0, 0, 0)


def entries(root: Path):
    """Yield (path, archive name, is_dir) in a stable order, including empty directories."""
    for current, dirs, files in os.walk(root):
        dirs.sort()
        files.sort()
        current_path = Path(current)
        for name in dirs:
            path = current_path / name
            yield path, path.relative_to(root).as_posix() + "/", True
        for name in files:
            path = current_path / name
            yield path, path.relative_to(root).as_posix(), False


def write_entry(archive: zipfile.ZipFile, path: Path, name: str, is_dir: bool) -> None:
    info = zipfile.ZipInfo(name, date_time=FIXED_DATE)
    info.create_system = 3  # Unix, so the permission bits below are meaningful.
    info.external_attr = (stat.S_IMODE(path.stat().st_mode) & 0xFFFF) << 16
    if is_dir:
        info.external_attr |= 0x10  # MS-DOS directory flag.
        info.compress_type = zipfile.ZIP_STORED
        archive.writestr(info, b"")
        return
    info.compress_type = zipfile.ZIP_DEFLATED
    with path.open("rb") as source:
        archive.writestr(info, source.read(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)


def pack(source: Path, output: Path) -> None:
    payload = source / "Payload"
    if not payload.is_dir():
        raise SystemExit(f"{source} has no Payload directory")
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_name(output.name + ".tmp")
    if temporary.exists():
        temporary.unlink()
    with zipfile.ZipFile(temporary, "w", allowZip64=True) as archive:
        for path, name, is_dir in entries(source):
            write_entry(archive, path, name, is_dir)
    temporary.replace(output)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    pack(args.source.resolve(), args.output.resolve())


if __name__ == "__main__":
    main()
