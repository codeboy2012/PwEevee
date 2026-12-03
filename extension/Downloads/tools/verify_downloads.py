#!/usr/bin/env python3
"""Verify Downloads injection and all guarded executable patches in a built IPA."""
import json
import plistlib
import struct
import sys
from pathlib import Path, PurePosixPath
from zipfile import BadZipFile, ZipFile

from patch_native_restrictions import branch, layout, profile_fingerprint, profile_for, trampoline
from patch_native_trace import POINTS, trampoline as trace_trampoline

COMPANION = "SpotifyAudioProbe.dylib"


def load_paths(binary):
    cursor = 32
    paths = []
    for _ in range(struct.unpack_from("<I", binary, 16)[0]):
        command, length = struct.unpack_from("<II", binary, cursor)
        if length < 8 or cursor + length > len(binary):
            raise ValueError("Invalid Mach-O load command")
        if command & 0x7fffffff in (0xc, 0x18, 0x1f, 0x23):
            if length < 24:
                raise ValueError("Invalid dylib load command")
            name = struct.unpack_from("<I", binary, cursor + 8)[0]
            if not 24 <= name < length:
                raise ValueError("Invalid dylib load path")
            paths.append(binary[cursor + name:cursor + length].split(b"\0")[0].decode())
        cursor += length
    return paths


def verify_native(binary):
    _, _, segments, uuid = layout(binary)
    profile = profile_for(binary)
    if not profile or uuid != profile.uuid:
        raise ValueError("Downloads executable UUID does not match a verified Spotify build")

    def check(address, expected, label):
        for name, vm, _, fileoff, filesize, _ in segments:
            if name == b"__TEXT" and vm <= address and address + len(expected) <= vm + filesize:
                offset = fileoff + address - vm
                if binary[offset:offset + len(expected)] == expected:
                    return
                break
        raise ValueError("Missing or changed Downloads patch: " + label)

    check(profile.setter, struct.pack("<I", branch(profile.setter, profile.cave)) + profile.original[4:],
          "offline restrictions entry")
    check(profile.cave, trampoline(profile.cave, profile.setter), "offline restrictions trampoline")
    setup = profile.key_call_site - profile.key_window
    check(profile.key_window, profile.key_original[:setup], "key request setup")
    check(profile.key_call_site + 4, profile.key_original[setup + 4:], "original key call")
    if not profile.trace:
        check(profile.key_call_site, struct.pack("<I", 0x52800002), "key request mode 0")
    if profile.trace:
        for point in POINTS:
            name, address, cave, expected, _ = point
            entry = struct.pack("<I", branch(address, cave)) + expected[4:]
            check(address, entry, "key " + name.lower() + " entry")
            check(cave, trace_trampoline(point), "key " + name.lower() + " trampoline")
    return profile


def verify(path):
    with ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)):
            raise ValueError("Duplicate entries in IPA")
        hosts = [name for name in names if name.startswith("Payload/") and name.count("/") == 2 and name.endswith(".app/Info.plist")]
        if len(hosts) != 1:
            raise ValueError("IPA must contain exactly one host app")
        base = hosts[0][:-len("Info.plist")]
        host = plistlib.loads(archive.read(hosts[0]))
        binary = archive.read(base + host["CFBundleExecutable"])
        profile = verify_native(binary)
        if host.get("CFBundleShortVersionString") != profile.version:
            raise ValueError("Downloads requires the verified Spotify " + profile.version + " build")
        loads = [p for p in load_paths(binary) if PurePosixPath(p).name == COMPANION]
        if len(loads) != 1:
            raise ValueError("Spotify must load the Downloads companion exactly once")
        companions = [name for name in names if name.startswith(base) and name in (base + COMPANION, base + "Frameworks/" + COMPANION)]
        if len(companions) != 1:
            raise ValueError("Downloads companion is missing or duplicated")
        companion = archive.read(companions[0])
        if companion[:4] != b"\xcf\xfa\xed\xfe" or b"SAPPwEeveeBridge\0" not in companion:
            raise ValueError("Downloads companion is not the PwEevee bridge library")
        if profile.uuid not in companion:
            raise ValueError("Downloads companion was not built for this Spotify executable")
        if profile_fingerprint(profile).encode() not in companion:
            raise ValueError("Downloads companion uses stale native constants for this Spotify executable")
        return {"artifact": Path(path).name, "spotify_version": profile.version, "spotify_uuid": profile.uuid.hex(),
                "companion": companions[0], "load_path": loads[0],
                "offline_restrictions": "verified", "key_mode_zero": "verified",
                "native_observation": "verified" if profile.trace else "not installed for 9.2.4",
                "verification": "passed"}


if __name__ == "__main__":
    try:
        print(json.dumps(verify(sys.argv[1]), indent=2))
    except (KeyError, ValueError, OSError, BadZipFile, struct.error) as error:
        raise SystemExit("Downloads IPA verification failed: " + str(error))
