#!/bin/sh
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${SRC:-$(cd "$HERE/../../tweak/Sources" && pwd)}
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
ARCH=$(uname -m)
mkdir -p "$HERE/build"
printf 'void *sg_fake_eevee_image;\n' > "$HERE/build/fake.c"
xcrun clang -target "$ARCH-apple-ios26.0-simulator" -dynamiclib -isysroot "$SDK" \
    "$HERE/build/fake.c" -o "$HERE/build/EeveeSpotify.dylib"
xcrun clang -target "$ARCH-apple-ios26.0-simulator" -fobjc-arc -isysroot "$SDK" \
    -I"$SRC" \
    "$HERE/main.m" "$SRC/Shared/Compatibility/ModsPresence.m" \
    -framework Foundation -framework UIKit \
    -o "$HERE/build/eevee-presence"
xcrun simctl spawn booted "$HERE/build/eevee-presence"
