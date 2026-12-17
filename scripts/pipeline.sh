#!/usr/bin/env bash
# Builds the spotifyglass tweak and injects it (plus FLEX) into a decrypted Spotify IPA.
#
#   scripts/pipeline.sh <decrypted.ipa> [-o out.ipa] [--no-flex] [--no-safari] [--no-downloads] [--no-turkish] [--install] [--name N] [--icon P.png] [--custom-icon P.png]   (or: make build / make install)
#
# --install hands the result to install.sh (sign with your certificate, push to the plugged-in iPhone).
# --icon replaces the app's own icon (cyan redraws it; needs Pillow). --custom-icon bakes P.png into the
# Custom icon slot instead, chosen in Mod > App icon > Custom icon: the in-app editor cannot write
# Spotify's folder on a signed sideload, so this is how a custom icon is applied there.
#
# The IPA is yours to supply: drop a decrypted Spotify .ipa in ipa/ and the Makefile finds it.
#
# Needs: Theos in $THEOS (default ~/theos), an iPhoneOS 26+ SDK from the selected Xcode or in $THEOS/sdks,
# gmake, ldid, dpkg-deb (brew) and cyan (uv tool install "cyan @ git+https://github.com/asdfzxcvbn/pyzule-rw").
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEOS="${THEOS:-$HOME/theos}"

# Theos refuses a project path with a space in it, and dpkg-deb refuses the 700 directories an exFAT volume
# hands out however chmod is set. A project kept on a drive like that builds from a mirror of itself under
# $TMPDIR, and the IPA it makes is copied back to the project's out/ at the end.
needs_mirror() {
  case "$1" in *" "*) return 0 ;; esac
  local device
  device="$(df -P "$1" | awk 'NR==2{print $1}')"
  [ -n "$device" ] && mount | grep -F "$device on " | grep -qi exfat
}
REAL_ROOT="$ROOT"
MIRROR=""
if needs_mirror "$ROOT"; then
  MIRROR="${TMPDIR:-/tmp/}PwEevee-build"
  MIRROR="${MIRROR%/}"
  echo "==> building from $MIRROR (this drive cannot be built on in place)"
  mkdir -p "$MIRROR"
  rsync -a --delete --exclude out --exclude .theos --exclude packages "$ROOT/" "$MIRROR/"
  ROOT="$MIRROR"
  cd "$ROOT"
fi
# gzip packs the .deb in a fraction of the time bzip2 takes, and Theos only reads it once.
export THEOS_PLATFORM_DEB_COMPRESSION_TYPE="${THEOS_PLATFORM_DEB_COMPRESSION_TYPE:-gzip}"
FLEX_DEB="$ROOT/vendor/com.hopeless.autoflex_0.0.1_iphoneos-arm.deb"
# The bundle id is left alone by default, the way EeveeSpotify and the YouTube mods leave it. Rewriting
# it only works when it ends up equal to the App ID of the profile that signs the IPA, and this build
# has no idea what that profile will be -- it is picked later, in Feather or whatever else the person
# signing uses. A mismatched pair still installs, but MediaRemote launches the now playing app by its
# application-identifier entitlement, so tapping the lock screen card asks for a bundle that does not
# exist and nothing opens. Set BUNDLE_ID only if you know it matches your App ID; scripts/install.sh
# reads that App ID out of the profile and can do it safely.
BUNDLE_ID="${BUNDLE_ID:-}"
mkdir -p "$ROOT/out"

IN="" OUT="" WITH_FLEX=1 WITH_SAFARI=1 WITH_DOWNLOADS=1 WITH_EEVEE=1 WITH_TURKISH=1 INSTALL=0 NAME="" ICON="" CUSTOM_ICON=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) OUT="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --icon) ICON="$2"; shift 2 ;;
    --custom-icon) CUSTOM_ICON="$2"; shift 2 ;;
    --no-flex) WITH_FLEX=0; shift ;;
    --no-safari) WITH_SAFARI=0; shift ;;
    --no-downloads) WITH_DOWNLOADS=0; shift ;;
    --no-eevee) WITH_EEVEE=0; shift ;;
    --no-turkish) WITH_TURKISH=0; shift ;;
    --install) INSTALL=1; shift ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) IN="$1"; shift ;;
  esac
