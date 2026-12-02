#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# A firmware image that differs from a given BaseOS image only by /module_driver/soc_aic.ko.
#   make_fixed_image.sh <base.upt> <mended soc_aic.ko> <out.upt>
# The base is a BaseOS image with the trial loader (loader/make_image.sh): the module is then loaded
# the way it was tried, by S22audio. A trial in /usr/data/audio-trial/ still works, so the stock module
# can be had back for one boot by putting it there. The module is built by build.sh from GPL-2.0
# source; neither it nor anything of HiBy's is kept in the repository.
set -euo pipefail
BASE=$(realpath "$1"); MOD=$(realpath "$2"); OUT=$3; HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../.." && pwd)
strings "$MOD" | grep -qx 'vermagic=4.4.94+ preempt mod_unload MIPS32_R2 32BIT ' || { echo "error: $MOD is not built for this kernel" >&2; exit 1; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/iso"; 7z x -y -o"$W/iso" "$BASE" >/dev/null; cat "$W"/iso/ota_v0/rootfs.squashfs.[0-9]* > "$W/base.sq"
# listed to a file: with pipefail, grep -q ending a pipe early reads as a failure
unsquashfs -lln "$W/base.sq" > "$W/base.list"
for f in etc/init.d/S22audio module_driver/soc_aic.ko; do
    grep -q "squashfs-root/$f\$" "$W/base.list" || { echo "error: the base image has no /$f" >&2; exit 1; }
done
mkdir -p "$W/overlay/module_driver"
cp "$MOD" "$W/overlay/module_driver/soc_aic.ko"; chmod 664 "$W/overlay/module_driver/soc_aic.ko"
echo "module: $(md5sum "$MOD" | cut -c1-32)"
OVERLAY="$W/overlay" "$REPO/tools/build_image.sh" "$BASE" "$OUT"
