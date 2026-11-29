#!/usr/bin/env python3
"""Tell whether an IPA is usable as the base scripts/pipeline.sh injects into.

The base has to be stock Spotify at the version this tree targets, decrypted (a crypted binary
installs and then dies at launch once it is signed with another certificate), and free of another
mod's payload -- a modded base carries that mod's dylibs, extensions and plist keys into the build.

    scripts/check-base-ipa.py ipa/9.1.90-base.ipa [--version 9.1.90] [--build 919002269]

Exit status is 0 when nothing is wrong and 1 when the IPA cannot serve as a stock base.
"""

import plistlib
import re
import struct
import sys
import zipfile

WANT_ID = "com.spotify.client"

# What a build made by another mod leaves in the payload. Spotify itself ships none of these, and this tree's own
# pipeline only creates them after it has run, so finding one means the IPA is somebody's finished build.
FOREIGN_NAMES = {
    "SpotifyGlassLiveActivity": "a previous mod build's Live Activity extension",
    "SGAppIconPreviews": "a previous mod build's icon previews",
    "spotifyglass.dylib": "a previous mod build's tweak dylib",
    "SpotifyGlassAppGroups.dylib": "a previous mod build's App Group shim",
    "SpotifyAudioProbe.dylib": "a previous mod build's audio probe",
}

# A Safari link opener that is not this build's own: whatever other mod put its copy of the same extension there.
OWN_OPENER = "PlugIns/PwEeveeOpenSpotify.appex"
OPENER = re.compile(r"PlugIns/[A-Za-z0-9_.-]+OpenSpotify\.appex")

# What Spotify itself browses for, and the only Bonjour types a base may declare.
SPOTIFY_BONJOUR = ("_spotify-ln-check._tcp", "_spotify-connect._tcp", "_googlecast._tcp")

# Injected by cyan (the injector) into anything it has built before; harmless, but not stock.
RESIGNING_NAMES = {
    "CydiaSubstrate.framework": "cyan's substrate",
    "Orion.framework": "cyan's Orion hooking framework",
}


def _scan_load_commands(data, base, header_size, ncmds):
    offset = base + header_size
    for _ in range(ncmds):
        if offset + 8 > len(data):
            return None
        cmd, size = struct.unpack_from("<II", data, offset)
        if cmd in (0x21, 0x2C):  # LC_ENCRYPTION_INFO, LC_ENCRYPTION_INFO_64
            return struct.unpack_from("<I", data, offset + 16)[0]
        if size < 8:
            return None
        offset += size
    return None


def cryptid(data):
    """0 for a decrypted Mach-O, 1 while FairPlay still encrypts it, None if it cannot be read."""
    if len(data) < 32:
        return None
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic in (0xFEEDFACE, 0xFEEDFACF):
        ncmds = struct.unpack_from("<I", data, 16)[0]
        return _scan_load_commands(data, 0, 28 if magic == 0xFEEDFACE else 32, ncmds)
    if magic == 0xCAFEBABE:  # fat, as the App Store ships it
        fat = struct.unpack_from(">I", data, 4)[0]
        if fat < 1:
            return None
        first = struct.unpack_from(">I", data, 16)[0]
        thin = struct.unpack_from("<I", data, first)[0]
        ncmds = struct.unpack_from("<I", data, first + 16)[0]
        return _scan_load_commands(data, first, 28 if thin == 0xFEEDFACE else 32, ncmds)
    return None


def main():
    paths = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    path = paths[0]
    want_version = "9.1.90"
    want_build = "919002269"
    if "--version" in sys.argv:
        want_version = sys.argv[sys.argv.index("--version") + 1]
    if "--build" in sys.argv:
        want_build = sys.argv[sys.argv.index("--build") + 1]

    problems, notes = [], []
    print(f"base: {path}")

    try:
        archive = zipfile.ZipFile(path)
    except (OSError, zipfile.BadZipFile) as error:
        print(f"  cannot open: {error}")
        return 1

    with archive:
        names = archive.namelist()
        apps = sorted({n.split("/")[1] for n in names if n.startswith("Payload/") and n.split("/")[1].endswith(".app")})
        if len(apps) != 1:
            print(f"  expected one Payload/*.app, found {apps or 'none'}")
            return 1
        app = apps[0]
        try:
            info = plistlib.loads(archive.read(f"Payload/{app}/Info.plist"))
        except (KeyError, plistlib.InvalidFileException):
            print(f"  Payload/{app}/Info.plist is missing or unreadable")
            return 1

        identifier = info.get("CFBundleIdentifier", "")
        version = info.get("CFBundleShortVersionString", "")
        build = info.get("CFBundleVersion", "")
        print(f"  app: Payload/{app}")
        print(f"  id: {identifier}")
        print(f"  version: {version} (build {build})")
        if identifier != WANT_ID:
            problems.append(f"bundle id is {identifier or 'unset'}, not {WANT_ID}")
        if version != want_version or build != want_build:
            problems.append(f"version is {version} ({build}), not {want_version} ({want_build})")

        executable = info.get("CFBundleExecutable", "")
        try:
            crypt = cryptid(archive.read(f"Payload/{app}/{executable}"))
        except KeyError:
            crypt = None
        if crypt == 0:
            print(f"  executable: {executable}, cryptid 0 (decrypted)")
        elif crypt == 1:
            print(f"  executable: {executable}, cryptid 1 (still encrypted)")
            problems.append("the executable is still FairPlay-encrypted: it will install and then die at launch")
        else:
            print(f"  executable: {executable}, encryption could not be read")
            notes.append("could not read the executable's encryption info")

        for marker, label in FOREIGN_NAMES.items():
            hits = [n for n in names if marker in n]
            if hits:
                problems.append(f"{label}: {len(hits)} entries, e.g. {hits[0]}")

        openers = sorted({m.group(0) for m in map(OPENER.search, names)
                          if m and OWN_OPENER not in m.group(0)})
        if openers:
            problems.append(f"another mod's Safari link extension: {len(openers)} bundle(s)")

        for marker, label in RESIGNING_NAMES.items():
            hits = [n for n in names if marker in n]
            if hits:
                notes.append(f"{label} is present ({len(hits)} entries): this IPA has been through a build before")

        services = info.get("NSBonjourServices") or []
        foreign_services = [s for s in services if isinstance(s, str)
                            and s.lower() not in SPOTIFY_BONJOUR]
        if foreign_services:
            problems.append(f"Info.plist NSBonjourServices declares {len(foreign_services)} type(s) Spotify does not use")

    if problems:
        print("problems:")
        for problem in problems:
            print(f"  - {problem}")
    if notes:
        print("notes:")
        for note in notes:
            print(f"  - {note}")
    print("result: " + ("not a stock base" if problems else "usable as a stock base"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
