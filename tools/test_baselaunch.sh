#!/bin/sh
# Host test for the parts of baselaunch that can run off the device: functions are cut out of the
# script and run against a scratch directory.
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../base/overlay/usr/bin/baselaunch"
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if eval "$1"; then echo "ok: $2"; else echo "FAIL: $2"; fail=1; fi; }

sh -n "$src" || { echo "FAIL: syntax"; exit 1; }
sed -n '/^stock_once() {/,/^}/p' "$src" > "$tmp/fn.sh"
BASE=$tmp
ran=0
log() { :; }
run_stock() { ran=$((ran + 1)); [ -e "$BASE/stock-once" ] && seen=1 || seen=0; }
. "$tmp/fn.sh"
check 'command -v stock_once >/dev/null' "stock_once exists"
stock_once 2>/dev/null
check '[ $ran = 0 ]' "no note, no stock player"
: > "$BASE/stock-once"
stock_once 2>/dev/null
check '[ $ran = 1 ]' "a note starts the stock player"
check '[ "$seen" = 0 ]' "the note is gone before stock starts, so a power cycle always comes back"
stock_once 2>/dev/null
check '[ $ran = 1 ]' "and only once"
check 'grep -q "^stock_once$" "$src"' "the main flow calls it"

# Where the card's files are (docs/FRONTEND_CONTRACT.md): all under one folder.
sed -n '/^SD=/,/^STOCK=/p' "$src" > "$tmp/paths.sh"
(
    . "$tmp/paths.sh"
    [ "$BASE" = "$SD/_r3proii" ] && [ "$FRONTENDS" = "$BASE/frontends" ] && [ "$CONFIG" = "$BASE/config.ini" ] \
        && [ "$SDLOG" = "$BASE/logs/baselaunch.log" ]
)
check '[ $? = 0 ]' "frontends, settings and the log are under _r3proii/ on the card"
check '! grep -v "^[[:space:]]*#" "$src" | grep -q "\$BASE/mixer\.log\|\$BASE/stock-trace\|SD/baseos\|SD/frontends"' \
    "nothing is left at an old place"
check '[ "$(grep -c "mkdir -p \"\$BASE/logs\"" "$src")" = 2 ]' "the log folder is made before it is written, in rescue too"
# The error screens: pictures in the image, copied to the framebuffer, because the thing that is
# missing or broken is the only thing that could have drawn a message.
{ sed -n '/^SCREENS=/,/^SCREEN_SECONDS=/p' "$src"; sed -n '/^show_screen() {/,/^}/p' "$src"
  sed -n '/^rescue_screen_for_no_frontend() {/,/^}/p' "$src"; } > "$tmp/screen.sh"
. "$tmp/screen.sh"
check 'command -v show_screen >/dev/null' "show_screen exists"
pics=$here/../base/overlay/usr/share/baselaunch
for name in no-card no-frontend frontend-stopped; do
    check '[ "$(gzip -dc "$pics/$name.rgb565.gz" 2>/dev/null | wc -c)" = $((480 * 720 * 2)) ]' \
        "$name is one whole 480x720 RGB565 picture"
