#!/usr/bin/env bash
# Build a BaseOS .upt from a firmware .upt plus base/overlay/ (and two indicator LED patterns).
#
#   tools/build_image.sh r3proii-v1.5-hmod.upt out.upt
#
# The tested base is hiby-mods v1.5 (README, "What an image is built from"). For an image with the
# mended audio driver use kernel/soc_aic/make_baseos.sh, which runs this.
#
# No privileges needed: the script re-runs itself under fakeroot. What it needs is not real root but the
# ability to preserve the rootfs ownership through unsquashfs -> mksquashfs. Extracting as a normal user
# would stamp your uid on 4805 files, and hiby_os_crack reports that wrong ownership produces an image
# that flashes fine and then never boots. fakeroot fakes exactly the two syscalls that matter and
# touches nothing outside this build. Real root also works if you prefer.
#
# Requirements: squashfs-tools, xorriso, fakeroot, python3.
# Install: sudo apt install squashfs-tools xorriso fakeroot
#
# Packing parameters and the chunk chain follow hiby-modding/hiby-mods tools/build_upt.sh and
# docs/FIRMWARE_FORMAT.md - a proven recipe, deliberately not reinvented. The kernel (xImage) is copied
# through untouched; only the rootfs is rebuilt.
set -euo pipefail

STOCK="${1:?usage: $0 <stock.upt> [out.upt]}"
OUT="${2:-r3proii-baseos.upt}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OVERLAY="${OVERLAY:-$REPO/base/overlay}"

CHUNK_SIZE=520997
MKFS_TIME="2026-01-15 20:45:38"

die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "== $*"; }

[ -f "$STOCK" ] || die "stock image not found: $STOCK"
[ -d "$OVERLAY" ] || die "overlay not found: $OVERLAY"
# Under fakeroot id -u already reports 0, so this runs once at most.
if [ "$(id -u)" != 0 ]; then
    command -v fakeroot >/dev/null || die "need root or fakeroot (sudo apt install fakeroot)"
    echo "re-running under fakeroot"
    exec fakeroot "$0" "$@"
fi
for c in unsquashfs mksquashfs xorriso 7z python3 md5sum split; do
    command -v "$c" >/dev/null || die "missing command: $c"
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
echo "stock:   $STOCK"
echo "overlay: $OVERLAY"
echo "output:  $OUT"
echo "work:    $WORK"

step "1/7 unpack the stock image"
7z x -y -o"$WORK/iso" "$(realpath "$STOCK")" >/dev/null
[ -f "$WORK/iso/ota_v0/ota_update.in" ] || die "not a HiBy .upt (no ota_v0/ota_update.in)"
cat "$WORK"/iso/ota_v0/rootfs.squashfs.[0-9]* > "$WORK/stock_rootfs.squashfs"
STOCK_MD5=$(md5sum "$WORK/stock_rootfs.squashfs" | awk '{print $1}')
DECLARED=$(sed -n 's/^img_md5=//p' "$WORK/iso/ota_v0/ota_update.in" | tail -1)
[ "$STOCK_MD5" = "$DECLARED" ] || die "stock rootfs md5 $STOCK_MD5 != declared $DECLARED"
echo "   stock rootfs md5 matches its manifest: $STOCK_MD5"

step "2/7 extract the rootfs"
unsquashfs -q -d "$WORK/root" "$WORK/stock_rootfs.squashfs" >/dev/null
echo "   $(find "$WORK/root" | wc -l) entries"

step "3/7 apply the overlay"
CHANGED=""
while IFS= read -r -d '' src; do
    rel="${src#"$OVERLAY"/}"
    dst="$WORK/root/$rel"
    if [ -e "$dst" ]; then CHANGED="$CHANGED  M /$rel"$'\n'; else CHANGED="$CHANGED  A /$rel"$'\n'; fi
    mkdir -p "$(dirname "$dst")"
    cp -a "$src" "$dst"
    chown 0:0 "$dst"
done < <(find "$OVERLAY" -type f ! -name .gitkeep ! -name .gitignore ! -name "*~" -print0)
printf '%s' "$CHANGED"
LEDS=module_driver/leds_sgm31324_add.sh
"$REPO/tools/add_led_patterns.sh" "$WORK/root/$LEDS" || die "cannot add the LED patterns"
echo "  M /$LEDS"
[ -n "$CHANGED" ] || die "overlay is empty - nothing to build"

step "4/7 repack the rootfs"
mksquashfs "$WORK/root" "$WORK/new_rootfs.squashfs" \
    -comp lzo -Xalgorithm lzo1x_999 -Xcompression-level 9 \
    -b 131072 -noappend -no-progress -mkfs-time "$MKFS_TIME" >/dev/null
