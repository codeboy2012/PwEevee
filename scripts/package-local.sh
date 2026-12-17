#!/usr/bin/env bash
# Builds the published PwEevee 3.6.0 IPA over the verified 9.2.4 RC4 payload.
#
#   scripts/package-local.sh [out.ipa]
#
# The base IPA already carries the verified Downloads patches, the EeveeSpotify 7.5.1 payload and
# Spotify 9.2.4. This script rebuilds every PwEevee-owned component for VERSION, replaces only those
# files, removes the old Chroma icon surface, regenerates the alternate-icon catalog, stamps the
# version into Info.plist, ad-hoc signs the changed code and prints the SHA-256.
#
# The base is a decrypted Spotify IPA that is not in the repository. The archive metadata is deterministic;
# Apple's linker can still permute a few stubs, so compare payloads rather than archive hashes. See README.md
# for the 3.6.0 base checksum.
set -euo pipefail

# The archive records Unix modes. A fixed umask keeps a rebuild identical on another shell.
umask 077
# Swift orders some emitted metadata by hash; pin it for the Theos compile as well as the extensions.
export SWIFT_DETERMINISTIC_HASHING=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-3.6.0}"
CODENAME="${CODENAME:-Patchs and Fixs}"
SPOTIFY_VERSION=9.2.4
BASE="${BASE_IPA:-$ROOT/out/PwEevee-3.5.9-rc.4.ipa}"
OUT="${1:-$ROOT/out/PwEevee-$VERSION-Patchs-and-Fixs-Spotify-$SPOTIFY_VERSION.ipa}"
COMP="$ROOT/out/components-$VERSION"
THEOS="${THEOS:-$HOME/theos}"

[ -f "$BASE" ] || { echo "no base IPA at $BASE (set BASE_IPA)" >&2; exit 1; }
command -v gmake >/dev/null || { echo "missing gmake" >&2; exit 1; }
command -v xcrun >/dev/null || { echo "missing Xcode command line tools" >&2; exit 1; }

mkdir -p "$COMP" "$ROOT/out"
echo "==> PwEevee $VERSION ($CODENAME) over $(basename "$BASE")"

# The flag table is generated rather than committed (see .gitignore), so a clean checkout builds it once from the base.
if [ ! -f "$ROOT/tweak/Sources/Shared/Flags/SGFlagList.m" ]; then
  echo "==> extracting the flag table (once)"
  python3 "$ROOT/scripts/extract-flags.py" "$BASE"
fi

echo "==> building spotifyglass"
THEOS="$THEOS" env -u MAKELEVEL gmake -C "$ROOT/tweak" --no-print-directory clean all VERSION="$VERSION" >/dev/null
cp "$ROOT/tweak/.theos/obj/spotifyglass.dylib" "$COMP/spotifyglass.dylib"

echo "==> building the Downloads engine"
PWEEVEE_VERSION="$VERSION" PWEEVEE_CODENAME="${CODENAME// /_}" \
  python3 "$ROOT/extension/Downloads/tools/build_downloads.py" --dylib-only \
    --out-dylib "$COMP/SpotifyAudioProbe.dylib" >/dev/null

echo "==> building the App Group and Turkish dylibs"
xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -dynamiclib -fobjc-arc -Os \
  -DPWEEVEE_VERSION="\"$VERSION\"" -framework Foundation -framework Security \
  -install_name @rpath/SpotifyGlassAppGroups.dylib \
  -o "$COMP/SpotifyGlassAppGroups.dylib" "$ROOT/extension/AppGroups/AppGroups.m"
xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -dynamiclib -fobjc-arc -Os \
  -DPWEEVEE_VERSION="\"$VERSION\"" -framework Foundation -framework UIKit -framework QuartzCore \
  -Wl,-sectcreate,__TEXT,__pwee_tr,"$ROOT/extension/Turkish/tr.json" \
  -install_name @rpath/PwEeveeTurkish.dylib \
  -o "$COMP/PwEeveeTurkish.dylib" "$ROOT/extension/Turkish/Turkish.m"

unzip -p "$BASE" "Payload/Spotify.app/Info.plist" > "$COMP/host-Info.plist"

echo "==> building the Live Activity and Safari extensions"
PWEEVEE_VERSION="$VERSION" bash "$ROOT/scripts/build-extension.sh" \
  "$COMP/host-Info.plist" "$COMP/extension" >/dev/null
PWEEVEE_VERSION="$VERSION" bash "$ROOT/scripts/build-safari-extension.sh" \
  "$COMP/host-Info.plist" "$COMP/safari" >/dev/null

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
echo "==> unpacking the verified base"
ditto -x -k "$BASE" "$WORK"
APP="$WORK/Payload/Spotify.app"
[ -d "$APP" ] || { echo "base has no Payload/Spotify.app" >&2; exit 1; }

# The base's entitlements belong to the app and to its Live Activity. They are read before the bundles
# are touched, so replacing a signed component does not silently drop an App Group or keychain access.
codesign -d --entitlements :- "$APP" > "$WORK/app.entitlements" 2>/dev/null || true
LIVE_APPEX="$APP/PlugIns/SpotifyGlassLiveActivity.appex"
if [ -d "$LIVE_APPEX" ]; then
  codesign -d --entitlements :- "$LIVE_APPEX" > "$WORK/live.entitlements" 2>/dev/null || true
fi

