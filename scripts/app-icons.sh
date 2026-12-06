#!/usr/bin/env bash
# Puts the mod's app icons into a built IPA as alternate icons, for Mod > App icon.
#
#   scripts/app-icons.sh <out.ipa>   (pipeline.sh runs it)
#
# The library is one folder per group, one .icon bundle per icon, listed in this order:
#
#   icons/Official/*.icon     Spotify's own looks (Spotify.icon is the stock icon itself)
#   icons/PwEevee/*.icon      the icons PwEevee drew
#   icons/Eevee/*.icon        the rest, from EeveeSpotify
#   icons/Community/*.icon    icons people published for PwEevee; drop a bundle in and it ships
#   icons/Seasonal/*.icon     the ones for a time of year (winter, Christmas, Halloween, summer)
#
# The folder an icon is in is the group it appears under, so a new icon is dropped into the folder it
# belongs to and nothing else is edited. The bundle's name is the icon's name, and it is the
# CFBundleAlternateIcons key (SGAppIcon<Name>) the app asks for.
#
# Each alternate ships as the icon files iOS has always read (CFBundleIconFiles: a 120 px and a 180 px
# picture, and the two iPad sizes), which is what the Home Screen actually draws for an alternate icon;
# an asset-catalog-only alternate (CFBundleIconName) came out as the blank "unknown app" picture on
# iOS 26 and 27. ictool draws a 180 px picture of every icon for the list in Mod > App icon, and those
# pictures are the icon files' source.
#
# SGAppIconCustom is one more alternate, backed by plain files the app can rewrite: Mod > App icon >
# Custom icon writes the picture the person made into those files and asks iOS for it.
#
# Without Xcode 26's Icon Composer the IPA is left as it was and the setting is not offered.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$1"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
APP_DIR="$(unzip -Z1 "$OUT" | grep -oE '^Payload/[^/]+\.app/' | sort -u | head -1)"
ICTOOL="$(xcode-select -p 2>/dev/null)/../Applications/Icon Composer.app/Contents/Executables/ictool"
ICONS="$ROOT/icons"
# Drawing the library takes a while, so what ictool drew is kept and used again until an icon changes.
# Nothing in the cache is shipped: it only ever holds this build's own output.
CACHE_ROOT="$ROOT/out/.icons-cache"
CUSTOM_ICON="SGAppIconCustom"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

skip() { echo "    $1: no alternate app icons in this build"; exit 0; }
[ -x "$ICTOOL" ] || skip "no Icon Composer (Xcode 26 or newer)"
[ -d "$ICONS" ] || skip "no icons folder"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
unzip -q "$OUT" "${APP_DIR}Info.plist" "${APP_DIR}Assets.car" -d "$WORK"
PLIST="$WORK/${APP_DIR}Info.plist"
PREVIEWS="$WORK/${APP_DIR}SGAppIconPreviews"
CATALOG_ART="$WORK/catalog-art"
TSV="$WORK/icons.tsv"
mkdir -p "$PREVIEWS" "$CATALOG_ART"

# car-tool is small, but compiling it on every build costs a second or two.
mkdir -p "$ROOT/out/.cache"
CAR_TOOL="$ROOT/out/.cache/car-tool"
if [ ! -x "$CAR_TOOL" ] || [ "$ROOT/scripts/car-tool.m" -nt "$CAR_TOOL" ]; then
  xcrun clang -fobjc-arc -framework Foundation -F/System/Library/PrivateFrameworks -framework CoreUI -lcompression \
    "$ROOT/scripts/car-tool.m" -o "$CAR_TOOL.$$" 2>/dev/null && mv "$CAR_TOOL.$$" "$CAR_TOOL" || skip "car-tool did not build"
fi

# --- the library: group folder, bundle name, title, in the order the app lists them ---------------