done
SCREENS=$pics FBSYS=$tmp/fbsys FB=$tmp/fb SCREEN_SECONDS=7
mkdir -p "$FBSYS"; echo 16 > "$FBSYS/bits_per_pixel"; echo 960 > "$FBSYS/stride"
slept=; woke=0
sleep() { slept="$slept$1 "; }
wake_panel() { woke=1; }
fresh() { : > "$FB"; rm -f "$FBSYS/pan"; slept=; woke=0; }
fresh; show_screen no-card
check '[ -s "$FB" ] && gzip -dc "$pics/no-card.rgb565.gz" | cmp -s - "$FB"' "the picture reaches the framebuffer"
check '[ "$(cat "$FBSYS/pan" 2>/dev/null)" = 0,0 ]' "and the panel is told to show the first page"
check '[ $woke = 1 ] && [ "$slept" = "7 " ]' "with the panel awake, for long enough to read"
fresh; show_screen nothing-by-this-name
check '[ ! -s "$FB" ] && [ -z "$slept" ]' "no picture, no waiting"
fresh; echo 32 > "$FBSYS/bits_per_pixel"; show_screen no-card
check '[ ! -s "$FB" ] && [ -z "$slept" ]' "another pixel format is left alone"
echo 16 > "$FBSYS/bits_per_pixel"; echo 1920 > "$FBSYS/stride"; fresh; show_screen no-card
check '[ ! -s "$FB" ] && [ -z "$slept" ]' "and so is another line length"
echo 960 > "$FBSYS/stride"; fresh; FB=$tmp/no/such/fb; show_screen no-card; rc=$?; FB=$tmp/fb
check '[ $rc = 0 ] && [ -z "$slept" ]' "a framebuffer that cannot be written does not stop the rescue"
unset -f sleep

# Which picture goes with which failure.
sed -n '/^rescue() {/,/^}/p' "$src" | sed 's/while true; do sleep 3600; done/:/' > "$tmp/rescue.sh"
. "$tmp/rescue.sh"
order=
sd_mounted() { [ "$card" = 1 ]; }
start_adb() { order="$order adb"; }
show_screen() { order="$order screen:$1"; }
run_stock() { order="$order stock"; }
wake_panel() { :; }
card=0; order=; rescue "why" no-card
check '[ "$order" = " adb screen:no-card stock" ]' "ADB first, then the picture, then the stock player"
order=; rescue "why"
check '[ "$order" = " adb stock" ]' "a rescue somebody asked for shows no picture"
card=0; check '[ "$(rescue_screen_for_no_frontend)" = no-card ]' "no frontend and no card: say there is no card"
card=1; check '[ "$(rescue_screen_for_no_frontend)" = no-frontend ]' "with a card: say there is no frontend"
check 'grep -q "rescue \"no valid frontend.*\" \"\$(rescue_screen_for_no_frontend)\"" "$src"' "the main flow passes it on"
check 'grep -q "crashed 3 times in a row\" frontend-stopped" "$src"' "a crash loop has its own picture"

# Charging: the indicator and what a frontend is told. The charger is followed once a few seconds;
# each step below is given the time, so no test waits.
{ sed -n '/^# --- charging/,/^# --- end of charging/p' "$src"; } > "$tmp/charge.sh"
. "$tmp/charge.sh"
check 'command -v charge_step >/dev/null' "charge_step exists"
T=$tmp/chg; mkdir -p "$T"
TYPEC=$T/typec; CHARGER_STATUS=$T/status; CAPACITY=$T/capacity; INTERRUPTS=$T/interrupts
LEDDIR=$T/led; CHARGE_STATE=$T/state; mkdir -p "$LEDDIR"
IIN_LIM=$T/iin_lim; IIN_FULL=2000000; UDC_STATE=$T/udc; echo 2000000 > "$IIN_LIM"; echo "not attached" > "$UDC_STATE"
SOURCE_UA=$T/source_ua; STEP_CHG=$T/step; echo 0 > "$SOURCE_UA"; echo 1 > "$STEP_CHG"
logged=
log() { logged="$logged|$*"; }
world() { # plugged status capacity irqs
    echo "$1" > "$TYPEC"; echo "$2" > "$CHARGER_STATUS"; echo "$3" > "$CAPACITY"
    printf '           CPU0\n 72:          0      GPIO  23  axp2101_irq_chip\n103:   %7s      GPIO   1  mp2731_irq\n' "$4" > "$INTERRUPTS"
}
led() { cat "$LEDDIR/led_pattern" 2>/dev/null; }
said() { cat "$CHARGE_STATE" 2>/dev/null; }
is() { [ "$(said)" = "$1" ] && [ "$(led)" = "$2" ]; }
fresh_charge() { charge_reset; rm -f "$LEDDIR/led_pattern" "$CHARGE_STATE"; logged=; }

