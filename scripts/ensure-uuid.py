#!/usr/bin/env python3
"""Adds an LC_UUID to a thin 64-bit Mach-O that has none.

dyld on current iOS refuses to load an image without an LC_UUID, even for a weak
load, and says "missing LC_UUID load command". A Theos build linked with
-Wl,-no_uuid, or a prebuilt dylib from a project that used it, gives exactly that:
the file is in the bundle and signed, and dyld still drops it silently. This adds
the command in the free space before the first section. The signature is
invalidated; the caller signs the file again afterwards.
"""
import struct
import sys
import uuid

LC_UUID = 0x1B
LC_SEGMENT_64 = 0x19
LC_UUID_SIZE = 24


def main(path):
    with open(path, "r+b") as f:
        data = bytearray(f.read())
        if len(data) < 32:
            sys.exit(f"{path}: too small for a Mach-O header")
        magic, _, _, _, ncmds, sizeofcmds, _, _ = struct.unpack_from("<IiiIIIII", data, 0)
        if magic != 0xFEEDFACF:
            sys.exit(f"{path}: not a thin 64-bit Mach-O")

        first_section = len(data)
        off = 32
        for _ in range(ncmds):
            if off + 8 > len(data):
                sys.exit(f"{path}: load commands run past the file")
            cmd, cmdsize = struct.unpack_from("<II", data, off)
            if cmd == LC_UUID:
                print(f"    {path}: already has a UUID")
                return
            if cmd == LC_SEGMENT_64:
                nsects = struct.unpack_from("<I", data, off + 64)[0]
                for s in range(nsects):
                    sect_off = struct.unpack_from("<I", data, off + 72 + s * 80 + 48)[0]
                    if sect_off:
                        first_section = min(first_section, sect_off)
            if cmdsize < 8:
                sys.exit(f"{path}: invalid load command size")
            off += cmdsize

        end = 32 + sizeofcmds
        if end + LC_UUID_SIZE > first_section or any(data[end:end + LC_UUID_SIZE]):
            sys.exit(f"{path}: no room for an LC_UUID")
        data[end:end + LC_UUID_SIZE] = struct.pack("<II", LC_UUID, LC_UUID_SIZE) + uuid.uuid4().bytes
        struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + LC_UUID_SIZE)
        f.seek(0)
        f.write(data)
    print(f"    {path}: added a UUID")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: ensure-uuid.py <thin 64-bit Mach-O>")
    main(sys.argv[1])
