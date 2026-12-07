#!/usr/bin/env bash
# SPDX-License-Identifier: LGPL-2.1-or-later
# The image the device runs, with the touch panel's driver let through.
#   make_image.sh <base.upt> <out.upt>
#
# HiBy's gt9xx_touch.ko (the Goodix GT9xx driver, V2.4.0.1, built 2026-01-16) has a throttle in the loop that
# passes the panel's touches on: a point is skipped when fewer than two jiffies have passed since the last one
# was reported. The points of one frame come microseconds apart, so only one of them is ever passed, and in
# practice one frame in three - the panel (a GT967, five points, about 90 frames a second) behaves as one point at
# 30 Hz. This replaces the throttle's one branch by a nop. **Four bytes, in a copy of the module that is already
# in the image; nothing of HiBy's is kept in this repository, and nothing is added to it.** What the device
# does with it is in hiby-shell docs/DEVICE_STATUS.md and docs/TOUCH.md.
#
# The loader script still starts the module with gtp_max_touch_number=1 (HiBy's); that is the limit the
# driver applies to a frame (above it the frame is dropped whole), and it can be changed while the module runs:
# /sys/module/gt9xx_touch/parameters/gtp_max_touch_number. A page that is about fingers raises it; every other
# page leaves it at 1, which is what HiBy's driver gave.
#
# The base must be the image the device runs. The result is compared with it, every entry and the bytes of every
# file, and refused unless exactly module_driver/gt9xx_touch.ko differs.
set -euo pipefail
BASE=$(realpath "$1"); OUT=$(realpath -m "$2"); HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../.." && pwd)
M=module_driver/gt9xx_touch.ko
STOCK_MD5=1af724abfa92a502c5b726bc9c48ef22      # HiBy's, as in the image, 63000 bytes
OFFSET=$((0x60 + 0x186c))                       # .text starts at file offset 0x60; the branch is at .text + 0x186c
BEFORE=46004104                                 # bgez v0,<next point>   (little endian: 04410046)
W=$(mktemp -d); trap 'chmod -R u+w "$W"; rm -rf "$W"' EXIT

rootfs() { mkdir -p "$W/$2.iso"; 7z x -y -o"$W/$2.iso" "$1" >/dev/null; cat "$W/$2".iso/ota_v0/rootfs.squashfs.[0-9]* > "$W/$2.sq"; }
rootfs "$BASE" old
unsquashfs -q -d "$W/x" "$W/old.sq" "$M" >/dev/null 2>&1 || true
SRC="$W/x/$M"
[ -f "$SRC" ] || { echo "error: the base image has no /$M" >&2; exit 1; }
GOT=$(md5sum "$SRC" | cut -c1-32)
[ "$GOT" = "$STOCK_MD5" ] || { echo "error: /$M is $GOT, not HiBy's $STOCK_MD5 (already changed, or another firmware)" >&2; exit 1; }
mkdir -p "$W/overlay/module_driver"
python3 - "$SRC" "$W/overlay/$M" "$OFFSET" "$BEFORE" <<'PY'
import sys
src, dst, off, before = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
d = bytearray(open(src, 'rb').read())
if d[off:off+4].hex() != before:
    sys.exit("error: the bytes at 0x%x are %s, not %s" % (off, d[off:off+4].hex(), before))
d[off:off+4] = b'\0\0\0\0'
open(dst, 'wb').write(d)
PY
chmod 664 "$W/overlay/$M"
echo "module: $GOT -> $(md5sum "$W/overlay/$M" | cut -c1-32)"
OVERLAY="$W/overlay" "$REPO/tools/build_image.sh" "$BASE" "$OUT"

echo; echo "== compare with the base"
rootfs "$OUT" new
for s in old new; do
    unsquashfs -q -no-xattrs -d "$W/$s.root" "$W/$s.sq" >/dev/null 2>&1 || true
    n=$(unsquashfs -lln "$W/$s.sq" | grep -c '^-'); got=$(find "$W/$s.root" -type f | wc -l)
    [ "$n" = "$got" ] || { echo "error: $got of $n files extracted from the $s image" >&2; exit 1; }
    (cd "$W/$s.root" && find . -type f -exec md5sum {} + && find . -type l -printf '%l  %p\n') | sort -k2 > "$W/$s.md5"
done
want="./$M"
diff_files=$( { diff "$W/old.md5" "$W/new.md5" || true; } | grep '^[<>]' | awk '{print $NF}' | sort -u)
[ "$diff_files" = "$want" ] || { echo "error: these differ from the base:"; echo "$diff_files"; exit 1; }
echo "only /$M differs from the base"
[ "$(ls "$W/old.iso/ota_v0" | grep '^ota_md5_xImage')" = "$(ls "$W/new.iso/ota_v0" | grep '^ota_md5_xImage')" ] || { echo "error: the kernel differs" >&2; exit 1; }
echo "the kernel is the base's"
echo "$OUT"; sha256sum "$OUT"