NEW_MD5=$(md5sum "$WORK/new_rootfs.squashfs" | awk '{print $1}')
NEW_SIZE=$(stat -c%s "$WORK/new_rootfs.squashfs")
echo "   md5 $NEW_MD5  size $NEW_SIZE"

# The rootfs partition is mtd2, 0x2d00000 = 47185920 bytes.
[ "$NEW_SIZE" -le 47185920 ] || die "rootfs is $NEW_SIZE bytes, larger than the 47185920-byte partition"

step "5/7 chunk it (chain naming)"
mkdir -p "$WORK/chunks"
split -b "$CHUNK_SIZE" "$WORK/new_rootfs.squashfs" "$WORK/chunks/chunk."
REJOINED=$(cat "$WORK"/chunks/chunk.* | md5sum | awk '{print $1}')
[ "$REJOINED" = "$NEW_MD5" ] || die "chunks do not reassemble to the image"

OTA="$WORK/iso/ota_v0"
chmod -R u+w "$OTA"
rm -f "$OTA"/rootfs.squashfs.[0-9]* "$OTA"/ota_md5_rootfs.squashfs.*
prev="$NEW_MD5"; i=0
for f in "$WORK"/chunks/chunk.*; do
    cp "$f" "$OTA/rootfs.squashfs.$(printf '%04d' $i).$prev"
    prev=$(md5sum "$f" | awk '{print $1}')
    i=$((i + 1))
done
for f in "$WORK"/chunks/chunk.*; do md5sum "$f" | awk '{print $1}'; done > "$OTA/ota_md5_rootfs.squashfs.$NEW_MD5"
echo "   $i chunks + manifest"

sed -i "s/^img_md5=$STOCK_MD5$/img_md5=$NEW_MD5/" "$OTA/ota_update.in"
sed -i "s/^img_size=$(stat -c%s "$WORK/stock_rootfs.squashfs")$/img_size=$NEW_SIZE/" "$OTA/ota_update.in"
grep -q "img_md5=$NEW_MD5" "$OTA/ota_update.in" || die "failed to update ota_update.in"

step "6/7 build the ISO"
xorriso -as mkisofs -V CDROM -o "$WORK/out.upt" "$WORK/iso" 2>/dev/null
[ -f "$WORK/out.upt" ] || die "xorriso produced nothing"

step "7/7 verify the result the way the device will read it"
7z x -y -o"$WORK/check" "$WORK/out.upt" >/dev/null
[ -f "$WORK/check/ota_config.in" ] || die "ota_config.in missing from the image"
[ -f "$WORK/check/ota_v0/ota_v0.ok" ] || die "ota_v0.ok sentinel missing"
python3 - "$WORK/check/ota_v0" <<'PY'
import glob, hashlib, os, re, sys
d = sys.argv[1]
meta = open(os.path.join(d, "ota_update.in")).read()
# The file starts with ota_version=, so the first split piece is a header, not an image block.
blocks = [b for b in meta.split("img_type=") if "img_name=" in b]
assert blocks, "ota_update.in declares no images"
for b in blocks:
    name = re.search(r"img_name=(\S+)", b).group(1)
    size = int(re.search(r"img_size=(\d+)", b).group(1))
    md5 = re.search(r"img_md5=(\S+)", b).group(1)
    chunks = sorted(glob.glob(os.path.join(d, name + ".[0-9]*")))
    data = b"".join(open(c, "rb").read() for c in chunks)
    assert len(data) == size, f"{name}: {len(data)} bytes, declared {size}"
    got = hashlib.md5(data).hexdigest()
    assert got == md5, f"{name}: md5 {got}, declared {md5}"
    prev = md5
    for c in chunks:                      # chunk N is named with the md5 of chunk N-1
        assert c.rsplit(".", 1)[1] == prev, f"broken chain at {os.path.basename(c)}"
        prev = hashlib.md5(open(c, "rb").read()).hexdigest()
    manifest = open(os.path.join(d, f"ota_md5_{name}.{md5}")).read().split()
    actual = [hashlib.md5(open(c, "rb").read()).hexdigest() for c in chunks]
    assert manifest == actual, f"{name}: manifest does not match the chunks"
    print(f"   {name}: {len(chunks)} chunks, {size} bytes, md5 {md5} - chain and manifest OK")
PY

cp "$WORK/out.upt" "$OUT"
chown --reference="$(dirname "$(realpath "$OUT")")" "$OUT" 2>/dev/null || true
echo
echo "built $OUT"
echo "  md5  $(md5sum "$OUT" | awk '{print $1}')"
echo "  size $(stat -c%s "$OUT") bytes"
echo
echo "Flash: copy it to the SD card root as r3proii.upt, then either"
echo "  stock UI: System settings -> Firmware update -> Via SD-card, or"
echo "  powered off: hold Volume Up + Power until the HIBY logo appears."
echo "Keep a stock .upt on the card under another name as the way back."
