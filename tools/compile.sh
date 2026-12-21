#!/bin/bash
# Builds the game, copies it with its assets onto the CSpect SD image, and starts CSpect.
#
# The SD image is mounted only for copying and unmounted before CSpect starts: CSpect reads and writes the image file
# directly, and with macOS writing to the mounted FAT file system at the same time (for example when the game saves
# fred.sav) the image could get corrupted.

PRJ=/Users/mmiklas/Development/ZX_Spectrum/prj/fred-in-space
OPT=/Users/mmiklas/Development/ZX_Spectrum/opt
IMG=$OPT/cspect-next/cspect-next-2g.img
VOL=/Volumes/SystemNext                 # Volume name of the image.
DEST=$VOL/prj                           # Game folder on the SD card.

# ##########################################
# Build.
cd "$PRJ" || exit 1
sjasmplus src/main.asm --lst=bin/FredInSpace.lst -DDEBUG --zxnext=cspect --outprefix=bin/ || {
  echo "Build failed, exiting" >&2
  exit 1
}

# ##########################################
# Copy onto the SD image.
if [ ! -d "$VOL" ]; then
  # macOS may ask whether to open the image ("There may be a problem with this disk image"), answer y.
  hdiutil attach -noverify "$IMG" || {
    echo "Cannot mount $IMG, exiting" >&2
    exit 1
  }
fi

mkdir -p "$DEST" || exit 1
cp bin/FredInSpace.nex "$DEST/" || exit 1
cp -fr assets "$DEST/" || exit 1

# Do not leave macOS metadata files (._*, .DS_Store) on the FAT card.
dot_clean -m "$DEST" 2>/dev/null

sync
hdiutil detach "$VOL" || {
  echo "Cannot unmount $VOL, close any Finder window or terminal using it and try again" >&2
  exit 1
}

# ##########################################
# Run.
cd "$OPT/cspect" || exit 1

# -fullscreen
mono CSpect.exe -dscale -brk -w6 -zxnext -nextrom -mmc="$IMG" -map="$PRJ/bin/FredInSpace.map"