fresh_charge
world 0 Discharging 40 100; charge_step 1000
check 'is unplugged 12' "not plugged in: dim sky blue"
world 1 "Not charging" 40 101; charge_step 1002
check 'is checking 12' "just plugged in: not judged yet, the indicator left as it was"
world 1 Charging 40 101; charge_step 1008
check 'is charging 13' "charging: sky blue, slow blink"
for t in 1018 1028 1038 1048; do charge_step $t; done
check 'is charging 13' "a quiet charger stays that way"
world 1 Charging 95 101; charge_step 1050
check 'is full 3' "from 95 % on: sky blue, steady"
world 1 Full 100 101; charge_step 1052
check 'is full 3' "and when the charger says full"
world 1 "Not charging" 97 101; for t in 1060 1100 1140 1200; do charge_step $t; done
check 'is full 3' "a charger resting near the top is not a fault"
world 0 Discharging 97 102; charge_step 1202
check 'is unplugged 12' "unplugged again"

# The fault as seen on the device: about 17 interrupts in 10 s, never charging for long.
fresh_charge; world 1 "Not charging" 22 500; charge_step 2000
n=500; for t in 2002 2004 2006 2008 2010 2012 2014 2016; do n=$((n + 3)); world 1 Discharging 22 $n; charge_step $t; done
check 'is unstable 10' "a charger that keeps dropping: magenta, within about 15 s"
check 'echo "$logged" | grep -q "charging unstable"' "and the log says so, to look at afterwards"
logged_once=$logged
world 1 Charging 22 $n; for t in 2030 2060 2090; do charge_step $t; done
check 'is unstable 10' "it stays said until the cable is out, even if it settles"
check '[ "$logged" = "$logged_once" ]' "and is logged once"
world 0 Discharging 22 $n; charge_step 2092; world 1 Charging 22 $((n + 1)); charge_step 2094
for t in 2100 2112 2124; do charge_step $t; done
check 'is charging 13' "plugging in again starts afresh"

# The interrupts of plugging in itself do not count, nor does a stray one.
fresh_charge; world 1 Charging 50 10; charge_step 3000; world 1 Charging 50 30; charge_step 3003
charge_step 3006; world 1 Charging 50 31; charge_step 3017; charge_step 3030
check 'is charging 13' "a burst while plugging in is let pass"

fresh_charge; world 1 "Not charging" 40 10; charge_step 4000; charge_step 4006; charge_step 4050
check 'is checking ""' "not charging for a short while is not a fault yet"
charge_step 4070
check 'is unstable 10' "plugged in for a minute without charging, and not full: a fault"
world 1 Charging 40 10; charge_step 4072
check 'is charging 13' "that one clears when it starts charging"

# The input current: 500 mA until the other end is known to give more (2026-12-01: HiBy's player
# limits it so when a computer configures the port; with a C-to-A cable on a computer the charger
# drops at 2 A and not at 500 mA).
lim() { cat "$IIN_LIM" 2>/dev/null; }
# at <time> <plugged> <source uA> <controller state>
at() { echo "$3" > "$SOURCE_UA"; echo "$4" > "$UDC_STATE"; world "$2" Charging 50 700; charge_step "$1"; }
fresh_input() { fresh_charge; echo 2000000 > "$IIN_LIM"; }

fresh_input; at 100 0 0 "not attached"
check '[ "$(lim)" = 500000 ]' "no cable: ready at 500 mA before one goes in"
at 105 1 0 default;      check '[ "$(lim)" = 500000 ]' "going in: 500 mA"
at 107 1 0 configured;   check '[ "$(lim)" = 500000 ]' "a computer that does not say its current: 500 mA"
for t in 112 130 600; do at $t 1 0 configured; done
check '[ "$(lim)" = 500000 ]' "and it stays"
at 602 1 0 suspended;    check '[ "$(lim)" = 500000 ]' "a computer that sleeps is still a computer"

