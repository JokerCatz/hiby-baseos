#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# Builds the sound card module (x1600_hiby_r3proii_sound_card.ko) from the GPL rewrite, unchanged.
#   usage: build.sh <kernel kit> <out dir>
#
# <kernel kit> is as for ../soc_aic/build.sh: a checkout of github.com/edlf/hiby-custom-kernel whose
# build.sh has already run for r3proii with r3proii-parity.config, in the Docker volume
# hiby-custom-kbuild. The source is taken at the commit below, whatever the checkout holds.
set -eu
KIT=$(cd "$1" && pwd); mkdir -p "$2"; OUT=$(cd "$2" && pwd)
REV=6cd42db
M=x1600_hiby_r3proii_sound_card
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
for f in $M.c Makefile hiby.symvers; do git -C "$KIT" show "$REV:boards/r3proii/modules/$M/$f" > "$W/$f"; done
docker run --platform linux/amd64 --rm --network none -v hiby-custom-kbuild:/build \
    -v "$W":/src:ro -v "$OUT":/out hiby-custom-kernel bash -c '
    set -e; export PATH=$(ls -d /build/sdk/*/prebuilts/toolchains/mips-gcc720-glibc229/bin):$PATH
    rm -rf /build/ext/sound_card; mkdir -p /build/ext/sound_card; cp /src/* /build/ext/sound_card/
    make -C /build/src M=/build/ext/sound_card ARCH=mips CROSS_COMPILE=mips-linux-gnu- modules
    cp /build/ext/sound_card/'"$M"'.ko /out/'