RANK="0 Official
1 PwEevee
2 Eevee
3 Community
4 Seasonal"
# The bundle name is the icon's name; the list shows it with its words apart, so EeveeSpotifyAstaLiebe reads as
# "Eevee Spotify Asta Liebe" and WINTER as "Winter".
title_of() {
  printf '%s' "$1" | sed -E -e 's/[_()-]+/ /g' -e 's/([a-z0-9])([A-Z])/\1 \2/g' \
    -e 's/([A-Za-z])([0-9])/\1 \2/g' -e 's/  +/ /g' \
    | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^[A-Z0-9]+$/) $i = toupper(substr($i, 1, 1)) tolower(substr($i, 2)); print }'
}

# An icon's name carries the group it was drawn for (EeveeSpotify-Asta_Liebe(Green)), and moving a bundle
# into another group — the seasonal ones into Seasonal — must not rename it, or the icon somebody picked
# would be a different alternate after the update. So the title drops whatever comes before the first
# dash and the rest is the name the list shows.
image_title() {
  case "$1" in *-*) title_of "${1#*-}" ;; *) title_of "$1" ;; esac
}

rank() {
  local line
  while IFS= read -r line; do
    [ "${line#* }" = "$1" ] && { echo "${line%% *}"; return; }
  done <<< "$RANK"
  echo 9
}

# The file name iOS looks for, from the icon's name: brackets and spaces would make some of these fail to
# resolve, and the Home Screen then draws the blank "unknown app" picture. The plist key keeps the name.
file_name() { printf '%s' "$1" | sed -E 's/[^A-Za-z0-9._-]/_/g'; }

# One line per icon: rank, group, title, bundle, and the file name the pictures are written under. The
# plist and the catalog both take that last column, so there is one slug rule for both.
: > "$TSV"
while IFS= read -r bundle; do
  group="$(basename "$(dirname "$bundle")")"
  name="$(basename "$bundle" .icon)"
  printf '%s\t%s\t%s\t%s\t%s\n' "$(rank "$group")" "$group" "$(image_title "$name")" \
    "$bundle" "$(file_name "$name")" >> "$TSV"
done < <(find "$ICONS" -mindepth 2 -maxdepth 2 -name '*.icon' -type d | LC_ALL=C sort)
LC_ALL=C sort -t $'\t' -k1,1n -k3,3 "$TSV" -o "$TSV"
[ -s "$TSV" ] || skip "no icons in $ICONS"

NEEDS_LOGO=0
while IFS=$'\t' read -r _ group title bundle base; do
  grep -q 'Logo.svg' "$bundle/icon.json" 2>/dev/null && NEEDS_LOGO=1
done < "$TSV"
if [ "$NEEDS_LOGO" = 1 ]; then
  "$CAR_TOOL" svg "$WORK/${APP_DIR}Assets.car" AppIcon_Assets/Logo "$WORK/Logo.svg" || skip "no logo in Spotify's icon"
fi

python3 - "$TSV" "$WORK/${APP_DIR}SGAppIconCatalog.json" "$RANK" <<'EOF'
import json, sys
tsv, path, rank = sys.argv[1], sys.argv[2], sys.argv[3]
seen, icons = [], []
for line in open(tsv):
    _, group, title, bundle, _file = line.rstrip("\n").split("\t")
    if group not in seen:
        seen.append(group)
    icons.append({"file": bundle[:-5].split("/")[-1], "title": title, "category": group})
# Every group the library declares is listed even when it holds no icons yet: Community is where icons
# people publish land, and a setting that is not there until the first one arrives reads as missing.
# The picker draws such a group with one row that says it is empty.
declared = [line.split(" ", 1)[1] for line in rank.splitlines() if " " in line]
categories = [g for g in declared if g] + [g for g in seen if g not in declared]
with open(path, "w") as f:
    json.dump({"categories": categories, "icons": icons}, f, indent=2)
    f.write("\n")
EOF

# --- pictures for the list, and the icon files they make ------------------------------------------

# A bitmap icon carries its own artwork, so sips draws it in the right colours in a few milliseconds. A
# colourway is an Icon Composer document whose layers name the Spotify logo, which lives in the IPA's
# own catalog: the bundle is copied with the logo beside it and ictool draws that one.
cp "$ROOT/scripts/icon-dark.py" "$WORK/icon-dark.py" && chmod +x "$WORK/icon-dark.py"