done
[ -n "$IN" ] || { echo "no IPA: put a decrypted Spotify .ipa in ipa/, or pass one (make build IPA=path.ipa)" >&2; exit 1; }
[ -f "$IN" ] || { echo "no such file: $IN" >&2; exit 1; }
[ -z "$CUSTOM_ICON" ] || [ -f "$CUSTOM_ICON" ] || { echo "no such picture: $CUSTOM_ICON" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing $1 -> $2" >&2; exit 1; }; }
need gmake "brew install make"
need ldid "brew install ldid"
need dpkg-deb "brew install dpkg"
need cyan "uv tool install 'cyan @ git+https://github.com/asdfzxcvbn/pyzule-rw'"
{ ls -d "$THEOS"/sdks/iPhoneOS*.sdk "$(xcode-select -p 2>/dev/null)"/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS*.sdk 2>/dev/null || true; } \
  | grep -qE 'iPhoneOS(2[6-9]|[3-9][0-9])\.' \
  || { echo "no iPhoneOS 26+ SDK: xcode-select an Xcode 26 or newer, or put the SDK in $THEOS/sdks" >&2; exit 1; }
# cyan skips -k with only a warning when its environment has no Pillow.
if [ -n "$ICON" ]; then
  [ -f "$ICON" ] || { echo "no such icon: $ICON" >&2; exit 1; }
  "$(dirname "$(readlink -f "$(command -v cyan)")")/python" -c 'import PIL' 2>/dev/null \
    || { echo "cyan has no Pillow for --icon -> uv tool install --force --with pillow 'cyan @ git+https://github.com/asdfzxcvbn/pyzule-rw'" >&2; exit 1; }
fi

APP_DIR="$(unzip -Z1 "$IN" | grep -oE '^Payload/[^/]+\.app/' | sort -u | head -1)"
[ -n "$APP_DIR" ] || { echo "no Payload/*.app in $IN" >&2; exit 1; }
SPOTIFY_VERSION="$(unzip -p "$IN" "${APP_DIR}Info.plist" > "$ROOT/out/.info.plist" && plutil -extract CFBundleShortVersionString raw -o - "$ROOT/out/.info.plist")"
rm -f "$ROOT/out/.info.plist"
# The name carries the mod's version and the Spotify version it was built on: the first is what the
# About page shows, and the second tells two builds of the same mod apart. VERSION overrides the tree's
# build version for a release build; otherwise update.json's version is read the way tweak/Makefile reads
# it, falling back to the alpha channel for a fork left behind by an older release. The version is exported
# so the tweak is compiled with the same string the IPA is named for.
MOD_VERSION="${VERSION:-$(python3 -c 'import json,sys; d = json.load(open(sys.argv[1])); print(d.get("version") or d["alpha"])' "$ROOT/update.json" 2>/dev/null || true)}"
: "${MOD_VERSION:=0.0.0}"
export VERSION="$MOD_VERSION"
OUT="${OUT:-$ROOT/out/PwEevee-$MOD_VERSION-Spotify-$SPOTIFY_VERSION.ipa}"
echo "==> PwEevee $MOD_VERSION on Spotify $SPOTIFY_VERSION -> $OUT"

# The flag table is generated rather than committed, so it always matches the IPA being built.
if [ ! -f "$ROOT/tweak/Sources/Shared/Flags/SGFlagList.m" ]; then
  echo "==> extracting the flag table (once, about 40 s)"
  python3 "$ROOT/scripts/extract-flags.py" "$IN"
fi

# Downloads are patched only for the Spotify build whose byte patterns were verified.
DOWNLOADS_DYLIB=""
SPOTIFY_IN="$IN"
if [ "$WITH_DOWNLOADS" = 1 ]; then
  echo "==> patching Spotify for Downloads"
  DL_RC=0
  python3 "$ROOT/extension/Downloads/tools/build_downloads.py" "$IN" \
    --out-ipa "$ROOT/out/.downloads-base.ipa" --out-dylib "$ROOT/out/SpotifyAudioProbe.dylib" >"$ROOT/out/.downloads.json" || DL_RC=$?
  case "$DL_RC" in
    0) IN="$ROOT/out/.downloads-base.ipa"; DOWNLOADS_DYLIB="$ROOT/out/SpotifyAudioProbe.dylib"; echo "    patched" ;;
    3) echo "    skipped: Downloads needs a verified Spotify 9.1.90 or 9.2.4 build" ;;
    *) echo "downloads patch failed (exit $DL_RC); rerun with --no-downloads to build without it" >&2; exit "$DL_RC" ;;
  esac
