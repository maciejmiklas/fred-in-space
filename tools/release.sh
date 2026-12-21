#!/bin/bash
# Builds the full game and the demo, and packs each into its own zip in the release folder:
#   release/FredInSpace-V2.00.zip
#   release/FredInSpace-V2.00-demo.zip
# Inside, the game is in "Fred In Space/Fred In Space.nex" (demo: "Fred In Space Demo/Fred In Space.nex").
#
# The version comes from gameVersion in src/_constants.asm. DEMO_MODE is passed on the command line, so leave it commented
# out there. Existing zips of the same version are replaced, but only after both builds succeeded.

PRJ=$(cd "$(dirname "$0")/.." && pwd) || exit 1
CONST=src/_constants.asm
NAME=FredInSpace                        # Name of the built nex file, and prefix of the zips.
GAME="Fred In Space"                    # Name of the folder and the nex file inside the zips.
RELEASE=release

fail() {
  echo "$1, exiting" >&2
  exit 1
}

cd "$PRJ" || exit 1

# ##########################################
# Development switches left on would end up in the release (DEMO_MODE would also turn the full game into a demo).
if grep -nE '^[[:space:]]*DEFINE[[:space:]]+(DEMO_MODE|DEBUG|DEBUG_BAR|PERFORMANCE)([[:space:]]|$)' "$CONST" src/main.asm; then
  fail "Comment out the DEFINE above"
fi

# ##########################################
# Version, for example V2.00, from: gameVersion DB "V2.00"
VERSION=$(sed -nE 's/^gameVersion[[:space:]]+DB[[:space:]]+"(V[0-9.]+)".*/\1/p' "$CONST")
DEMO_VERSION=$(sed -nE 's/^gameVersion[[:space:]]+DB[[:space:]]+"(V[0-9.]+) - DEMO".*/\1/p' "$CONST")
[ -n "$VERSION" ] || fail "Cannot find gameVersion in $CONST"
[ "$VERSION" = "$DEMO_VERSION" ] || fail "Full version ($VERSION) and demo version ($DEMO_VERSION) differ in $CONST"

TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

# ##########################################
# Build one variant and zip it.
#  $1: zip name without extension
#  $2: "demo" or "full"
pack() {
  local zip=$1 variant=$2 folder=$GAME defines=()
  if [ "$variant" = demo ]; then
    folder="$GAME Demo"                 # Own folder, so the demo can sit next to the full game on the SD card.
    defines=(-DDEMO_MODE=1)
  fi
  local dir=$TMP/$variant/$folder

  echo "Building $zip"
  mkdir -p "$dir" || exit 1
  sjasmplus src/main.asm "${defines[@]}" --zxnext=cspect --outprefix="$TMP/$variant/" > "$TMP/$variant.log" 2>&1 || {
    cat "$TMP/$variant.log" >&2
    fail "Build failed"
  }
  mv "$TMP/$variant/$NAME.nex" "$dir/$GAME.nex" || exit 1

  cp -R assets "$dir/" || exit 1
  cp CHANGELOG.txt LICENSE.txt "$dir/" || exit 1

  if [ "$variant" = demo ]; then
    # The demo never unlocks levels, this save has levels 1-3 open.
    cp tools/demo/fred.sav "$dir/" || exit 1
    # Levels 4-10 are only in the full game.
    rm -rf "$dir"/assets/0[4-9] "$dir"/assets/10
  fi

  # -X and -x: no macOS metadata, -D: no entries for folders.
  (cd "$TMP/$variant" && zip -qrXD "$TMP/$zip.zip" "$folder" -x '*.DS_Store' '*/._*') || fail "Cannot create $zip.zip"
}

pack "$NAME-$VERSION" full
pack "$NAME-$VERSION-demo" demo

# ##########################################
mkdir -p "$RELEASE" || exit 1
mv -f "$TMP/$NAME-$VERSION.zip" "$TMP/$NAME-$VERSION-demo.zip" "$RELEASE/" || exit 1
ls -lh "$RELEASE/$NAME-$VERSION.zip" "$RELEASE/$NAME-$VERSION-demo.zip"
