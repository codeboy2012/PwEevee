#!/usr/bin/env python3
"""Cleans up the dylib commands in an app's executable.

  scripts/fix-load-commands.py <binary> [<binary> ...]

Building on an IPA that was already patched leaves two things behind that dyld ignored for a while and
refuses outright from iOS 27 — either one aborts the launch before any app code runs:

  "found LC_ID_DYLIB found in non-MH_DYLIB"      an identity command for an injected dylib
  "duplicate linked dylib '@rpath/X.dylib'"      the same dylib linked a second time

Both are removed here: a stray identity command goes, and a dylib that is already linked is not linked
again. The surviving commands move up into the space freed, so the load-command area only ever shrinks
and nothing else in the file moves. The code signature is invalidated; the caller signs the binary again.
"""
import struct
import sys

IDENTITY = 0xD
DYLIB_COMMANDS = (0xC, 0x18, 0x1F, 0x23)  # load, load-weak, reexport, load-upward (plus their weak bits)
MH_DYLIB = 6
MH_DYLIB_STUB = 8


def fix(path):
    with open(path, "r+b") as f:
        data = bytearray(f.read())
        if len(data) < 32 or struct.unpack_from("<I", data, 0)[0] != 0xFEEDFACF:
            return f"{path}: not a thin 64-bit Mach-O, left alone"
        _, _, _, filetype, ncmds, sizeofcmds, _, _ = struct.unpack_from("<IiiIIIII", data, 0)
        # A dylib is meant to carry an identity command; anything else carrying one is what dyld objects to.
        if filetype in (MH_DYLIB, MH_DYLIB_STUB):
            return f"{path}: is a dylib, left alone"

        kept, dropped, seen, off = [], [], set(), 32
        for _ in range(ncmds):
            cmd, cmdsize = struct.unpack_from("<II", data, off)
            if cmdsize < 8 or off + cmdsize > len(data):
                return f"{path}: its load commands do not read; left alone"
            block = bytes(data[off:off + cmdsize])
            name = block[24:cmdsize].split(b"\0")[0].decode("utf-8", "replace") if cmd == IDENTITY or cmd & 0x7FFFFFFF in DYLIB_COMMANDS else ""
            if cmd == IDENTITY:
                dropped.append("identity " + name)
            elif name and name in seen:
                dropped.append("duplicate " + name)
            else:
                if name:
                    seen.add(name)
                kept.append(block)
            off += cmdsize
        if not dropped:
            return f"{path}: nothing to clean up"

        packed = b"".join(kept)
        if len(packed) > sizeofcmds:
            return f"{path}: the commands would not fit; left alone"
        data[32:32 + sizeofcmds] = packed.ljust(sizeofcmds, b"\0")
        struct.pack_into("<II", data, 16, len(kept), len(packed))
        f.seek(0)
        f.write(data)
        return f"{path}: dropped " + ", ".join(dropped)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for binary in sys.argv[1:]:
        print("    " + fix(binary))