fi

echo "==> building tweak"
export THEOS
# Theos resolves its toolchain through `xcrun -sdk iphoneos`, which needs full Xcode. With only the
# Command Line Tools installed, name the tools directly instead.
if ! xcrun -sdk iphoneos --find clang >/dev/null 2>&1; then
  export TARGET_CC=clang TARGET_CXX=clang++ TARGET_LD=clang++ \
         TARGET_STRIP=strip TARGET_LIPO=lipo TARGET_CODESIGN_ALLOCATE=codesign_allocate TARGET_LIBTOOL=libtool
fi
# Theos builds its Swift support tools only at MAKELEVEL 0, and `make release` hands this script MAKELEVEL 1.
# The tweak itself only changes when its sources do, and a clean Theos build takes minutes, so the
# .deb from the last build is used again while nothing under tweak/ has moved. Icons, scripts and the
# IPA still go through the rest of the pipeline every time.
TWEAK_HASH="$( { find "$ROOT/tweak/Sources" "$ROOT/tweak/Makefile" "$ROOT/update.json" -type f \
                  -exec stat -f '%N %m %z' {} \; | LC_ALL=C sort
                 cat "$ROOT/update.json" 2>/dev/null || true
                 printf '\nversion %s\n' "$MOD_VERSION"
               } | shasum -a 256 | cut -d' ' -f1)"
if [ -f "$ROOT/out/.tweak-hash" ] && [ -f "$ROOT/out/.tweak-deb" ] \
   && [ "$(cat "$ROOT/out/.tweak-hash")" = "$TWEAK_HASH" ] \
   && [ -f "$(cat "$ROOT/out/.tweak-deb")" ]; then
  TWEAK_DEB="$(cat "$ROOT/out/.tweak-deb")"
  echo "    reusing $TWEAK_DEB (the tweak's sources have not changed)"
else
  env -u MAKELEVEL gmake -C "$ROOT/tweak" -j"$(sysctl -n hw.ncpu 2>/dev/null || echo 4)" clean package >/dev/null
  TWEAK_DEB="$(ls -t "$ROOT"/tweak/packages/*.deb | head -1)"
  printf '%s' "$TWEAK_HASH" > "$ROOT/out/.tweak-hash"
  printf '%s' "$TWEAK_DEB" > "$ROOT/out/.tweak-deb"
fi
echo "    $TWEAK_DEB"

FILES=("$TWEAK_DEB")
[ -n "$DOWNLOADS_DYLIB" ] && FILES+=("$DOWNLOADS_DYLIB")
[ "$WITH_FLEX" = 1 ] && FILES+=("$FLEX_DEB")

# EeveeSpotify rides along, so Mod Settings › EeveeSpotify has something to control. It is injected as it
# ships: its own dylib, its bundle beside the app, and its Swift protobuf framework. (Chroma is not bundled:
# it shared PwEevee's classes and keys and broke Spotify when the two ran together.)
# The package is kept in the repository as it ships (vendor/eevee/*.deb) rather than unpacked, so a fork
# carries one file and not a tree of binaries; it is unpacked here, the way a person installs it, and its
# dylib, its bundle and its protobuf framework are what ride along. An EeveeSpotify.dylib put in that folder
# by hand is used as it is instead.
EEVEE_DIR="$ROOT/vendor/eevee"
BUNDLED_EEVEE=0
if [ "$WITH_EEVEE" = 1 ] && [ ! -f "$EEVEE_DIR/EeveeSpotify.dylib" ]; then
  EEVEE_DEB="$(ls "$EEVEE_DIR"/*.deb 2>/dev/null | head -1 || true)"
  if [ -n "$EEVEE_DEB" ]; then
    echo "==> unpacking $(basename "$EEVEE_DEB")"
    UNPACK="$ROOT/out/.eevee"
    rm -rf "$UNPACK"
    mkdir -p "$UNPACK" "$ROOT/out/eevee"
    ( cd "$UNPACK" && ar -x "$EEVEE_DEB" && tar -xf data.tar.* )
    EEVEE_DYLIB="$(find "$UNPACK" -name EeveeSpotify.dylib -type f | head -1)"
    EEVEE_FW="$(find "$UNPACK" -name EeveeSwiftProtobuf.framework -type d | head -1)"
    EEVEE_BUNDLE="$(find "$UNPACK" -name EeveeSpotify.bundle -type d | head -1)"
    if [ -n "$EEVEE_DYLIB" ]; then cp "$EEVEE_DYLIB" "$ROOT/out/eevee/"; fi
    if [ -n "$EEVEE_FW" ]; then cp -R "$EEVEE_FW" "$ROOT/out/eevee/"; fi
    if [ -n "$EEVEE_BUNDLE" ]; then cp -R "$EEVEE_BUNDLE" "$ROOT/out/eevee/"; fi
    rm -rf "$UNPACK"
    EEVEE_DIR="$ROOT/out/eevee"
  fi
