#!/usr/bin/env python3
"""PwEevee Downloads: patch a verified Spotify build and build the companion library.

    build_downloads.py <decrypted Spotify.ipa> --out-ipa <patched.ipa> --out-dylib <SpotifyAudioProbe.dylib>

Guarded edits to the executable (see the patch_*.py files), each checked against the exact bytes of the
selected profile (9.1.90 or 9.2.4) before anything is written, plus the companion library the tweak talks to.
9.1.90 also gets its diagnostic observation boundaries. cyan injects the library afterwards, together with the
tweak, so nothing is redirected here: PwEevee's audio pipeline keeps the AudioToolbox imports it rebinds
itself.

Exit status 3 means this is not the Spotify the edits were verified against; the caller builds without Downloads.
"""
import argparse
import os
import hashlib
import json
import plistlib
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile

from patch_native_restrictions import (PROFILES, guard_header, limits_header, layout, native_profile_header,
                                       patch as patch_limits, profile_for)
from patch_key_request_mode import key_header, patch as patch_key_mode
from patch_native_trace import header as native_trace_header, patch as patch_native_trace

ROOT = Path(__file__).resolve().parents[1]
UNSUPPORTED = 3
SOURCE_FILES = [
    "ProbeStubs.c", "ProbeStubs.m", "Diagnostics.m", "Localization.m", "OfflineFlags.m", "WireProto.m",
    "OfflineConfig.m", "TrackJournal.m", "NativeErrorLog.m", "PlayerTrace.m", "NativeOffline.m",
    "TrackDownload.m", "AudioProbeUI.m", "AlbumMetadata.m", "SupportLog.m", "DownloadCompatibility.m",
    "OfflineDevices.m", "DiagnosticTrace.m", "TracePlatform.m", "NativeKeyTrace.m", "PwEeveeBridge.m", "BuildStamp.m",
]


def run(*command):
    subprocess.run([str(part) for part in command], check=True)


def compile_companion(out_dylib):
    """Build the companion from the checked-in 9.2.4 profile headers.

    The full pipeline writes those headers after validating and patching an unpatched IPA. A base that
    already carries the verified edits (the RC4 payload this tree was built from) can still receive a fresh
    companion without replaying the byte patches; --dylib-only does exactly that.
    """
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], text=True).strip()
    out_dylib.parent.mkdir(parents=True, exist_ok=True)
    run("xcrun", "--sdk", "iphoneos", "clang", "-dynamiclib", "-arch", "arm64", "-target", "arm64-apple-ios15.0",
        "-isysroot", sdk, "-fobjc-arc", "-std=gnu11", "-O2", "-fvisibility=hidden",
        "-Wall", "-Wextra", "-Wno-unused-parameter", "-Wno-nullability-completeness",
        "-Werror=implicit-function-declaration", "-I" + str(ROOT / "src"), "-DSAP_ENABLE_WAV_CAPTURE=0",
        f'-DPWEEVEE_VERSION="{os.environ.get("PWEEVEE_VERSION", "3.6.0")}"',
        f'-DPWEEVEE_CODENAME="{os.environ.get("PWEEVEE_CODENAME", "Patchs_and_Fixs")}"',
        *(ROOT / "src" / name for name in SOURCE_FILES),
        "-framework", "AudioToolbox", "-framework", "Foundation", "-framework", "UIKit",
        "-framework", "AVFAudio", "-framework", "CoreGraphics", "-framework", "AVFoundation",
        "-framework", "CoreMedia", "-framework", "Network",
        "-Wl,-install_name,@rpath/SpotifyAudioProbe.dylib", "-Wl,-no_uuid", "-o", out_dylib)
    if shutil.which("codesign"):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", out_dylib)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("ipa", type=Path, nargs="?")
    parser.add_argument("--out-ipa", type=Path)
    parser.add_argument("--out-dylib", type=Path, required=True)
    parser.add_argument("--dylib-only", action="store_true", help="build the companion only; the IPA already has the verified patches")
    args = parser.parse_args()
    if args.dylib_only:
        compile_companion(args.out_dylib)
        print(json.dumps({"output": str(args.out_dylib), "dylib_only": True,
                          "build": "3.6.0 Patchs and Fixs", "profile": "9.2.4 checked-in headers"}, indent=2))
        return 0
    if not args.ipa or not args.out_ipa:
        parser.error("ipa and --out-ipa are required unless --dylib-only is used")
    source = args.ipa.resolve()
    if not source.is_file():
        parser.error("Input IPA not found")

    with ZipFile(source) as archive:
        app = next((n.split("/")[1] for n in archive.namelist() if n.startswith("Payload/") and n.split("/")[1].endswith(".app")), None)
        if not app:
            raise RuntimeError("No Payload/*.app in the IPA")
        info = plistlib.loads(archive.read(f"Payload/{app}/Info.plist"))
        executable = f"Payload/{app}/" + info["CFBundleExecutable"]
        version = info.get("CFBundleShortVersionString")
        native = archive.read(executable)
        try:
            profile = profile_for(native)
            uuid = layout(native)[3]
        except (ValueError, struct.error) as error:
            print(f"downloads: {error}", file=sys.stderr)
            return UNSUPPORTED
    if not profile or version != profile.version:
        supported = ", ".join(p.version for p in PROFILES.values())
        print(f"downloads: Spotify {version} (UUID {uuid.hex() if uuid else '?'}) is not one of the verified builds "
              f"({supported}); building without Downloads.", file=sys.stderr)
        return UNSUPPORTED

    # The native constants are target-specific and must match the executable
    # that the companion is loaded into.
    (ROOT / "src/NativeRestrictionsPatch.h").write_text(guard_header(profile))
    (ROOT / "src/NativeKeyModePatch.h").write_text(key_header(profile))
    (ROOT / "src/NativeProfile.h").write_text(native_profile_header(profile))
    (ROOT / "src/OfflineLimits.h").write_text(limits_header())
    (ROOT / "src/NativeTracePatch.h").write_text(native_trace_header())

    patched, limits = patch_limits(native, profile)
    patched, key = patch_key_mode(patched, runtime_selectable=False, profile=profile)
    if profile.trace:
        patched, trace = patch_native_trace(patched)
    else:
        trace = {"skipped": "native observation boundaries are only installed on the 9.1.90 profile"}
    key["implementation"] = "verified direct mode-0 instruction at the native key request call site"
    key["configuration_source"] = "verified_direct_instruction"

    compile_companion(args.out_dylib)

    args.out_ipa.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(source) as original, ZipFile(args.out_ipa, "w", allowZip64=True) as result:
        for member in original.infolist():
            data = patched if member.filename == executable else original.read(member.filename)
            result.writestr(member, data)
    with ZipFile(args.out_ipa) as check:
        if check.testzip() is not None:
            raise RuntimeError("IPA ZIP integrity check failed")
    print(json.dumps({"output": str(args.out_ipa), "sha256": hashlib.sha256(args.out_ipa.read_bytes()).hexdigest(),
                      "spotify_version": profile.version, "spotify_uuid": profile.uuid.hex(),
                      "native_limits": limits, "key_request_mode": key, "native_observation": trace}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