fresh_input; at 200 0 0 "not attached"; at 201 1 0 powered; at 203 1 0 powered
check '[ "$(lim)" = 500000 ]' "a charger: still 500 mA while the port has not been seen out"
at 206 1 0 powered
check '[ "$(lim)" = 2000000 ]' "a charger, 5 s on: the whole current"
at 220 1 0 configured
check '[ "$(lim)" = 500000 ]' "a computer after all, later: 500 mA again"
at 230 0 0 "not attached"
check '[ "$(lim)" = 500000 ]' "the cable out: ready at 500 mA again"

fresh_input; at 300 0 0 "not attached"; at 301 1 3000000 configured
check '[ "$(lim)" = 2000000 ]' "a source that says what it gives (C to C on a computer): the whole current, at once"
at 320 1 3000000 configured
check '[ "$(lim)" = 2000000 ]' "and it stays"
at 330 1 0 configured
check '[ "$(lim)" = 500000 ]' "if it stops saying so on a computer: 500 mA"

for state in default addressed attached "" ; do
    fresh_input; at 400 1 0 "$state"; at 430 1 0 "$state"
    check '[ "$(lim)" = 500000 ]' "state \"$state\" does not show a charger: 500 mA"
done
fresh_input; rm -f "$UDC_STATE"; world 1 Charging 50 700; echo 0 > "$SOURCE_UA"; charge_step 500; charge_step 530
check '[ "$(lim)" = 500000 ]' "a state that cannot be read: 500 mA"
echo "not attached" > "$UDC_STATE"; charge_step 532
check '[ "$(lim)" = 2000000 ]' "a port with no data lines at all (not attached, cable in): the whole current"

fresh_input; at 600 1 0 configured
check '[ "$(lim)" = 500000 ] && [ -z "$logged" ]' "started with the cable already in a computer: 500 mA at the first look, nothing to log"
echo 2000000 > "$IIN_LIM"; at 605 1 0 configured
check '[ "$(lim)" = 500000 ]' "a value changed by something else is put back"

fresh_input; echo 500000 > "$IIN_LIM"
check 'sed -n "/^charge_monitor_stop() {/,/^}/p" "$src" | grep -q "input_write \"\$IIN_FULL\""' "whoever comes next gets the whole current"
check '! grep -q "sdp_current_max\|heal_" "$src"' "nothing is left of the way before this one"
echo 0 > "$SOURCE_UA"; echo "not attached" > "$UDC_STATE"

logs() { echo "$logged" | tr '|' '\n' | grep -c "$1"; }
# run <from> <to> <interrupts per 2 s> [status]: a look every 2 s
run() {
    t=$1
    while [ $t -le $2 ]; do
        seen=$((seen + $3)); world 1 "${4:-Charging}" $level $seen; charge_step $t
        t=$((t + 2))
    done
}

# The charge limit ([charge] limit): charging stops at it and starts again 3 % below, only where the
# USB-C port says what current it can give (the maintainer's choice, 2026-12-01).
step() { cat "$STEP_CHG" 2>/dev/null; }
fresh_limit() { # <limit> <source uA> <level>
    LIMIT=$1; echo "$2" > "$SOURCE_UA"; fresh_charge; echo 1 > "$STEP_CHG"; level=$3; seen=900
    world 1 Charging $level $seen; }
fresh_limit 80 3000000 78; run 100 130 0
check '[ "$(step)" = 1 ] && is charging 13' "below the limit: charging as ever"
level=80; run 132 134 0
check '[ "$(step)" = 0 ] && is full 3' "at the limit: charging stopped, shown steady"
check '[ "$(logs "held at the 80 % limit")" = 1 ]' "and the log says so"
level=78; run 136 200 0
check '[ "$(step)" = 0 ]' "2 % lower: still stopped"
run 202 400 0 "Not charging"
check '[ "$(step)" = 0 ] && is full 3' "stopped on purpose is not the fault of not charging"
level=77; run 402 404 0
check '[ "$(step)" = 1 ] && is charging 13' "3 % lower: charging again"
level=80; run 406 408 0; level=77; run 410 412 0; level=80; run 414 416 0
check '[ "$(step)" = 0 ] && [ "$(logs "held at")" = 1 ]' "round again, with no further line in the log"
world 0 Discharging 80 $seen; charge_step 418
check '[ "$(step)" = 1 ] && is unplugged 12' "the cable out: put back"