# Designs that belong to the light style only: a white or pale panel stays white in Dark, so the tile and
# the row keep the picture as drawn (Spotify Light and Arcs Light are the two of them). One list, asked
# where the dark picture is drawn, where the catalog set is built and where an older dark picture is swept.
LIGHT_WORDS="White Light Paper Frost Glass Mono"
light_anyway() {   # <name>
  local word
  for word in $LIGHT_WORDS; do [[ "$1" == *"$word"* ]] && return 0; done
  return 1
}

cat > "$WORK/one-preview.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
BUNDLE="$1"; NAME="$2"; PREVIEWS="$3"; CATALOG="$4"; ICTOOL="$5"; LOG="$6"; LOGO="$7"
LIGHT="${8:-}"
DARKER="$(dirname "$0")/icon-dark.py"

light_anyway() {   # <name>; a design meant to be light has no dark picture at all
  local word
  for word in $LIGHT; do [[ "$1" == *"$word"* ]] && return 0; done
  return 1
}
TMP="$(mktemp -d)"
COPY="$BUNDLE"

# The Dark icon style's picture: the light picture with the panel behind the artwork painted the
# system's dark background, so a white or pale icon belongs to the light style and the dark style gets
# the app background. The artwork itself is untouched — tinting the document's fill instead recolours
# the icons drawn as a mask (Winter 2's green circle turns whatever colour the fill is), so the render
# is what is repainted. Nothing is written when the picture has no light panel to repaint.
dark_panel() {
  # A design meant to be light stays light in both appearances, so it has no dark picture at all.
  if light_anyway "$NAME"; then rm -f "$CATALOG/$NAME-dark.png"; return 0; fi
  # A panel enclosed by the artwork itself (a white disc inside a wreath) has no way in from the border,
  # so such an icon carries a file named `repaint-all` and every light pixel is repainted.
  local everywhere=""
  [ -f "$BUNDLE/repaint-all" ] && everywhere="--all"
  "$DARKER" "$CATALOG/$NAME.png" "$CATALOG/$NAME-dark.png" $everywhere >/dev/null 2>&1 \
    || rm -f "$CATALOG/$NAME-dark.png"
}

if grep -q 'Logo.svg' "$BUNDLE/icon.json" 2>/dev/null; then
  cp -R "$BUNDLE" "$TMP/$(basename "$BUNDLE")" 2>/dev/null
  COPY="$TMP/$(basename "$BUNDLE")"
  mkdir -p "$COPY/Assets"
  [ -f "$LOGO" ] && cp "$LOGO" "$COPY/Assets/Logo.svg"
else
  # An icon whose artwork fills its tile edge to edge, drawn without a panel of its own, carries a file
  # named `panelled`: the picture is laid on a panel at 75% the way the other PwEevee icons are — white
  # for the light style and the app background for the dark one. Padding leaves the artwork untouched,
  # which drawing the document does not: ictool tints a fill-less image layer with the document colour.
  if [ -f "$BUNDLE/panelled" ]; then
    ART="$(ls "$BUNDLE"/Assets/*.png 2>/dev/null | head -1)"
    # The artwork sits at the size its own document gives it, so the panel around it is the margin the
    # icon was drawn with.
    SCALE="$(python3 -c 'import json, sys; doc = json.load(open(sys.argv[1])); layer = doc["groups"][0]["layers"][0]; print(layer.get("position", {}).get("scale", 0.75))' "$BUNDLE/icon.json" 2>/dev/null || echo 0.75)"
    SIDE="$(python3 -c "print(max(1, min(1024, int(round(1024 * $SCALE)))))" 2>/dev/null || echo 768)"
    if [ -n "$ART" ] && sips -Z "$SIDE" "$ART" -s format png --out "$TMP/art.png" >/dev/null 2>&1; then
      sips -p 1024 1024 --padColor FFFFFF "$TMP/art.png" -s format png --out "$CATALOG/$NAME.png" >/dev/null 2>&1
      sips -p 1024 1024 --padColor 1C1C1E "$TMP/art.png" -s format png --out "$CATALOG/$NAME-dark.png" >/dev/null 2>&1
      sips -Z 180 "$CATALOG/$NAME.png" -s format png --out "$PREVIEWS/$NAME.png" >/dev/null 2>&1
      sips -Z 180 "$CATALOG/$NAME-dark.png" -s format png --out "$PREVIEWS/$NAME-dark.png" >/dev/null 2>&1
      rm -rf "$TMP"
      exit 0
    fi
  fi
  ART="$(ls "$BUNDLE"/Assets/*.png 2>/dev/null | head -1)"
  if [ -n "$ART" ] && sips -Z 180 "$ART" -s format png --out "$PREVIEWS/$NAME.png" >/dev/null 2>&1; then
    sips -Z 1024 "$ART" -s format png --out "$CATALOG/$NAME.png" >/dev/null 2>&1
    dark_panel
    rm -rf "$TMP"
    exit 0
  fi
