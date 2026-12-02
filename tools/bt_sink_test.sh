#!/bin/sh
# measurements/0042. Runs on the HiBy: Bluetooth receive for SECONDS, captured to a file on the card. **No audio output is
# opened.** Pauses the launcher and the player, swaps bluealsa to the sink profile, and puts all of it
# back however this ends.
SECONDS_TO_TAKE=${1:-120}
C=/usr/data/mnt/sd_0/_r3proii
D=$C/tmp/bt-test
NAME=HIBY-SINK-TEST
say() { echo "$(cut -d' ' -f1 /proc/uptime) $*"; }
[ "$(cat /sys/class/switch/headset/state)$(cat /sys/class/switch/balance/state)" = 00 ] || { say "something is plugged into a jack; not started"; exit 1; }
[ -z "$(pidof bluealsa-aplay)" ] || { say "bluealsa-aplay is running; not started"; exit 1; }
mkdir -p $D
HELD="$(pidof baselaunch) $(pidof hiby-shell)"
SINK=; CAP=; AGENT=; MON=
restore() {
    say "restoring"
    [ -n "$CAP" ] && kill $CAP 2>/dev/null
    [ -n "$MON" ] && kill $MON 2>/dev/null
    bt-adapter --set Discoverable 0 >/dev/null 2>&1
    for dev in $(bt-device -l 2>/dev/null | sed -n 's/^ESP_A2DP_SRC (\(.*\))$/\1/p'); do
        bt-device -d "$dev" >/dev/null 2>&1; bt-device -r "$dev" >/dev/null 2>&1
    done
    bt-adapter --set Alias "HiBy R3PROII" >/dev/null 2>&1
    [ -n "$AGENT" ] && { kill $AGENT 2>/dev/null; killall bluetoothctl 2>/dev/null; }
    bt-adapter --set Powered 0 >/dev/null 2>&1
    hciconfig hci0 down 2>/dev/null
    [ -n "$SINK" ] && kill $SINK 2>/dev/null
    sleep 1
    [ -n "$(pidof bluealsa)" ] || setsid /usr/bin/bluealsa -p a2dp-source --a2dp-volume </dev/null >/dev/null 2>&1 &
    [ -n "$(pidof bt-agent)" ] || setsid bt-agent -c NoInputNoOutput </dev/null >/dev/null 2>&1 &
    sleep 1
    for p in $HELD; do kill -CONT $p 2>/dev/null; done
    sync
    say "restored"
}
trap restore EXIT
trap 'exit 1' HUP INT TERM
for p in $HELD; do kill -STOP $p; done
say "held: $HELD"
killall bluealsa 2>/dev/null; killall bt-agent 2>/dev/null; sleep 1
hciconfig hci0 up || { say "hci0 does not come up"; exit 1; }
btmon -w $D/btmon.snoop >/dev/null 2>&1 &
MON=$!
bt-adapter --set Powered 1 >/dev/null 2>&1
# An agent that can be answered: the pairing and, for a device not yet trusted, the service.
( echo "agent NoInputNoOutput"; sleep 1; echo "default-agent"; i=0
  while [ $i -lt $((SECONDS_TO_TAKE + 120)) ]; do sleep 2; echo yes; i=$((i + 2)); done ) |
    bluetoothctl > $D/agent.log 2>&1 &
AGENT=$!
sleep 2
# SBC only, unless told otherwise: the test sender gives up if the first endpoint it asks about is
# another codec (the sink listed LDAC first, 2026-12-01).
/usr/bin/bluealsa -p a2dp-sink ${CODECS:--c -LDAC -c -aptX -c -aptX-HD -c -AAC -c -UAT} > $D/bluealsa.log 2>&1 &
SINK=$!
sleep 2
bt-adapter --set Powered 1 >/dev/null 2>&1
bt-adapter --set Alias $NAME >/dev/null 2>&1
bt-adapter --set Pairable 1 >/dev/null 2>&1
bt-adapter --set Discoverable 1 >/dev/null 2>&1
hciconfig hci0 sspmode 1 2>/dev/null
say "waiting for the sender"
PCM=; i=0
while [ $i -lt 90 ]; do
    PCM=$(bluealsa-cli list-pcms 2>/dev/null | grep a2dpsnk | head -n 1)
    [ -n "$PCM" ] && break
    sleep 2; i=$((i + 2))
done
[ -n "$PCM" ] || {
    say "nothing connected in 90 s"; bluealsa-cli list-pcms; bt-device -l | sed 's/(.*)//'; tail -5 $D/bluealsa.log
    say "agent said:"; sed 's/\x1b\[[0-9;]*m//g' $D/agent.log | grep -iE "agent|pair|confirm|authori|fail|connect" | sed -E 's/([0-9A-Fa-f]{2}[:_]){5}[0-9A-Fa-f]{2}/XX/g' | tail -14
    say "monitor:"; kill $MON 2>/dev/null; MON=; sleep 1
    btmon -r $D/btmon.snoop 2>/dev/null | grep -iE "Status:|Reason:|IO Capability|Confirmation|Pairing|Authentication|AVDTP|Connect Complete|Security" | sed -E 's/([0-9A-Fa-f]{2}[:_]){5}[0-9A-Fa-f]{2}/XX/g' | uniq -c | sed -n 1,50p
    exit 1; }
say "connected after about $i s"
bluealsa-cli info "$PCM"
say "capture starts"
bluealsa-cli open "$PCM" > $D/capture.raw 2> $D/capture.err &
CAP=$!
hz=100
cpu() { awk '/^cpu / { busy = $2 + $3 + $4 + $7 + $8; print busy, busy + $5 + $6 }' /proc/stat; }
proc() { awk '{ print $14 + $15 }' /proc/$1/stat 2>/dev/null || echo 0; }
set -- $(cpu); B0=$1; T0=$2; S0=$(proc $SINK); C0=$(proc $CAP)
t=0
while [ $t -lt $SECONDS_TO_TAKE ]; do
    sleep 10; t=$((t + 10))
    read up _ < /proc/uptime
    say "t=$t bytes=$(wc -c < $D/capture.raw) sink_rss=$(awk '/VmRSS/ {print $2}' /proc/$SINK/status) memavail=$(awk '/MemAvailable/ {print $2}' /proc/meminfo)"
    kill -0 $CAP 2>/dev/null || { say "capture ended early: $(tail -2 $D/capture.err)"; break; }
done
set -- $(cpu); say "cpu busy ticks $(($1 - B0)) of $(($2 - T0)); bluealsa ticks $(($(proc $SINK) - S0)); capture ticks $(($(proc $CAP) - C0))"
kill $CAP 2>/dev/null; CAP=
say "bluealsa log:"; sed -E 's/([0-9A-Fa-f]{2}[:_]){5}[0-9A-Fa-f]{2}/XX/g' $D/bluealsa.log | tail -8
