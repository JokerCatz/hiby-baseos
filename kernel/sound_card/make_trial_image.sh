#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# A firmware image that differs from a given BaseOS image only by /etc/init.d/S22audio, the loader
# that can try a sound card module once (../soc_aic/loader/S22audio).
#   make_trial_image.sh <base.upt> <out.upt>
# The base is the image the device runs. **No module is changed in the image**: a trial is put in
# /usr/data/audio-trial/ afterwards (README.md). The result is compared with the base, every entry of
# both root file systems, and refused if anything else differs.
set -euo pipefail
BASE=$(realpath "$1"); OUT=$(realpath -m "$2"); HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../.." && pwd)
LOADER=$REPO/kernel/soc_aic/loader
sh "$LOADER/test_s22audio.sh" >/dev/null || { echo "error: the loader's test fails" >&2; exit 1; }
W=$(mktemp -d); trap 'chmod -R u+w "$W"; rm -rf "$W"' EXIT
mkdir -p "$W/overlay/etc/init.d"
cp "$LOADER/S22audio" "$W/overlay/etc/init.d/S22audio"; chmod 755 "$W/overlay/etc/init.d/S22audio"
OVERLAY="$W/overlay" "$REPO/tools/build_image.sh" "$BASE" "$OUT"

echo; echo "== compare with the base"
rootfs() { mkdir -p "$W/$2.iso"; 7z x -y -o"$W/$2.iso" "$1" >/dev/null; cat "$W/$2".iso/ota_v0/rootfs.squashfs.[0-9]* > "$W/$2.sq"; }
rootfs "$BASE" old; rootfs "$OUT" new
# Kind, mode, owner, size and name of every entry (not the times, which a rebuild may restate).
for s in old new; do
    unsquashfs -lln "$W/$s.sq" | grep squashfs-root | awk '{ $4=""; $5=""; print }' > "$W/$s.list"
done
listing=$(diff "$W/old.list" "$W/new.list" || true)
printf '%s\n' "$listing"
others=$(printf '%s\n' "$listing" | grep '^[<>]' | grep -cv 'etc/init.d/S22audio$' || true)
[ "$others" = 0 ] || { echo "error: the listings differ in more than S22audio" >&2; exit 1; }
# And the bytes of every regular file and the target of every link.
for s in old new; do
    unsquashfs -q -no-xattrs -d "$W/$s.root" "$W/$s.sq" >/dev/null 2>&1 || true
    (cd "$W/$s.root" && find . -type f -exec md5sum {} + && find . -type l -printf '%l  %p\n') | sort -k2 > "$W/$s.md5"
done
bytes=$(diff "$W/old.md5" "$W/new.md5" | grep '^>' | awk '{print $3}' || true)
echo "files with other bytes: $bytes"
[ "$bytes" = ./etc/init.d/S22audio ] || { echo "error: more than S22audio has other bytes" >&2; exit 1; }
cmp -s "$W/old.iso/ota_v0/ota_update.in" "$W/new.iso/ota_v0/ota_update.in" || diff "$W/old.iso/ota_v0/ota_update.in" "$W/new.iso/ota_v0/ota_update.in" || true
cmp -s "$W/new.root/etc/init.d/S22audio" "$LOADER/S22audio" || { echo "error: the image's S22audio is not the tested one" >&2; exit 1; }
echo "only /etc/init.d/S22audio differs"