fresh_limit 80 0 90; run 500 560 0
check '[ "$(step)" = 1 ]' "a source that does not say its current: no limit"
fresh_limit 80 "" 90; run 600 630 0
check '[ "$(step)" = 1 ]' "nor one that cannot be read"
fresh_limit 80 3000000 85; run 700 720 0; echo 0 > "$SOURCE_UA"; run 722 724 0
check '[ "$(step)" = 1 ]' "if the source stops saying it, charging is given back"
fresh_limit 80 3000000 85; run 800 820 0; echo "" > "$CAPACITY"; charge_step 822
check '[ "$(step)" = 1 ]' "a level that cannot be read: charging is given back"
fresh_limit 100 3000000 100; run 900 930 0 Full
check '[ "$(step)" = 1 ]' "100 is no limit"

# Dropping after, or during, a hold: this connection gets no more holds.
fresh_limit 80 3000000 80; run 1100 1120 0; level=77; run 1122 1124 0
run 1126 1150 3 Discharging; told=1150
check '[ "$(step)" = 1 ]' "(charging again, then dropping)"
level=85; run $((told + 2)) $((told + 40)) 0
check '[ "$(step)" = 1 ] && [ "$(logs "no limit on this connection")" = 1 ]' "after dropping, no limit on that connection"
world 0 Discharging 85 $seen; charge_step $((told + 42)); world 1 Charging 85 $seen
run $((told + 44)) $((told + 70)) 0
check '[ "$(step)" = 0 ]' "the next connection has it again"
fresh_limit 80 3000000 85; run 1300 1320 0; run 1322 1346 3 Discharging
check '[ "$(step)" = 1 ]' "dropping while stopped: charging is given back"

# What [charge] limit may say.
for v in 99 80 70 60 100; do check '[ "$(limit_from '"$v"')" = '"$v"' ]' "limit $v is taken"; done
for v in "" 50 85 abc 80%; do check '[ "$(limit_from "'"$v"'")" = 99 ]' "limit \"$v\" is not one: 99"; done
check 'sed -n "/^charge_monitor_start() {/,/^}/p" "$src" | grep -q "limit_from \"\$(ini_get charge limit)\""' "the setting is read from config.ini"
check 'sed -n "/^charge_monitor_stop() {/,/^}/p" "$src" | grep -q "step_write 1" && sed -n "/^charge_monitor_start() {/,/^}/p" "$src" | grep -q "step_write 1"' \
    "charging is given back when the monitor stops, and when one starts"

echo 0 > "$SOURCE_UA"; LIMIT=99
# How often to look: quickly only while something is being decided.
fresh_charge; world 0 Discharging 40 1; charge_step 6000
check '[ "$(charge_interval)" = 5 ]' "unplugged: every 5 s"
world 1 Charging 40 1; charge_step 6005
check '[ "$(charge_interval)" = 2 ]' "just plugged in: every 2 s"
charge_step 6012
check '[ "$(charge_interval)" = 5 ]' "charging: every 5 s"
# The fault is still found at that pace.
fresh_charge; world 1 "Not charging" 22 500; t=7000; n=500; found=
while [ $t -le 7040 ] && [ -z "$found" ]; do
    n=$((500 + (t - 7000) * 17 / 10)); world 1 Discharging 22 $n; charge_step $t
    [ "$(said)" = unstable ] && found=$((t - 7000)) || t=$((t + $(charge_interval)))
