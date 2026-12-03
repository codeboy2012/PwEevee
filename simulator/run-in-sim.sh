#!/usr/bin/env bash
# Put the real Spotify app in the Simulator, and optionally inject the tweak.
#
# Needs an Apple Silicon Mac: the app is an arm64 device build, and the one thing that makes the Simulator accept
# it (rewriting LC_BUILD_VERSION to PLATFORM_IOSSIMULATOR) leaves it arm64, which an Intel Mac cannot execute.
# Needs a decrypted IPA — this does not decrypt anything. See the README section "Could the real Spotify run in
# the Simulator?" for what to expect once it launches.
#
#   simulator/run-in-sim.sh                                  # stock Spotify in the first iPhone
#   simulator/run-in-sim.sh -i PwEevee-3.5.7-alpha.ipa       # the build that already has the tweak in it
#   simulator/run-in-sim.sh -d build/PwEevee.dylib           # inject a loose dylib instead
#   simulator/run-in-sim.sh -s "iPhone 17 Pro" -k -c         # pick a device, keep the bundle, convert only
#
# -d expects the app to carry the dylib's own @rpath dependencies (Orion, EeveeSwiftProtobuf); the stock IPA does
# not, so prefer -i with a built IPA. -c stops after conversion, which is harmless on any Mac.
#
# The converted bundle is a copy; neither the IPA nor the dylib is touched.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

# Prefer a local 9.2.4 base, then the older 9.1.90 one the harness was first checked against.
IPA="${PWEEVEE_SIM_IPA:-}"
if [ -z "$IPA" ]; then
    for candidate in "$REPO/ipa/9.2.4-base.ipa" "$REPO"/ipa/com.spotify.client_v9.2.4*.ipa "$REPO/ipa/9.1.90-base.ipa"; do
        [ -f "$candidate" ] && { IPA="$candidate"; break; }
    done
fi
[ -n "$IPA" ] || IPA="$REPO/ipa/9.2.4-base.ipa"
BUNDLE_ID="com.spotify.client"
DEVICE=""
DYLIB=""
KEEP=""
LAUNCH=1
CONVERT_ONLY=""

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"
    exit "${1:-0}"
}

die() { printf 'run-in-sim: %s\n' "$*" >&2; exit 1; }

while getopts ":i:b:s:d:knch" opt; do
    case "$opt" in
        i) IPA="$OPTARG" ;;
        b) BUNDLE_ID="$OPTARG" ;;
        s) DEVICE="$OPTARG" ;;
        d) DYLIB="$OPTARG" ;;
        k) KEEP=1 ;;
        n) LAUNCH=0 ;;
        c) CONVERT_ONLY=1 ;;
        h) usage 0 ;;
        :) die "-$OPTARG needs a value" ;;
        \?) die "unknown option -$OPTARG (try -h)" ;;
    esac
done

command -v xcrun >/dev/null 2>&1 || die "no Xcode command line tools: xcode-select --install"
xcrun -f simctl >/dev/null 2>&1 || die "simctl not found; is Xcode installed?"
command -v vtool >/dev/null 2>&1 || die "vtool not found; it ships with Xcode"
[ -f "$IPA" ] || die "no IPA at $IPA — pass a decrypted build with -i"
if [ -n "$DYLIB" ]; then
    [ -f "$DYLIB" ] || die "no dylib at $DYLIB"
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pweevee-sim.XXXXXX")"
if [ -n "$KEEP" ]; then
    echo "== keeping the working copy in $WORK"
else
    trap 'rm -rf "$WORK"' EXIT
fi

echo "== extracting $(basename "$IPA")"
unzip -q "$IPA" 'Payload/*' -d "$WORK"
APP="$WORK/Payload/Spotify.app"
[ -d "$APP" ] || die "that IPA has no Payload/Spotify.app in it"

echo "== converting it for the Simulator"
python3 "$HERE/patch-for-sim.py" "$APP" || die "conversion failed, see the lines above"

if [ -n "$DYLIB" ]; then
    DYLIB_COPY="$WORK/$(basename "$DYLIB")"
    cp "$DYLIB" "$DYLIB_COPY"
    echo "== converting $DYLIB (on a copy)"
    python3 "$HERE/patch-for-sim.py" "$DYLIB_COPY" || die "could not convert the dylib"

    # @rpath dependencies have to already be in the app: the tweak wants Orion and EeveeSwiftProtobuf, which the
    # stock IPA does not carry. Starting from a built IPA avoids the question entirely.
    missing=""
    for dep in $(otool -L "$DYLIB_COPY" | awk '$1 ~ /^@rpath/ {print $1}' | sed 's|^@rpath/||'); do
        case "$dep" in
            "$(basename "$DYLIB")"|libswift*) continue ;;   # its own install name, and the runtime's Swift libs
        esac
        [ -e "$APP/Frameworks/$dep" ] || missing="$missing $dep"
    done
    if [ -n "$missing" ]; then
        die "this app has none of:$missing
  The dylib needs those at @rpath. Start from a built IPA instead — simulator/run-in-sim.sh -i <PwEevee.ipa> — which
  already carries them (and the tweak), or copy them into $APP/Frameworks yourself."
    fi

    cp "$DYLIB_COPY" "$APP/$(basename "$DYLIB")"
    codesign -f -s - "$APP" >/dev/null 2>&1 || die "re-signing the bundle failed"
fi

if [ -n "$CONVERT_ONLY" ]; then
    echo "== converted only: $APP"
    [ -n "$KEEP" ] || echo "   (pass -k to keep the working copy)"
    exit 0
fi

[ "$(uname -m)" = "arm64" ] || die "this needs an Apple Silicon Mac: the converted app stays arm64 and the Simulator
  on this Intel Mac is x86_64, so it cannot execute it. -c stops after conversion, which does work here; the
  harness in this folder is the way to see the pages on an Intel Mac."

if [ -z "$DEVICE" ]; then
    UDID="$(xcrun simctl list devices available | awk -F'[()]' '/iPhone/ {print $2; exit}')"
    [ -n "$UDID" ] || die "no iPhone Simulator is available; open Xcode → Settings → Components"
else
    UDID="$(xcrun simctl list devices available | awk -F'[()]' -v name="$DEVICE" 'index($0, name) {print $2; exit}')"
    [ -n "$UDID" ] || die "no Simulator named \"$DEVICE\"; try: xcrun simctl list devices available"
fi

echo "== booting $UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

echo "== installing"
xcrun simctl install "$UDID" "$APP"

open -a Simulator || true

if [ "$LAUNCH" = "1" ]; then
    echo "== launching $BUNDLE_ID"
    if [ -n "$DYLIB" ]; then
        SIMCTL_CHILD_DYLD_INSERT_LIBRARIES="$APP/$(basename "$DYLIB")" \
            xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID"
    else
        xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID"
    fi
    echo
    echo "If it bounces, read the last crash:  ls -t ~/Library/Logs/DiagnosticReports/Spotify*.ips | head -1"
else
    echo "== installed; launch it from the Simulator"
fi
