#!/usr/bin/env bash
# Put the real Spotify app in the Simulator, and optionally inject the tweak.
#
# Needs an Apple Silicon Mac: the app is an arm64 device build, and the one thing that makes the Simulator accept
# it (rewriting LC_BUILD_VERSION to PLATFORM_IOSSIMULATOR) leaves it arm64, which an Intel Mac cannot execute.
# Needs a decrypted IPA — this does not decrypt anything. See the README section "Could the real Spotify run in
# the Simulator?" for what to expect once it launches.
#
#   simulator/run-in-sim.sh                          # stock Spotify in the first iPhone
#   simulator/run-in-sim.sh -d .theos/obj/PwEevee.dylib   # with the tweak injected
#   simulator/run-in-sim.sh -s "iPhone 17 Pro" -k    # pick a device, keep the converted bundle
#
# The converted bundle is a copy; neither the IPA nor the dylib is touched.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

IPA="$REPO/ipa/9.1.90-base.ipa"
BUNDLE_ID="com.spotify.client"
DEVICE=""
DYLIB=""
KEEP=""
LAUNCH=1

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"
    exit "${1:-0}"
}

die() { printf 'run-in-sim: %s\n' "$*" >&2; exit 1; }

while getopts ":i:b:s:d:knh" opt; do
    case "$opt" in
        i) IPA="$OPTARG" ;;
        b) BUNDLE_ID="$OPTARG" ;;
        s) DEVICE="$OPTARG" ;;
        d) DYLIB="$OPTARG" ;;
        k) KEEP=1 ;;
        n) LAUNCH=0 ;;
        h) usage 0 ;;
        :) die "-$OPTARG needs a value" ;;
        \?) die "unknown option -$OPTARG (try -h)" ;;
    esac
done

[ "$(uname -m)" = "arm64" ] || die "this needs an Apple Silicon Mac: the converted app stays arm64 and the Simulator
  on this Intel Mac is x86_64, so it cannot execute it. The harness in this folder is the way in here."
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
    echo "== converting $DYLIB"
    python3 "$HERE/patch-for-sim.py" "$DYLIB" || die "could not convert the dylib"
    cp "$DYLIB" "$APP/$(basename "$DYLIB")"
    codesign -f -s - "$APP" >/dev/null 2>&1 || die "re-signing the bundle failed"
fi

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
