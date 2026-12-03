#!/bin/sh
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${SRC:-$(cd "$HERE/../../tweak/Sources" && pwd)}
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
ARCH=$(uname -m)
mkdir -p "$HERE/build"
xcrun clang -target "$ARCH-apple-ios26.0-simulator" -fobjc-arc -isysroot "$SDK" \
    -I"$SRC" \
    "$HERE/main.m" "$SRC/App/About/UpdateRules.m" \
    -framework Foundation \
    -o "$HERE/build/update-feed"
xcrun simctl spawn booted "$HERE/build/update-feed"