done
check '[ -n "$found" ] && [ "$found" -le 20 ]' "a dropping charger is found within 20 s (${found:-never})"

# An image without patterns 12 and 13 (the driver refuses a number it does not have).
led_write() { [ "$1" -le 11 ] && echo "$1" > "$LEDDIR/led_pattern"; }
fresh_charge; world 0 Discharging 40 1; charge_step 5000
check 'is unplugged 3' "without pattern 12: the plain sky blue"
world 1 Charging 40 1; charge_step 5002; charge_step 5010
check 'is charging 6' "without pattern 13: the orange slow blink every image has"
unset -f led_write

# The indicator switched off by config.ini: nothing is lit, and the charger is still looked after.
fresh_input; LED_QUIET=1; rm -f "$LEDDIR/led_pattern"; at 700 1 0 configured; at 710 1 0 configured
check '[ "$(lim)" = 500000 ] && [ ! -e "$LEDDIR/led_pattern" ]' "indicator off: the input is still limited, and nothing is lit"
LED_QUIET=; echo 0 > "$SOURCE_UA"; echo "not attached" > "$UDC_STATE"
check '! sed -n "/^charge_monitor_start() {/,/^}/p" "$src" | grep -q "! led_off_asked"' "the monitor starts whether or not the indicator is wanted"

# Held at 500 mA, the indicator is yellow-green (14 steady, 15 blinking) instead of sky blue, and a
# frontend is told the input current in a file of its own.
CHARGE_INPUT=$T/input
. "$tmp/charge.sh"                      # (an earlier check took led_write away)
LEDDIR=$T/led; CHARGE_STATE=$T/state; CHARGE_INPUT=$T/input; TYPEC=$T/typec; CHARGER_STATUS=$T/status
CAPACITY=$T/capacity; INTERRUPTS=$T/interrupts; IIN_LIM=$T/iin_lim; UDC_STATE=$T/udc; SOURCE_UA=$T/source_ua; STEP_CHG=$T/step
echo 0 > "$SOURCE_UA"; echo "not attached" > "$UDC_STATE"
fed() { cat "$CHARGE_INPUT" 2>/dev/null; }
shown() { world 1 "$2" "$3" 700; charge_step "$1"; }
fresh_input; LIMIT=100; at 800 0 0 "not attached"
check '[ "$(led)" = 12 ] && [ ! -e "$CHARGE_INPUT" ]' "no cable: dim sky blue, and no input current is said"
at 801 1 0 configured; echo configured > "$UDC_STATE"; shown 810 Charging 50
check 'is charging 15 && [ "$(fed)" = 500000 ]' "charging at 500 mA: yellow-green, slow blink"
shown 812 Charging 96
check 'is full 14' "near full at 500 mA: yellow-green, steady"
echo 3000000 > "$SOURCE_UA"; shown 814 Charging 50
check 'is charging 13 && [ "$(fed)" = 2000000 ]' "the whole current: sky blue as before, the same word"
shown 816 Full 100
check 'is full 3' "and steady sky blue when full"
echo 0 > "$SOURCE_UA"; shown 818 Charging 50; FAULT=dropping; charge_says unstable
check '[ "$(led)" = 10 ]' "a fault is magenta, limited or not"
FAULT=; at 830 0 0 "not attached"
check '[ "$(led)" = 12 ] && [ ! -e "$CHARGE_INPUT" ]' "the cable out: dim sky blue, the input file gone"
led_write() { [ "$1" -le 13 ] && echo "$1" > "$LEDDIR/led_pattern"; }
fresh_input; at 900 1 0 configured; shown 910 Charging 50
check 'is charging 8' "an image without 14 and 15: the stock green"
unset -f led_write; led_write() { { echo "$1" > "$LEDDIR/led_pattern"; } 2>/dev/null; }
LIMIT=99; echo 0 > "$SOURCE_UA"; echo "not attached" > "$UDC_STATE"
check 'grep -q "BASEOS_CHARGE_INPUT=" "$src"' "a frontend is told where the input current is"
check 'sed -n "/^charge_monitor_stop() {/,/^}/p" "$src" | grep -q "CHARGE_INPUT"' "and the file goes when the monitor stops"

