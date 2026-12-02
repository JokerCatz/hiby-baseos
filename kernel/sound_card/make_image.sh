#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# The image with the mended sound card module, today's baselaunch and the indicator patterns.
#   make_image.sh <base.upt> <sound card module from build.sh> <out.upt>
# The base is the image the device runs (with the loader of make_trial_image.sh). The result is
# compared with it, every entry and the bytes of every file, and refused unless exactly these differ:
#   module_driver/x1600_hiby_r3proii_sound_card.ko, usr/bin/baselaunch, module_driver/leds_sgm31324_add.sh
set -euo pipefail
BASE=$(realpath "$1"); MOD=$(realpath "$2"); OUT=$(realpath -m "$3"); HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../.." && pwd)
M=module_driver/x1600_hiby_r3proii_sound_card.ko
sh "$REPO/tools/test_baselaunch.sh" >/dev/null 2>&1 || { echo "error: baselaunch's test fails" >&2; exit 1; }
strings "$MOD" | grep -qx 'vermagic=4.4.94+ preempt mod_unload MIPS32_R2 32BIT ' || { echo "error: $MOD is not built for this kernel" >&2; exit 1; }
W=$(mktemp -d); trap 'chmod -R u+w "$W"; rm -rf "$W"' EXIT
mkdir -p "$W/overlay/module_driver" "$W/overlay/usr/bin"
cp "$MOD" "$W/overlay/$M"; chmod 664 "$W/overlay/$M"
cp "$REPO/base/overlay/usr/bin/baselaunch" "$W/overlay/usr/bin/baselaunch"; chmod 755 "$W/overlay/usr/bin/baselaunch"
echo "module: $(md5sum "$MOD" | cut -c1-32)"
OVERLAY="$W/overlay" "$REPO/tools/build_image.sh" "$BASE" "$OUT"

echo; echo "== compare with the base"
rootfs() { mkdir -p "$W/$2.iso"; 7z x -y -o"$W/$2.iso" "$1" >/dev/null; cat "$W/$2".iso/ota_v0/rootfs.squashfs.[0-9]* > "$W/$2.sq"; }
rootfs "$BASE" old; rootfs "$OUT" new
for s in old new; do
    unsquashfs -lln "$W/$s.sq" | grep squashfs-root | awk '{ $4=""; $5=""; print }' > "$W/$s.list"
    unsquashfs -q -no-xattrs -d "$W/$s.root" "$W/$s.sq" >/dev/null 2>&1 || true
    n=$(unsquashfs -lln "$W/$s.sq" | grep -c '^-'); got=$(find "$W/$s.root" -type f | wc -l)
    [ "$n" = "$got" ] || { echo "error: $got of $n files extracted from the $s image" >&2; exit 1; }
    (cd "$W/$s.root" && find . -type f -exec md5sum {} + && find . -type l -printf '%l  %p\n') | sort -k2 > "$W/$s.md5"
done
want=$(printf '%s\n' "./$M" ./module_driver/leds_sgm31324_add.sh ./usr/bin/baselaunch | sort)
# every name whose line differs in either listing, and every file or link whose bytes or target differ
listed=$( (diff "$W/old.list" "$W/new.list" || true) | sed -n 's/^[<>] .* squashfs-root\//.\//p' | sort -u)
bytes=$( (diff "$W/old.md5" "$W/new.md5" || true) | sed -n 's/^[<>] [^ ]*  //p' | sort -u)
echo "files with other bytes:"; echo "$bytes"
[ "$bytes" = "$want" ] || { echo "error: other files than the three differ" >&2; exit 1; }
[ -z "$(comm -23 <(echo "$listed") <(echo "$want") | grep . || true)" ] || { echo "error: the listings differ elsewhere: $listed" >&2; exit 1; }
cmp -s "$W/new.root/$M" "$MOD" && cmp -s "$W/new.root/usr/bin/baselaunch" "$REPO/base/overlay/usr/bin/baselaunch" || { echo "error: a file in the image is not the one meant" >&2; exit 1; }
for s in old new; do cat "$W/$s".iso/ota_v0/xImage.[0-9]* | md5sum; done | uniq | wc -l | grep -qx 1 || { echo "error: the kernel differs" >&2; exit 1; }
echo "== the LED script's change"; diff "$W/old.root/module_driver/leds_sgm31324_add.sh" "$W/new.root/module_driver/leds_sgm31324_add.sh" || true
echo "== modes and owners"; grep -F -e "$M" -e usr/bin/baselaunch -e leds_sgm31324_add.sh "$W/new.list"
echo "only the three intended files differ; the kernel is the same"
