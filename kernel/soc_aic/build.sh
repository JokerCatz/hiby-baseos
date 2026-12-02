#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# Builds the mended soc_aic.ko.   usage: build.sh <kernel kit> <out dir>
#
# <kernel kit> is a checkout of github.com/edlf/hiby-custom-kernel (made against 6cd42db) whose
# build.sh has already run for r3proii with r3proii-parity.config, in the Docker volume
# hiby-custom-kbuild: that leaves the configured kernel tree this builds against.
# The test of the timer arithmetic runs first; nothing is built if it fails.
set -eu
KIT=$(cd "$1" && pwd); mkdir -p "$2"; OUT=$(cd "$2" && pwd); HERE=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/modules"; cp -r "$KIT/modules/soc_aic" "$W/modules/"
git -C "$KIT" show 6cd42db:modules/soc_aic/soc_aic.c > "$W/modules/soc_aic/soc_aic.c"
for p in "$HERE"/0*.patch; do patch -d "$W" -p1 -s < "$p"; done
python3 -I "$HERE/test/test_period.py" "$W/modules/soc_aic/soc_aic.c"
docker run --platform linux/amd64 --rm --network none -v hiby-custom-kbuild:/build \
    -v "$W/modules/soc_aic":/src:ro -v "$OUT":/out hiby-custom-kernel bash -c '
    set -e; export PATH=$(ls -d /build/sdk/*/prebuilts/toolchains/mips-gcc720-glibc229/bin):$PATH
    rm -rf /build/ext/soc_aic_fix; mkdir -p /build/ext/soc_aic_fix; cp /src/* /build/ext/soc_aic_fix/
    make -C /build/src M=/build/ext/soc_aic_fix ARCH=mips CROSS_COMPILE=mips-linux-gnu- modules
    cp /build/ext/soc_aic_fix/soc_aic.ko /out/'
