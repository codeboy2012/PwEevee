#!/bin/sh
set -e
# The sources of the checkout this harness sits in.
SRC=${SRC:-$(cd "$(dirname "$0")/../../tweak/Sources" && pwd)}
OUT=${OUT:-$(dirname "$0")/build}
ARCH=${ARCH:-$(uname -m)}
rm -rf "$OUT"; mkdir -p "$OUT/WrappedBannerHarness.app"

SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun -sdk iphonesimulator clang -target "$ARCH-apple-ios17.0-simulator" -fobjc-arc -g -O0 \
    -I"$SRC" -I"$SRC/Redesigned/Home" -isysroot "$SDK" \
    -Wno-deprecated-declarations \
    "$(dirname "$0")/main.m" \
    "$SRC"/Redesigned/Home/HomeWrapped.m "$SRC"/Shared/Navigation/Wrapped.m \
    "$SRC"/Core/SGLog.m "$SRC"/Core/SGPrefs.m "$SRC"/Core/SGViewTree.m \
    "$SRC"/Core/SGGlass.m "$SRC"/Core/SGBackdrop.m "$SRC"/Core/SGFlagForce.m "$SRC"/Core/SGUIMode.m \
    "$SRC"/Redesigned/Kit/SGRTokens.m \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation \
    -o "$OUT/WrappedBannerHarness.app/WrappedBannerHarness"

cat > "$OUT/WrappedBannerHarness.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>WrappedBannerHarness</string>
<key>CFBundleIdentifier</key><string>com.codeboy2012.wrappedbannerharness</string>
<key>CFBundleName</key><string>WrappedBannerHarness</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
  <key>UIApplicationSupportsMultipleScenes</key><false/>
</dict>
</dict></plist>
PLIST
echo "built $OUT/WrappedBannerHarness.app"
