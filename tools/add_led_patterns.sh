#!/bin/sh
# add_led_patterns.sh <leds_sgm31324_add.sh> - adds BaseOS's four indicator patterns, 12 to 15, to the
# stock script that loads the patterns (it has room for 16). The stock player's own (1-11) are left as
# they are. The script is HiBy's, so it is changed while an image is built and never kept here.
#
# A pattern is the LED chip's registers 0-9. 12 and 13 are the stock sky blue (pattern 3, as the
# maintainer calls it) at its least current, and the same colour with the blink timing of the stock
# orange slow blink (pattern 6). 14 is the yellow-green the maintainer chose (red and green), and 15
# the same with that blink: the colour of a 500 mA input. 12, 13 and 14 were seen on the device,
# 2026-12-01; **15 is worked out from 13 and 14.**
set -eu
f=${1:?usage: $0 <leds_sgm31324_add.sh>}
P12='echo regs="00000000540000000000"  > sgm31324'
P13='echo regs="001E7D0068BB00060606"  > sgm31324'
P14='echo regs="000000004500060D0006"  > sgm31324'
P15='echo regs="001E7D004ABB060D0006"  > sgm31324'
die() { echo "add_led_patterns: $*" >&2; exit 1; }
n=$(grep -c 'regs=' "$f")
ours() { [ "$(grep 'regs=' "$f" | tail -n "$1")" = "$2" ]; }
# An image made in steps goes through build_image.sh more than once; an older image has 12 and 13.
if [ "$n" = 15 ] && ours 4 "$P12
$P13
$P14
$P15"; then
    echo "   LED patterns 12 to 15 are there already"
    exit 0
elif [ "$n" = 13 ] && ours 2 "$P12
$P13"; then
    add="$P14
$P15"
elif [ "$n" = 11 ]; then
    add="$P12
$P13
$P14
$P15"
else
    die "expected 11 patterns in $f, or ours after them; found $n (another firmware?)"
fi
grep -q 'alloc=16 ' "$f" || die "expected room for 16 patterns in $f"
[ "$(grep -c '^echo register ' "$f")" = 1 ] || die "expected one 'echo register' line in $f"
new=$(ADD=$add awk '/^echo register / { print ENVIRON["ADD"] } { print }' "$f")
printf '%s\n' "$new" > "$f"     # in place, so the mode and owner stay
echo "   LED patterns added: $(($(grep -c 'regs=' "$f") - n))"