# Who runs it.
check 'sed -n "/^run_stock() {/,/^}/p" "$src" | grep -q charge_monitor_stop' "the stock player gets the indicator to itself"
check 'grep -q "^charge_monitor_start$" "$src"' "the main flow starts it for a frontend"
check 'grep -q "BASEOS_CHARGE_STATE=" "$src"' "a frontend is told where the state is"
check '! sed -n "/^setup_led() {/,/^}/p" "$src" | grep -q battery-charging' "the trigger that never lit anything is gone"

# The four patterns the image adds: after the stock eleven, which are not touched.
adder=$here/add_led_patterns.sh
stock_leds() { echo 'insmod leds_sgm31324_add.ko'; echo 'echo alloc=16 > sgm31324'
  i=1; while [ $i -le 11 ]; do echo "echo regs=\"stock$i\"  > sgm31324"; i=$((i + 1)); done
  echo 'echo register > sgm31324'; }
pat() { grep regs= "$tmp/leds.sh" | sed -n "$1p"; }
want() { printf 'echo regs="%s"  > sgm31324' "$1"; }
stock_leds > "$tmp/leds.sh"; cp "$tmp/leds.sh" "$tmp/leds.orig"
check 'sh "$adder" "$tmp/leds.sh" >/dev/null 2>&1' "the patterns can be added to the load script"
check '[ "$(grep -c regs= "$tmp/leds.sh")" = 15 ] && [ "$(tail -n 1 "$tmp/leds.sh")" = "echo register > sgm31324" ]' \
    "fifteen in all, before the registration"
check '[ "$(head -n 13 "$tmp/leds.sh")" = "$(head -n 13 "$tmp/leds.orig")" ]' "the stock ones as they were"
check '[ "$(pat 12)" = "$(want 00000000540000000000)" ]' "12: dim sky blue"
check '[ "$(pat 13)" = "$(want 001E7D0068BB00060606)" ]' "13: sky blue, slow blink"
check '[ "$(pat 14)" = "$(want 000000004500060D0006)" ]' "14: yellow-green"
check '[ "$(pat 15)" = "$(want 001E7D004ABB060D0006)" ]' "15: yellow-green, slow blink"
# An image is built up in steps, each one running build_image.sh on the last one's result.
cp "$tmp/leds.sh" "$tmp/leds.once"
check 'sh "$adder" "$tmp/leds.sh" >/dev/null 2>&1 && cmp -s "$tmp/leds.sh" "$tmp/leds.once"' \
    "a script that has them already passes, unchanged"
grep -v '000000004500060D0006\|001E7D004ABB060D0006' "$tmp/leds.once" > "$tmp/leds.sh"
check 'sh "$adder" "$tmp/leds.sh" >/dev/null 2>&1 && cmp -s "$tmp/leds.sh" "$tmp/leds.once"' \
    "an image with 12 and 13 gets 14 and 15 only"
sed 's/001E7D0068BB00060606/001E7D0068BB00070707/' "$tmp/leds.once" > "$tmp/other.sh"; cp "$tmp/other.sh" "$tmp/other.orig"
check '! sh "$adder" "$tmp/other.sh" >/dev/null 2>&1 && cmp -s "$tmp/other.sh" "$tmp/other.orig"' \
    "patterns that are not ours stop the build"
stock_leds | sed '/stock7/d' > "$tmp/short.sh"; cp "$tmp/short.sh" "$tmp/short.orig"
check '! sh "$adder" "$tmp/short.sh" >/dev/null 2>&1 && cmp -s "$tmp/short.sh" "$tmp/short.orig"' \
    "a script that is not the one expected stops the build, unchanged"
check 'grep -q add_led_patterns.sh "$here/build_image.sh"' "the image build adds them"
exit $fail
