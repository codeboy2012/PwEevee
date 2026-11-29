#!/usr/bin/env python3
"""Rewrite an iOS .app bundle (or a dylib) so an arm64 Simulator will load it.

The Simulator refuses a device build with "Binary with wrong platform": dyld reads LC_BUILD_VERSION and finds
PLATFORM_IOS (2) where it wants PLATFORM_IOSSIMULATOR (7). vtool, which ships with Xcode, rewrites that one field
in place, which is all simforge's `convert` does. Nothing is decrypted here: the input has to be a decrypted bundle
already, and the binary has to be arm64, because the Simulator on an Intel Mac is x86_64 and cannot execute it.

Every binary that changes is ad-hoc signed afterwards, deepest first, and each Info.plist is marked as a
Simulator build (CFBundleSupportedPlatforms, DTPlatformName, DTSDKName), because InstallCoordination refuses a bundle
whose plist still says iPhoneOS ("Spotify" Needs to Be Updated).

    patch-for-sim.py Payload/Spotify.app
    patch-for-sim.py build/PwEevee.dylib

Prints one line per binary and exits non-zero if anything could not be converted.
"""

import os
import re
import subprocess
import sys
import tempfile

THIN64 = (b"\xcf\xfa\xed\xfe", b"\xfe\xed\xfa\xcf")
FAT = (b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca", b"\xca\xfe\xba\xbf")
SHOW = re.compile(r"platform (\w+)\s+minos ([\d.]+)\s+sdk ([\d.]+)")
CODE_BUNDLES = (".framework", ".appex", ".app", ".xpc")


def run(argv):
    return subprocess.run(argv, capture_output=True, text=True)


def macho_files(root):
    """Every Mach-O under root, as (path, magic)."""
    found = []
    for base, _dirs, files in os.walk(root):
        for name in files:
            path = os.path.join(base, name)
            if os.path.islink(path):
                continue
            try:
                with open(path, "rb") as handle:
                    head = handle.read(4)
            except OSError:
                continue
            if head in THIN64 or head in FAT:
                found.append((path, head))
    return found


def convert(path, magic, verbose):
    """Set PLATFORM_IOSSIMULATOR on one Mach-O. Returns "converted", "already" or "failed"."""
    if magic in FAT:
        archs = run(["lipo", "-archs", path]).stdout.split()
        if "arm64" not in archs:
            print("failed:  %s (fat, and no arm64 slice: %s)" % (path, " ".join(archs)))
            return "failed"
        thinned = path + ".arm64"
        result = run(["lipo", "-thin", "arm64", "-output", thinned, path])
        if result.returncode != 0:
            print("failed:  %s (lipo -thin: %s)" % (path, result.stderr.strip()))
            return "failed"
        os.chmod(thinned, os.stat(path).st_mode & 0o7777)
        os.replace(thinned, path)
        print("thin:    %s (%s -> arm64)" % (path, " ".join(archs)))
        magic = THIN64[0]

    shown = run(["vtool", "-show-build", path])
    match = SHOW.search(shown.stdout)
    if not match:
        # Only a legacy LC_VERSION_MIN_IPHONEOS, which vtool cannot re-mark as a Simulator build ("version min
        # unsupported for platform: iossim") and cannot be turned into a build_version_command in place.
        print("skip:    %s (legacy version-min only, no LC_BUILD_VERSION to rewrite)" % path)
        return "skipped"
    platform, minos, sdk = match.group(1).lower(), match.group(2), match.group(3)

    if platform in ("iossimulator", "iossim"):
        if verbose:
            print("already: %s (minos %s)" % (path, minos))
        return "already"

    handle, out = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".vtool-")
    os.close(handle)
    result = run(["vtool", "-set-build-version", "iossim", minos, sdk, "-replace", "-output", out, path])
    if result.returncode != 0:
        print("failed:  %s (%s)" % (path, (result.stderr or result.stdout).strip().splitlines()[-1:]))
        os.unlink(out)
        return "failed"

    os.chmod(out, os.stat(path).st_mode & 0o7777)
    os.replace(out, path)
    print("convert: %s (%s -> iossim, minos %s sdk %s)" % (path, platform, minos, sdk))
    return "converted"


def platform_plists(root):
    """Info.plists that still claim to be an iPhoneOS build."""
    if not os.path.isdir(root):
        return []
    found = []
    for base, _dirs, files in os.walk(root):
        if "Info.plist" in files:
            found.append(os.path.join(base, "Info.plist"))
    return found


def mark_simulator(plist):
    """Point a bundle's Info.plist at the Simulator SDK. Returns True if it changed."""
    shown = run(["plutil", "-p", plist])
    if "iphoneos" not in shown.stdout:
        return False
    sdk = run(["plutil", "-extract", "DTSDKName", "raw", "-o", "-", plist]).stdout.strip() or "iphoneos"
    if sdk.startswith("iphoneos"):
        run(["plutil", "-replace", "DTSDKName", "-string", "iphonesimulator" + sdk[len("iphoneos"):], plist])
    run(["plutil", "-replace", "DTPlatformName", "-string", "iphonesimulator", plist])
    run(["plutil", "-replace", "CFBundleSupportedPlatforms", "-json", '["iPhoneSimulator"]', plist])
    print("plist:   %s (iPhoneOS -> iPhoneSimulator)" % plist)
    return True


def sign(path):
    result = run(["codesign", "-f", "-s", "-", path])
    if result.returncode != 0:
        print("! sign:  %s (%s)" % (path, result.stderr.strip()))
        return False
    return True


def main(argv):
    verbose = "-v" in argv
    targets = [a for a in argv[1:] if a != "-v"]
    if len(targets) != 1:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        print("usage: %s <Something.app|Something.dylib> [-v]" % os.path.basename(__file__), file=sys.stderr)
        return 2
    root = targets[0]
    if not os.path.exists(root):
        print("no such file: %s" % root, file=sys.stderr)
        return 2

    binaries = macho_files(root) if os.path.isdir(root) else []
    if not os.path.isdir(root):
        with open(root, "rb") as handle:
            head = handle.read(4)
        if head not in THIN64:
            print("not a thin arm64 Mach-O: %s" % root, file=sys.stderr)
            return 2
        binaries = [(root, head)]

    counts = {"converted": 0, "already": 0, "skipped": 0, "failed": 0}
    converted = []
    for path, magic in sorted(binaries):
        state = convert(path, magic, verbose)
        counts[state] += 1
        if state == "converted":
            converted.append(path)

    for path in converted:
        sign(path)

    for plist in platform_plists(root):
        mark_simulator(plist)

    if os.path.isdir(root):
        # Sign nested bundles before the bundle that contains them.
        for base, dirs, _files in os.walk(root, topdown=False):
            for name in dirs:
                if name.endswith(CODE_BUNDLES):
                    sign(os.path.join(base, name))
        sign(root)

    print("%d converted, %d already iossim, %d skipped, %d failed" %
          (counts["converted"], counts["already"], counts["skipped"], counts["failed"]))
    return 0 if counts["failed"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