fi

# ictool sometimes writes a blank picture and still exits 0 — roughly one export in three for some
# documents — which would ship an empty icon. A real 180 px drawing is tens of KB, so anything under
# 2 KB is drawn again, and each attempt draws to a scratch name: a failed attempt must not leave a
# blank where the good picture was, or the blank is what ships.
for ATTEMPT in 1 2 3 4 5 6; do
  rm -f "$TMP/preview.png" "$TMP/catalog.png"
  # The list's 180 px picture, and the 1024 px one the icon's catalog set is built from.
  if "$ICTOOL" "$COPY" --export-image --output-file "$TMP/preview.png" --platform iOS \
      --rendition Default --width 60 --height 60 --scale 3 >/dev/null 2>&1 && \
     [ "$(stat -f%z "$TMP/preview.png" 2>/dev/null || echo 0)" -gt 2048 ] && \
     "$ICTOOL" "$COPY" --export-image --output-file "$TMP/catalog.png" --platform iOS \
      --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null 2>&1 && \
     [ "$(stat -f%z "$TMP/catalog.png" 2>/dev/null || echo 0)" -gt 4096 ]; then
    mv "$TMP/preview.png" "$PREVIEWS/$NAME.png"
    mv "$TMP/catalog.png" "$CATALOG/$NAME.png"
    dark_panel
    rm -rf "$TMP"
    exit 0
  fi
  sleep 1
done
rm -rf "$TMP"
echo "$NAME" >> "$LOG"
EOF
chmod +x "$WORK/one-preview.sh"

cat > "$WORK/previews.sh" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
PREVIEWS="$1"; CATALOG="$2"; ICTOOL="$3"; LOG="$4"; ONE="$5"; LOGO="$6"; LIGHT="$7"; shift 7
while [ "$#" -ge 2 ]; do
  BUNDLE="$1"; NAME="$2"; shift 2
  "$ONE" "$BUNDLE" "$NAME" "$PREVIEWS" "$CATALOG" "$ICTOOL" "$LOG" "$LOGO" "$LIGHT"
done
EOF
chmod +x "$WORK/previews.sh"

render_previews() {
  rm -rf "$WORK/previews"; mkdir -p "$WORK/previews"
  : > "$WORK/nopreview"
  : > "$WORK/pairs.txt"
  while IFS=$'\t' read -r _ group title bundle base; do
    printf '%s %s\n' "$bundle" "$(basename "$bundle" .icon)" >> "$WORK/pairs.txt"
  done < "$TSV"
  xargs -n2 -P "$JOBS" "$WORK/previews.sh" "$WORK/previews" "$WORK/catalog-art" "$ICTOOL" "$WORK/nopreview" \
    "$WORK/one-preview.sh" "$WORK/Logo.svg" "$LIGHT_WORDS" < "$WORK/pairs.txt" || true
  cp -R "$WORK/previews/." "$PREVIEWS/" 2>/dev/null || true
  cp -R "$WORK/catalog-art/." "$CATALOG_ART/" 2>/dev/null || true
  if [ -s "$WORK/nopreview" ]; then
    echo "    ictool could not draw: $(tr '\n' ' ' < "$WORK/nopreview")"
  fi
  return 0
}

