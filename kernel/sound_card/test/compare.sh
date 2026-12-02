#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# compare.sh <vendor.ko> <rewrite.ko> <out dir>: links harness.c with each module. Run the two
# programs on a MIPS (they touch no hardware) and diff what they print.
set -e
here=$(cd "$(dirname "$0")" && pwd)
CROSS=${CROSS:-mipsel-linux-}
mkdir -p "$3"
syms="codec_board_ot codec_board_ot_get codec_board_ot_put balance_lineout_en_put dop_en_put codec_board_i2s_hw_params
codec_board_i2s_hw_free codec_board_i2s_trigger snd_card_work_schedule codec_board_probe codec_board_suspend_pre"
flags="-march=mips32r2 -msoft-float -mno-abicalls -fno-pic -G0 -O1 -ffreestanding -fno-builtin -fno-stack-protector"
${CROSS}gcc $flags -Wall -c "$here/harness.c" -o "$3/harness.o"
for who in vendor rewrite; do
    ko=$1; [ $who = rewrite ] && ko=$2
    args=; for s in $syms; do args="$args --globalize-symbol=$s"; done
    ${CROSS}objcopy $args "$ko" "$3/$who.o"
    ${CROSS}gcc $flags -nostdlib -static -o "$3/run-$who" "$3/harness.o" "$3/$who.o" -lgcc
done
