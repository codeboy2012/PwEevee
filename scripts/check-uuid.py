#!/usr/bin/env python3
"""Fails when any Mach-O in an IPA has no LC_UUID.

Current iOS refuses to load such an image, even through a weak load, and reports
"missing LC_UUID load command". The Live Activity and Open in Spotify extensions
used to be linked with -Wl,-no_uuid, so this is the last gate before the IPA ships.
"""
import struct
import sys
import zipfile

LC_UUID = 0x1B
THIN64 = 0xFEEDFACF
FAT = 0xCAFEBABE
FAT64 = 0xCAFEBABF


def thin_has_uuid(blob):
    if len(blob) < 32:
        return None
    if struct.unpack_from("<I", blob, 0)[0] != THIN64:
        return None
    ncmds, sizeofcmds = struct.unpack_from("<II", blob, 16)
    off = 32
    end = min(len(blob), 32 + sizeofcmds)
    for _ in range(ncmds):
        if off + 8 > end:
            return False
        cmd, cmdsize = struct.unpack_from("<II", blob, off)
        if cmd == LC_UUID:
            return True
        if cmdsize < 8:
            return False
        off += cmdsize
    return False


def fat_has_uuid(blob):
    magic = struct.unpack_from(">I", blob, 0)[0]
    width = 32 if magic == FAT64 else 20
    count = struct.unpack_from(">I", blob, 4)[0]
    off = 8
    for _ in range(count):
        if off + width > len(blob):
            return False
        if magic == FAT64:
            _, _, offset, size = struct.unpack_from(">iiQQ", blob, off)[0:4]
        else:
            _, _, offset, size = struct.unpack_from(">iiII", blob, off)[0:4]
        if thin_has_uuid(blob[offset:offset + size]) is False:
            return False
        off += width
    return True


def main(path):
    missing = []
    checked = 0
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            if info.is_dir() or info.file_size < 32:
                continue
            with z.open(info) as f:
                head = f.read(32)
            if len(head) < 8:
                continue
            le = struct.unpack_from("<I", head, 0)[0]
            be = struct.unpack_from(">I", head, 0)[0]
            if le == THIN64:
                with z.open(info) as f:
                    hdr = f.read(32)
                    sizeofcmds = struct.unpack_from("<II", hdr, 16)[1]
                    result = thin_has_uuid(hdr + f.read(sizeofcmds))
            elif be in (FAT, FAT64):
                with z.open(info) as f:
                    result = fat_has_uuid(f.read())
            else:
                continue
            if result is None:
                continue
            checked += 1
            if not result:
                missing.append(f"{info.filename} ({info.file_size} bytes)")
    for item in missing:
        print(f"    NO UUID: {item}")
    print(f"    {checked} Mach-O images, {len(missing)} without LC_UUID")
    return 1 if missing else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: check-uuid.py <ipa>")
    sys.exit(main(sys.argv[1]))