# What the pictures depend on: the icons themselves and the logo taken from this IPA. The version is
# bumped whenever how a picture is drawn changes, since the drawing code is not part of the key.
PREVIEW_VERSION=13
KEY="$( { echo "previews $PREVIEW_VERSION"; find "$ICONS" -type f \( -name 'icon.json' -o -name '*.png' -o -name '*.svg' \) \
            -exec stat -f '%N %m %z' {} \; | LC_ALL=C sort
          cat "$WORK/Logo.svg" 2>/dev/null || true
        } | shasum -a 256 | cut -d' ' -f1)"
CACHE="$CACHE_ROOT/$KEY"
if [ -f "$CACHE/Assets.car" ] && [ -d "$CACHE/previews" ] && [ -d "$CACHE/catalog-art" ]; then
  cp -R "$CACHE/previews/." "$PREVIEWS/" 2>/dev/null || true
  cp -R "$CACHE/catalog-art/." "$CATALOG_ART/" 2>/dev/null || true
  echo "    reused the pictures drawn last time"
else
  render_previews
  mkdir -p "$CACHE/previews" "$CACHE/catalog-art"
  cp -R "$WORK/previews/." "$CACHE/previews/" 2>/dev/null || true
  cp -R "$WORK/catalog-art/." "$CACHE/catalog-art/" 2>/dev/null || true
  printf 'cached\n' > "$CACHE/Assets.car"   # the pictures are what this cache holds now
fi

# The icon files iOS reads for an alternate: 120 px and 180 px for the 60 pt Home Screen icon, and the
# two iPad sizes. The 180 px picture the list uses is the source; icon-file crops the margin and the
# shadow around the icon's own shape away, so the file fills its icon.
ICON_FILE="$ROOT/out/.cache/icon-file"
if [ ! -x "$ICON_FILE" ] || [ "$ROOT/scripts/icon-file.m" -nt "$ICON_FILE" ]; then
  xcrun clang -fobjc-arc -framework Foundation -framework CoreGraphics -framework ImageIO \
    "$ROOT/scripts/icon-file.m" -o "$ICON_FILE.$$" 2>/dev/null && mv "$ICON_FILE.$$" "$ICON_FILE"
fi

icon_file() {   # <picture> <out> <size>
  [ -x "$ICON_FILE" ] && "$ICON_FILE" "$1" "$2" "$3" 2>/dev/null && return 0
  sips -z "$3" "$3" "$1" -s format png --out "$2" >/dev/null 2>&1
}

# icon-file crops the margin around the artwork away, which is what fills the tile; a design drawn
# smaller on purpose (its document scales the layer down) carries a file named `unframed`, and its
# picture is kept as drawn, margin and all.
framed_icon() {   # <bundle> <picture> <out> <size>
  if [ -f "$1/unframed" ]; then
    sips -z "$4" "$4" "$2" -s format png --out "$3" >/dev/null 2>&1
  else
    icon_file "$2" "$3" "$4"
  fi
}

ICON_FILES="$WORK/icons"
mkdir -p "$ICON_FILES"
while IFS=$'\t' read -r _ group title bundle base; do
  name="$(basename "$bundle" .icon)"
  # A design that stays light ships no dark picture; an older build may have left one in the folder.
  if light_anyway "$name"; then rm -f "$PREVIEWS/$name-dark.png"; fi
  [ "$name" = Spotify ] && continue
  source="$PREVIEWS/$name.png"
  [ -f "$source" ] && [ "$(stat -f%z "$source" 2>/dev/null || echo 0)" -gt 2048 ] \
    || { echo "    no picture for $name; it is left out of this build"; continue; }
  framed_icon "$bundle" "$source" "$ICON_FILES/${base}60x60@2x.png" 120
  framed_icon "$bundle" "$source" "$ICON_FILES/${base}60x60@3x.png" 180
  framed_icon "$bundle" "$source" "$ICON_FILES/${base}76x76@2x~ipad.png" 152
  framed_icon "$bundle" "$source" "$ICON_FILES/${base}83.5x83.5@2x~ipad.png" 167
  # The list draws the Dark style's picture too, so a row follows the app's appearance the way the tile
  # does. A picture with no dark panel ships none, and the row shows the light one either way.
  if [ -f "$CATALOG_ART/$name-dark.png" ]; then
    sips -Z 180 "$CATALOG_ART/$name-dark.png" -s format png --out "$PREVIEWS/$name-dark.png" >/dev/null 2>&1 || true
  fi