echo "==> replacing PwEevee components"
cp "$COMP/spotifyglass.dylib" "$APP/Frameworks/spotifyglass.dylib"
cp "$COMP/SpotifyAudioProbe.dylib" "$APP/Frameworks/SpotifyAudioProbe.dylib"
cp "$COMP/SpotifyGlassAppGroups.dylib" "$APP/Frameworks/SpotifyGlassAppGroups.dylib"
cp "$COMP/PwEeveeTurkish.dylib" "$APP/Frameworks/PwEeveeTurkish.dylib"
for dylib in spotifyglass SpotifyAudioProbe SpotifyGlassAppGroups PwEeveeTurkish; do
  codesign --force --sign - "$APP/Frameworks/$dylib.dylib" >/dev/null
done

rm -rf "$LIVE_APPEX"
ditto "$COMP/extension/SpotifyGlassLiveActivity.appex" "$LIVE_APPEX"
if [ -s "$WORK/live.entitlements" ]; then
  codesign --force --sign - --entitlements "$WORK/live.entitlements" "$LIVE_APPEX" >/dev/null
else
  codesign --force --sign - "$LIVE_APPEX" >/dev/null
fi

# The Safari extension is rebuilt from source, so it is this build's, not a copy of an older opener.
rm -rf "$APP/PlugIns/PwEeveeOpenSpotify.appex"
ditto "$COMP/safari/PwEeveeOpenSpotify.appex" "$APP/PlugIns/PwEeveeOpenSpotify.appex"
codesign --force --sign - "$APP/PlugIns/PwEeveeOpenSpotify.appex" >/dev/null

# The old icon surface is removed before the catalog is regenerated: previews, file-backed Chroma
# pictures, and the Chroma entries in the alternate-icon dictionaries.
rm -rf "$APP/SGAppIconPreviews"
find "$APP" -maxdepth 1 -type f -name 'SGAppIcon*60x60@?x.png' -delete
find "$APP" -maxdepth 1 -type f -name 'SGAppIcon*76x76@2x~ipad.png' -delete
find "$APP" -maxdepth 1 -type f -name 'SGAppIcon*83.5x83.5@2x~ipad.png' -delete
# Older bases named the Chroma files without the SGAppIcon prefix. Removing the group means removing
# those picture files too, not only the catalog entries that referred to them.
find "$APP" -maxdepth 1 -type f -name 'Chroma-*' -delete

INFO="$APP/Info.plist"
set_string() {
  plutil -replace "$1" -string "$2" "$INFO" 2>/dev/null || plutil -insert "$1" -string "$2" "$INFO"
}
set_json() {
  plutil -replace "$1" -json "$2" "$INFO" 2>/dev/null || plutil -insert "$1" -json "$2" "$INFO"
}
set_string PwEeveeVersion "$VERSION"
set_string PwEeveeCodename "$CODENAME"
set_string PwEeveeBuildName "$CODENAME"
set_json PwEeveeBundledMods '["EeveeSpotify"]'
set_json PwEeveeComponents "{\"spotifyglass\":\"$VERSION\",\"SpotifyAudioProbe\":\"$VERSION\",\"PwEeveeTurkish\":\"$VERSION\",\"SpotifyGlassAppGroups\":\"$VERSION\",\"SpotifyGlassLiveActivity\":\"$VERSION\",\"PwEeveeOpenSpotify\":\"$VERSION\",\"EeveeSpotify\":\"7.5.1\"}"

echo "==> regenerating the alternate-icon catalog"
STAGE="$WORK/stage.ipa"
(cd "$WORK" && zip -qry "$STAGE" Payload)
CUSTOM_ICON_SRC="" bash "$ROOT/scripts/app-icons.sh" "$STAGE" || {
  echo "app-icon generation failed; refusing to ship a package without the icon catalog" >&2
  exit 1
}

echo "==> signing the finished app"
FINAL="$WORK/final"
mkdir -p "$FINAL"
ditto -x -k "$STAGE" "$FINAL"
FINAL_APP="$FINAL/Payload/Spotify.app"
find "$FINAL_APP" -maxdepth 1 -type f -name 'Chroma-*' -delete
if [ -s "$WORK/app.entitlements" ]; then
  codesign --force --sign - --entitlements "$WORK/app.entitlements" "$FINAL_APP" >/dev/null
else
  codesign --force --sign - "$FINAL_APP" >/dev/null
fi
codesign --verify --strict "$FINAL_APP"

echo "==> writing $OUT"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
python3 "$ROOT/scripts/zip-ipa.py" "$FINAL" "$OUT"

echo "==> verifying the package"
unzip -tq "$OUT" >/dev/null
python3 "$ROOT/extension/Downloads/tools/verify_downloads.py" "$OUT"
echo "==> checking every Mach-O has a UUID"
python3 "$ROOT/scripts/check-uuid.py" "$OUT" || exit 1
FINAL_INFO="$WORK/final-info.plist"
unzip -p "$OUT" "Payload/Spotify.app/Info.plist" > "$FINAL_INFO"
for key in PwEeveeVersion PwEeveeCodename PwEeveeBundledMods PwEeveeComponents; do
  printf '    %s: ' "$key"
  plutil -extract "$key" raw -o - "$FINAL_INFO" 2>/dev/null || plutil -extract "$key" xml1 -o - "$FINAL_INFO" | tr '\n' ' ' | sed 's/<[^>]*>/ /g'
done
if unzip -Z1 "$OUT" | grep -q 'SGAppIconPreviews/Chroma'; then
  echo "Chroma previews survived packaging" >&2
  exit 1
fi
if unzip -p "$OUT" "Payload/Spotify.app/SGAppIconCatalog.json" | grep -q 'Chroma'; then
  echo "Chroma is still in the icon catalog" >&2
  exit 1
fi
echo "    size: $(stat -f%z "$OUT") bytes"
echo "    sha256: $(shasum -a 256 "$OUT" | cut -d' ' -f1)"
echo "==> done: $OUT"
