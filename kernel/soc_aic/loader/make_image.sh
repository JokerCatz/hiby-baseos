#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
# A firmware image that differs from a given BaseOS image only by the trial loader.
#   make_image.sh <base.upt> <out.upt>
# Two files: /etc/init.d/S22audio is added; /module_driver/driver_default_init_script.sh loses the two
# lines that loaded the audio driver and the sound card. That script is HiBy's: it is taken from the
# base image here and never kept in the repository. The kernel is copied through untouched.
set -euo pipefail
BASE=$(realpath "$1"); OUT=$2; HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/../../.." && pwd)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
rootfs() { mkdir -p "$2.iso"; 7z x -y -o"$2.iso" "$1" >/dev/null; cat "$2".iso/ota_v0/rootfs.squashfs.[0-9]* > "$2.sq"; }
rootfs "$BASE" "$W/base"
unsquashfs -q -d "$W/baseroot" "$W/base.sq" module_driver/driver_default_init_script.sh >/dev/null
SRC=$W/baseroot/module_driver/driver_default_init_script.sh
for l in 'sh soc_aic.sh' 'sh x1600_hiby_r3proii_sound_card.sh'; do
    [ "$(grep -cx "$l" "$SRC")" = 1 ] || { echo "error: '$l' is not in the base's driver script exactly once" >&2; exit 1; }
done
mkdir -p "$W/overlay/module_driver" "$W/overlay/etc/init.d"
cp -p "$SRC" "$W/overlay/module_driver/"
sed -i -e '/^sh soc_aic\.sh$/d' -e '/^sh x1600_hiby_r3proii_sound_card\.sh$/d' "$W/overlay/module_driver/driver_default_init_script.sh"
cp "$HERE/S22audio" "$W/overlay/etc/init.d/S22audio"; chmod 755 "$W/overlay/etc/init.d/S22audio"
OVERLAY="$W/overlay" "$REPO/tools/build_image.sh" "$BASE" "$OUT"