done < "$TSV"

# --- the appearance-aware catalog -----------------------------------------------------------------

# A file-backed alternate has no way to say what it should look like in the Dark icon style: the only
# keys an alternate takes are CFBundleIconFiles and UIPrerenderedIcon, so the system segments the one
# picture it has and derives the rest, which darkens some designs and dims others. A catalog icon set
# carries appearances, so each icon gets one whose Dark image is the same picture: the system then has
# a variant for that style and draws it unchanged, and the designs meant to be light stay light.
HAVE_CATALOG=0
CATALOG="$WORK/catalog/Test.xcassets"
mkdir -p "$CATALOG"
while IFS=$'\t' read -r _ group title bundle base; do
  name="$(basename "$bundle" .icon)"
  [ "$name" = Spotify ] && continue
  [ -f "$CATALOG_ART/$name.png" ] && [ "$(stat -f%z "$CATALOG_ART/$name.png" 2>/dev/null || echo 0)" -gt 4096 ] || continue
  iconset="$CATALOG/SGAppIcon$name.appiconset"
  mkdir -p "$iconset"
  # Same crop as the icon files, so the catalog icon is the picture the Home Screen already draws.
  framed_icon "$bundle" "$CATALOG_ART/$name.png" "$iconset/any.png" 1024
  # The Dark icon style gets its own picture: the same artwork on the system's dark background, so a
  # white or pale panel belongs to the light style only. An icon meant to be white or light keeps the
  # same picture in Dark, so the system has nothing to darken; anything with neither carries no dark
  # image and iOS derives one the way it did before.
  dark=0
  if light_anyway "$name"; then
    cp "$iconset/any.png" "$iconset/dark.png" && dark=1
  elif [ -f "$CATALOG_ART/$name-dark.png" ]; then
    framed_icon "$bundle" "$CATALOG_ART/$name-dark.png" "$iconset/dark.png" 1024 && dark=1
  fi
  if [ "$dark" = 1 ]; then
    cat > "$iconset/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "any.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "dark.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  else
    cat > "$iconset/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "any.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  fi
done < "$TSV"

# The sets are compiled by actool and copied into Spotify's own catalog: the app has one, it holds every
# picture Spotify draws, and it cannot be rebuilt from sources nobody has. car-tool copies ours in, the
# icon renditions included, and the plist names each one (CFBundleIconName) beside the files it already
# ships, so a build without a catalog keeps working the way it did.
CATALOG_ICONS="$(ls -d "$CATALOG"/*.appiconset 2>/dev/null | wc -l | tr -d ' ')"
if [ "${CATALOG_ICONS:-0}" -gt 0 ] && [ -x "$CAR_TOOL" ] && xcrun --find actool >/dev/null 2>&1; then
  CATALOG_OUT="$WORK/catalog-out"
  mkdir -p "$CATALOG_OUT"
  # An older build's alternate icons live in Spotify's catalog under the same SGAppIcon names. Remove
  # them before merging this build's catalog: keeping them leaves Chroma's renditions in the package and
  # makes the merge fail when two icons hash to one identifier.
  "$CAR_TOOL" strip "$WORK/${APP_DIR}Assets.car" SGAppIcon || echo "    catalog: old alternate icons could not be stripped"
  if xcrun actool "$CATALOG" --compile "$CATALOG_OUT" --platform iphoneos --minimum-deployment-target 26.0 \
       --include-all-app-icons --output-partial-info-plist "$WORK/catalog.plist" \
       --target-device iphone --target-device ipad >"$WORK/actool.log" 2>&1; then
    if "$CAR_TOOL" merge "$WORK/${APP_DIR}Assets.car" "$CATALOG_OUT/Assets.car"; then
      # The catalog's bitmap index is stale after a merge; assetutil rebuilds it.
      xcrun assetutil -U "$WORK/${APP_DIR}Assets.car" >/dev/null 2>&1 || true
      HAVE_CATALOG=1
      echo "    catalog: $CATALOG_ICONS icon sets"
    else
      echo "    catalog: the merge failed; the icons stay file-backed"
    fi
  else
    echo "    catalog: actool could not compile the icon sets; the icons stay file-backed"
  fi
