#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# Runs S22audio with a stand-in insmod, through every branch. Under /bin/sh: a host BusyBox shell runs its
# own insmod ahead of the PATH, so the stand-in would never be called. (The device runs BusyBox ash.)
# usage: test_s22audio.sh [path/to/stock/soc_aic.sh]   (with it, the trial's parameters are compared)
HERE=$(cd "$(dirname "$0")" && pwd); SCRIPT=${SCRIPT:-$HERE/S22audio}
T=$(mktemp -d); trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }

setup() {
    rm -rf "$T/m" "$T/data" "$T/bin"; mkdir -p "$T/m" "$T/data" "$T/bin"
    : > "$T/calls"
    printf 'insmod soc_aic.ko stock_params\n'   > "$T/m/soc_aic.sh"
    printf 'insmod x1600_hiby_r3proii_sound_card.ko\n' > "$T/m/x1600_hiby_r3proii_sound_card.sh"
    # The stand-in records each call, and whether a trial still waited to be tried when it was made.
    cat > "$T/bin/insmod" <<STUB
#!/bin/sh
echo "insmod \$* [pending=\$([ -f "$T/data/trial/soc_aic.ko" ] && echo yes || echo no)] [card_pending=\$([ -f "$T/data/trial/sound_card.ko" ] && echo yes || echo no)]" >> "$T/calls"
case "\$1" in *soc_aic.tried.ko) [ -e "$T/refuse" ] && exit 1;; *sound_card.tried.ko) [ -e "$T/refuse-card" ] && exit 1;; esac
exit 0
STUB
    chmod +x "$T/bin/insmod"; rm -f "$T/refuse" "$T/refuse-card"
}
trial() { mkdir -p "$T/data/trial"; echo "a module" > "$T/data/trial/soc_aic.ko"; md5sum "$T/data/trial/soc_aic.ko" | cut -c1-32 > "$T/data/trial/soc_aic.md5"; }
card_trial() { mkdir -p "$T/data/trial"; echo "a card module" > "$T/data/trial/sound_card.ko"; md5sum "$T/data/trial/sound_card.ko" | cut -c1-32 > "$T/data/trial/sound_card.md5"; }
stock_card='insmod x1600_hiby_r3proii_sound_card.ko '
second() { sed -n 2p "$T/calls"; }
boot() { : > "$T/calls"; PATH="$T/bin:$PATH" MODDIR="$T/m" TRIAL="$T/data/trial" /bin/sh "$SCRIPT" "${1:-start}" > "$T/out" 2>&1; rc=$?; }
n() { grep -c "$1" "$T/calls"; }
first() { sed -n 1p "$T/calls"; }

setup; boot
check "no trial: the stock module, then the sound card" '[ $(wc -l < "$T/calls") = 2 ] && first | grep -q "insmod soc_aic.ko stock_params" && sed -n 2p "$T/calls" | grep -q sound_card'

setup; trial; boot
check "a trial is loaded in the stock one'\''s place" 'first | grep -q "soc_aic.tried.ko" && [ $(n "soc_aic.ko stock_params") = 0 ] && [ $(n sound_card) = 1 ]'
check "and is no longer waiting when it is loaded" 'first | grep -q "pending=no"'
check "with the four parameters" 'first | grep -q "aic_if_send_invalid_data=1 aic_if_send_invalid_data_everytime=0 aic_send_invalid_data_time_ms=120 aic_select_clk=2"'
boot
check "the next boot is stock again: tried once only" 'first | grep -q "stock_params" && [ $(n tried) = 0 ]'

setup; trial; echo "0123456789abcdef0123456789abcdef" > "$T/data/trial/soc_aic.md5"; boot
check "a file that is not the one meant is not loaded" 'first | grep -q stock_params && [ $(n tried) = 0 ] && [ ! -f "$T/data/trial/soc_aic.ko" ]'

setup; trial; rm "$T/data/trial/soc_aic.md5"; boot
check "nor one with no checksum beside it" 'first | grep -q stock_params && [ $(n tried) = 0 ]'

setup; trial; : > "$T/refuse"; boot
check "a trial the kernel refuses is followed by the stock one" 'first | grep -q tried && sed -n 2p "$T/calls" | grep -q stock_params && [ $(n sound_card) = 1 ]'

setup; trial; chmod a-w "$T/data/trial"; boot
check "if it cannot be marked tried it is not tried at all" 'first | grep -q stock_params && [ $(n tried) = 0 ]'
chmod u+w "$T/data/trial"

setup; rm -rf "$T/data"; boot
check "no /usr/data: stock" 'first | grep -q stock_params && [ $(n sound_card) = 1 ] && [ $rc = 0 ]'

setup; trial; boot stop
check "anything but start does nothing" '[ ! -s "$T/calls" ] && [ -f "$T/data/trial/soc_aic.ko" ]'

# The sound card module can be tried the same way (kernel/sound_card).
setup; card_trial; boot
check "a sound card trial is loaded after the audio driver, in the stock card's place" \
    'first | grep -q "soc_aic.ko stock_params" && second | grep -q "^insmod [^ ]*sound_card.tried.ko " && [ $(n "$stock_card") = 0 ] && [ $(wc -l < "$T/calls") = 2 ]'
check "and is no longer waiting when it is loaded" 'second | grep -q "card_pending=no"'
check "with no parameters, as the stock card" 'second | grep -q "^insmod [^ ]*sound_card.tried.ko \[pending"'
check "the log says what was tried" 'grep -q "trying sound card $(cat "$T/data/trial/sound_card.md5")" "$T/data/trial/boot.log" && grep -q "trial sound card loaded" "$T/data/trial/boot.log"'
boot
check "the next boot has the stock card again" '[ $(n "$stock_card") = 1 ] && [ $(n tried) = 0 ]'

setup; card_trial; echo "0123456789abcdef0123456789abcdef" > "$T/data/trial/sound_card.md5"; boot
check "a sound card file that is not the one meant is not loaded" '[ $(n "$stock_card") = 1 ] && [ $(n tried) = 0 ] && [ ! -f "$T/data/trial/sound_card.ko" ]'

setup; card_trial; rm "$T/data/trial/sound_card.md5"; boot
check "nor one with no checksum beside it" '[ $(n "$stock_card") = 1 ] && [ $(n tried) = 0 ]'

setup; card_trial; : > "$T/refuse-card"; boot
check "a sound card the kernel refuses is followed by the stock one" 'second | grep -q "sound_card.tried" && sed -n 3p "$T/calls" | grep -q "$stock_card"'

setup; card_trial; chmod a-w "$T/data/trial"; boot
check "a sound card that cannot be marked tried is not tried" '[ $(n "$stock_card") = 1 ] && [ $(n tried) = 0 ]'
chmod u+w "$T/data/trial"

setup; trial; card_trial; boot
check "both can be tried at once, the driver first" 'first | grep -q soc_aic.tried && second | grep -q sound_card.tried && [ $(wc -l < "$T/calls") = 2 ]'

if [ -n "$1" ]; then
    want=$(grep -oE 'aic_[a-z_]+=[0-9]+' "$1" | sort | tr '\n' ' '); have=$(grep -oE 'aic_[a-z_]+=[0-9]+' "$SCRIPT" | sort | tr '\n' ' ')
    check "the trial's parameters are the stock script's" '[ "$want" = "$have" ]'
fi
echo "$fails failed"; [ $fails = 0 ]