fi
if [ "$WITH_EEVEE" = 1 ] && [ -f "$EEVEE_DIR/EeveeSpotify.dylib" ]; then
  FILES+=("$EEVEE_DIR/EeveeSpotify.dylib")
  if [ -d "$EEVEE_DIR/EeveeSwiftProtobuf.framework" ]; then FILES+=("$EEVEE_DIR/EeveeSwiftProtobuf.framework"); fi
  if [ -d "$EEVEE_DIR/EeveeSpotify.bundle" ]; then FILES+=("$EEVEE_DIR/EeveeSpotify.bundle"); fi
  BUNDLED_EEVEE=1
  echo "    EeveeSpotify"
fi
# The Live Activity (Shared/LiveActivity) draws in a widget extension of its own.
if xcrun --sdk iphoneos --find swiftc >/dev/null 2>&1; then
  EXT_DIR="$ROOT/out/extension"
  unzip -p "$IN" "${APP_DIR}Info.plist" > "$ROOT/out/.info.plist"
  bash "$ROOT/scripts/build-extension.sh" "$ROOT/out/.info.plist" "$EXT_DIR"
  rm -f "$ROOT/out/.info.plist"
  FILES+=("$EXT_DIR/SpotifyGlassLiveActivity.appex")
else
  echo "==> no Xcode selected: building without the Live Activity extension"
fi

# Package the Safari link opener beside the Live Activity; it uses Spotify's normal URI scheme.
if [ "$WITH_SAFARI" = 1 ]; then
  echo "==> building the Safari link extension"
  SAFARI_DIR="$ROOT/out/safari-extension"
  unzip -p "$IN" "${APP_DIR}Info.plist" > "$ROOT/out/.safari-host.plist"
  export BUNDLE_ID
  bash "$ROOT/scripts/build-safari-extension.sh" "$ROOT/out/.safari-host.plist" "$SAFARI_DIR"
  rm -f "$ROOT/out/.safari-host.plist"
  FILES+=("$SAFARI_DIR/PwEeveeOpenSpotify.appex")
fi

# Spotify's widget reads what the app writes through App Group suites the re-signed IPA is not entitled
# to; this dylib, loaded by the app and by the widget, puts both on a group the signature does have.
echo "==> building the App Group shim"
GROUPS_DYLIB="$ROOT/out/SpotifyGlassAppGroups.dylib"
xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -dynamiclib -fobjc-arc -Os \
  -DPWEEVEE_VERSION=\"$MOD_VERSION\" -framework Foundation -framework Security \
  -install_name @rpath/SpotifyGlassAppGroups.dylib -o "$GROUPS_DYLIB" "$ROOT/extension/AppGroups/AppGroups.m"
FILES+=("$GROUPS_DYLIB")

# The mod's own text in Turkish while Spotify itself runs in Turkish (extension/Turkish), so lyrics,
# Sing, Downloads, the alerts and the tour follow too. It returns before hooking anything in any other
# language, and it only rewrites text drawn by the tweak's own dylibs.
if [ "$WITH_TURKISH" = 1 ]; then
  echo "==> building the Turkish translation"
  TURKISH_DYLIB="$ROOT/out/PwEeveeTurkish.dylib"
  xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -dynamiclib -fobjc-arc -Os \
    -DPWEEVEE_VERSION=\"$MOD_VERSION\" -framework Foundation -framework UIKit -framework QuartzCore \
    -Wl,-sectcreate,__TEXT,__pwee_tr,"$ROOT/extension/Turkish/tr.json" \
    -install_name @rpath/PwEeveeTurkish.dylib -o "$TURKISH_DYLIB" "$ROOT/extension/Turkish/Turkish.m"
  FILES+=("$TURKISH_DYLIB")