fi

# A picture given to the build is cover-cropped to a square: the editor's own crop is not available at
# build time, and sips alone can fill the tile without bars.
square_picture() {   # <picture> <out>
  local w h tmp
  tmp="$WORK/.custom-raw.png"
  w="$(sips -g pixelWidth "$1" 2>/dev/null | awk '/pixelWidth/{print $2}')"
  h="$(sips -g pixelHeight "$1" 2>/dev/null | awk '/pixelHeight/{print $2}')"
  [ -n "$w" ] && [ -n "$h" ] || return 1
  if [ "$w" -ge "$h" ]; then
    sips --resampleHeight 1024 "$1" --out "$tmp" >/dev/null 2>&1 || return 1
  else
    sips --resampleWidth 1024 "$1" --out "$tmp" >/dev/null 2>&1 || return 1
  fi
  sips -c 1024 1024 "$tmp" --out "$2" >/dev/null 2>&1
}

# --- the Custom icon's files -----------------------------------------------------------------------

# SGAppIconCustom's artwork is three plain files in the app that Mod > App icon > Custom icon rewrites
# and asks iOS for. What ships is the stock Spotify icon unless the build was given a picture with
# --custom-icon: on a signed sideload the app's own folder is read-only, so nothing can rewrite those
# files on the phone, and baking them in at build time is the way to have a custom icon there.
CUSTOM_ART="$(ls "$ICONS"/Official/Spotify.icon/Assets/*.png 2>/dev/null | head -1 || true)"
HAVE_CUSTOM=0
if [ -n "${CUSTOM_ICON_SRC:-}" ]; then
  if square_picture "$CUSTOM_ICON_SRC" "$WORK/custom.png"; then
    HAVE_CUSTOM=1
    echo "    custom icon: $(basename "$CUSTOM_ICON_SRC") (picked in Mod > App icon > Custom icon)"
  else
    echo "    custom icon: $CUSTOM_ICON_SRC could not be read; the stock picture ships instead"
  fi
fi
if [ "$HAVE_CUSTOM" = 0 ] && [ -n "$CUSTOM_ART" ]; then
  cp "$CUSTOM_ART" "$WORK/custom.png" && HAVE_CUSTOM=1
elif [ "$HAVE_CUSTOM" = 0 ]; then
  mkdir -p "$WORK/art" && cp -R "$ICONS/Official/Spotify.icon" "$WORK/art/Spotify.icon"
  if [ -f "$WORK/Logo.svg" ]; then
    mkdir -p "$WORK/art/Spotify.icon/Assets"
    cp "$WORK/Logo.svg" "$WORK/art/Spotify.icon/Assets/Logo.svg"
  fi
  for ATTEMPT in 1 2 3; do
    "$ICTOOL" "$WORK/art/Spotify.icon" --export-image --output-file "$WORK/custom.png" --platform iOS \
      --rendition Default --width 1024 --height 1024 --scale 1 >/dev/null 2>&1 && { HAVE_CUSTOM=1; break; }
    sleep 1
  done
fi
if [ "$HAVE_CUSTOM" = 1 ]; then
  mkdir -p "$WORK/custom"
  # Two names for the same icon: the app rewrites the files and moves to the other name, because iOS keeps
  # the picture it drew for a name (see Sources/App/About/CustomIcon.m).
  for custom in "$CUSTOM_ICON" "${CUSTOM_ICON}2"; do
    sips -Z 1024 "$WORK/custom.png" -s format png --out "$WORK/custom/$custom.png" >/dev/null
    sips -Z 120 "$WORK/custom.png" -s format png --out "$WORK/custom/$custom@2x.png" >/dev/null
    sips -Z 180 "$WORK/custom.png" -s format png --out "$WORK/custom/$custom@3x.png" >/dev/null
  done
fi

python3 - "$PLIST" "$HAVE_CUSTOM" "$CUSTOM_ICON" "$TSV" "$ICON_FILES" "$HAVE_CATALOG" <<'EOF'
import os, plistlib, sys
path, have_custom, custom, tsv, icons = sys.argv[1], sys.argv[2] == "1", sys.argv[3], sys.argv[4], sys.argv[5]
have_catalog = sys.argv[6] == "1"
phone, tablet = {}, {}
for line in open(tsv):
    fields = line.rstrip("\n").split("\t")
    name, base = fields[3].split("/")[-1][:-5], fields[4]
    if name == "Spotify" or not os.path.exists(os.path.join(icons, f"{base}60x60@2x.png")):
        continue
    # The catalog set's name draws the icon with the appearances it carries; the files stay as the
    # path for anything that does not find it.
    phone_entry = {"CFBundleIconFiles": [f"{base}60x60"]}
    tablet_entry = {"CFBundleIconFiles": [f"{base}76x76", f"{base}83.5x83.5"]}
    if have_catalog:
        phone_entry["CFBundleIconName"] = f"SGAppIcon{name}"
        tablet_entry["CFBundleIconName"] = f"SGAppIcon{name}"
    phone[f"SGAppIcon{name}"] = phone_entry
    tablet[f"SGAppIcon{name}"] = tablet_entry
with open(path, "rb") as f:
    info = plistlib.load(f)
# A file-backed alternate, so the app can draw over it at runtime (Sources/App/About/CustomIcon.m).
if have_custom:
    for name in (custom, custom + "2"):
        phone[name] = {"CFBundleIconFiles": [name]}
        tablet[name] = {"CFBundleIconFiles": [name]}
info.setdefault("CFBundleIcons", {})["CFBundleAlternateIcons"] = phone
info.setdefault("CFBundleIcons~ipad", {})["CFBundleAlternateIcons"] = tablet
with open(path, "wb") as f:
    plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
EOF

ZIP_FILES="${APP_DIR}Info.plist ${APP_DIR}SGAppIconCatalog.json"
[ "$HAVE_CATALOG" = 1 ] && ZIP_FILES="$ZIP_FILES ${APP_DIR}Assets.car"
if ls "$PREVIEWS"/*.png >/dev/null 2>&1; then
  for preview in "$PREVIEWS"/*.png; do
    ZIP_FILES="$ZIP_FILES ${APP_DIR}SGAppIconPreviews/$(basename "$preview")"
  done
fi
if [ "$HAVE_CUSTOM" = 1 ]; then
  cp "$WORK/custom/"*.png "$WORK/${APP_DIR}"
  for custom in "$CUSTOM_ICON" "${CUSTOM_ICON}2"; do
    ZIP_FILES="$ZIP_FILES ${APP_DIR}$custom.png ${APP_DIR}$custom@2x.png ${APP_DIR}$custom@3x.png"
  done
fi
for icon in "$ICON_FILES"/*.png; do
  cp "$icon" "$WORK/${APP_DIR}$(basename "$icon")"
  ZIP_FILES="$ZIP_FILES ${APP_DIR}$(basename "$icon")"
done
# The IPA may already carry pictures from an older icon set; only this build's are shipped.
zip -q -d "$OUT_ABS" "${APP_DIR}SGAppIconPreviews/*" "${APP_DIR}"'SGAppIcon*60x60@?x.png' \
  "${APP_DIR}"'SGAppIcon*76x76@2x~ipad.png' "${APP_DIR}"'SGAppIcon*83.5x83.5@2x~ipad.png' >/dev/null 2>&1 || true
(cd "$WORK" && zip -q "$OUT_ABS" $ZIP_FILES)

counts=""
for group in $(cut -f2 "$TSV" | uniq); do
  counts+="$group $(cut -f2 "$TSV" | grep -cx "$group"), "
done
echo "    ${counts%, } ($(ls "$ICON_FILES"/*60x60@3x.png 2>/dev/null | wc -l | tr -d ' ') icons with pictures)"