fi

echo "==> injecting"
# -w drops the Watch app: its companion-app key would still name com.spotify.client and block the install.
unzip -p "$IN" "${APP_DIR}Info.plist" > "$ROOT/out/.info.plist"
python3 "$ROOT/scripts/merge-local-network-plist.py" "$ROOT/out/.info.plist" \
  "$ROOT/plist/liquid-glass.plist" "$ROOT/out/.injection.plist"
rm -f "$ROOT/out/.info.plist"
# What rode along, so Mod Settings › EeveeSpotify can say a mod is in this build rather than installed beside it.
if [ "$BUNDLED_EEVEE" = 1 ]; then
  plutil -insert PwEeveeBundledMods -json '["EeveeSpotify"]' "$ROOT/out/.injection.plist"
  echo "    bundling EeveeSpotify"
fi
cyan -i "$IN" -o "$OUT" -f "${FILES[@]}" -l "$ROOT/out/.injection.plist" ${BUNDLE_ID:+-b "$BUNDLE_ID"} ${NAME:+-n "$NAME"} ${ICON:+-k "$ICON"} -w -s --overwrite
rm -f "$ROOT/out/.injection.plist"

# A base IPA that another mod built carries that mod's copy of the Safari link opener too, and two of them in
# one app make Safari list "Open in Spotify" twice, with nothing to choose between the rows. Only this build's
# own extension ships, so every other opener bundle in the payload goes, before anything else rewrites it.
OWN_APPEX="${APP_DIR}PlugIns/PwEeveeOpenSpotify.appex"
# The listing goes to a file: `unzip -Z1 | grep -q` under pipefail answers for unzip's SIGPIPE (141), not for
# the match, so the check would quietly never fire.
ENTRIES="$ROOT/out/.payload-entries.txt"
unzip -Z1 "$OUT" > "$ENTRIES"
FOREIGN_OPENERS="$(grep -oE "${APP_DIR}PlugIns/[A-Za-z0-9_.-]+OpenSpotify\.appex" "$ENTRIES" \
                   | sort -u | grep -vxF "$OWN_APPEX" || true)"
if [ -n "$FOREIGN_OPENERS" ]; then
  while IFS= read -r appex; do
    echo "==> dropping another mod's Open in Spotify extension: ${appex##*/}"
    # The pattern carries no trailing slash: the archive has the bundle's files, and whether it also lists
    # the directory itself is up to zip. Both go.
    zip -qd "$OUT" "$appex*" \
      || { echo "could not remove $appex from $OUT" >&2; exit 1; }
  done <<< "$FOREIGN_OPENERS"
  unzip -Z1 "$OUT" > "$ENTRIES"
  while IFS= read -r appex; do
    if grep -qF "$appex" "$ENTRIES"; then
      echo "$appex is still in $OUT" >&2
      exit 1
    fi
  done <<< "$FOREIGN_OPENERS"
fi
rm -f "$ENTRIES"

echo "==> loading the App Group shim in the home screen widget"
WIDGET_BIN="${APP_DIR}PlugIns/WidgetExtension.appex/WidgetExtension"
if unzip -l "$OUT" "$WIDGET_BIN" >/dev/null 2>&1; then
  PATCH="$(mktemp -d)"
  unzip -q "$OUT" "$WIDGET_BIN" -d "$PATCH"
  python3 "$ROOT/scripts/insert-dylib.py" "$PATCH/$WIDGET_BIN" @rpath/SpotifyGlassAppGroups.dylib
  # A base from before the injector knew weak links already carries the command, and the injector
  # then added a second; dyld refuses a bundle that links one dylib twice.
  python3 "$ROOT/scripts/fix-load-commands.py" "$PATCH/$WIDGET_BIN"
  # Fakesigned again with its own entitlements, the way cyan -s left it, for TrollStore.
  ldid -e "$PATCH/$WIDGET_BIN" > "$PATCH/ents.plist"
  ldid -S"$PATCH/ents.plist" "$PATCH/$WIDGET_BIN"
  OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
  (cd "$PATCH" && zip -q "$OUT_ABS" "$WIDGET_BIN")
  rm -rf "$PATCH"
else
  echo "    no WidgetExtension.appex in this IPA"
fi

# A dylib the injector adds can be left behind as an identity command in the executable, which iOS 27
# refuses to launch ("found LC_ID_DYLIB found in non-MH_DYLIB"). The command number is all that moves,
# and the binary is signed again the way the widget was.
echo "==> checking the executable's load commands"
LOADFIX="$(mktemp -d)"
MAIN_BIN="${APP_DIR}$(basename "${APP_DIR%/}" .app)"
if unzip -l "$OUT" "$MAIN_BIN" >/dev/null 2>&1; then
  unzip -q "$OUT" "$MAIN_BIN" -d "$LOADFIX"
  python3 "$ROOT/scripts/fix-load-commands.py" "$LOADFIX/$MAIN_BIN"
  ldid -e "$LOADFIX/$MAIN_BIN" > "$LOADFIX/ents.plist" 2>/dev/null || true
  ldid -S"$LOADFIX/ents.plist" "$LOADFIX/$MAIN_BIN" 2>/dev/null || ldid -S "$LOADFIX/$MAIN_BIN"
  OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
  (cd "$LOADFIX" && zip -q "$OUT_ABS" "$MAIN_BIN")
else
  echo "    no ${MAIN_BIN} in this IPA"
fi
rm -rf "$LOADFIX"

# The injector leaves the payload dylibs ldid-signed. The official build carries the four PwEevee-built
# dylibs as codesign-ad-hoc (EeveeSpotify stays ldid), and some sideloaders keep those signatures while they
# drop the ldid ones. Sign them the same way after injection, so the phone loads the whole tweak.
# Current iOS also refuses a dylib with no LC_UUID (the tweak used to be linked with -Wl,-no_uuid, and the
# downloaded probe is built that way), so repair each payload file before it is signed.
echo "==> signing the dylib payload"
SIGN_DIR="$(mktemp -d)"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
for LIB in spotifyglass SpotifyAudioProbe PwEeveeTurkish SpotifyGlassAppGroups; do
  ENTRY="${APP_DIR}Frameworks/$LIB.dylib"
  if unzip -l "$OUT" "$ENTRY" >/dev/null 2>&1; then
    unzip -q "$OUT" "$ENTRY" -d "$SIGN_DIR"
    python3 "$ROOT/scripts/ensure-uuid.py" "$SIGN_DIR/$ENTRY" || { echo "could not add a UUID to $LIB" >&2; exit 1; }
    codesign --force --sign - "$SIGN_DIR/$ENTRY" >/dev/null 2>&1 || { echo "could not sign $LIB" >&2; exit 1; }
    (cd "$SIGN_DIR" && zip -q "$OUT_ABS" "$ENTRY")
    rm -rf "$SIGN_DIR"; mkdir -p "$SIGN_DIR"
  fi
done
rm -rf "$SIGN_DIR"

echo "==> adding the alternate app icons"
# A failure leaves the IPA as it was, without them; Mod > App icon then does not show.
CUSTOM_ICON_SRC="$CUSTOM_ICON" bash "$ROOT/scripts/app-icons.sh" "$OUT" || echo "    the app icons failed: building without them"

if [ -n "${EXT_DIR:-}" ]; then
  echo "==> adding the Live Activity intents to Spotify's App Intents metadata"
  python3 "$ROOT/scripts/merge-appintents.py" "$OUT" "$APP_DIR" "$EXT_DIR/app/Metadata.appintents"
fi

[ "$IN" != "$SPOTIFY_IN" ] && rm -f "$IN" "$ROOT/out/.downloads.json"

if [ -n "$DOWNLOADS_DYLIB" ]; then
  echo "==> verifying Downloads in the finished IPA"
  python3 "$ROOT/extension/Downloads/tools/verify_downloads.py" "$OUT"
fi

echo "==> checking every Mach-O has a UUID"
python3 "$ROOT/scripts/check-uuid.py" "$OUT" || exit 1

if [ -n "$MIRROR" ]; then
  mkdir -p "$REAL_ROOT/out"
  cp -f "$OUT" "$REAL_ROOT/out/$(basename "$OUT")"
  OUT="$REAL_ROOT/out/$(basename "$OUT")"
fi
echo "==> done: $OUT"
[ "$INSTALL" = 1 ] && exec bash "$ROOT/scripts/install.sh" "$OUT"
exit 0
