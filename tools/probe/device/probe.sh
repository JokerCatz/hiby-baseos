#!/bin/sh
# hiby_probe - read-only hardware/software inventory for HiBy R3 Pro II (HiBy OS, X1600E)
# Runs ON THE DEVICE under busybox sh. Never writes to sysfs/proc, never kills processes.
#
# Usage:
#   probe.sh snapshot <label>          full inventory -> $OUT/<label>/
#   probe.sh watch <seconds> [ms]      poll audio state, log only changes -> $OUT/watch_<ts>.log
#   probe.sh trace <seconds>           strace hiby_player (ioctl/open/write on dev+sys) -> $OUT/trace_<ts>.log
#   probe.sh input <seconds>           record raw input events (getevent) -> $OUT/input_<ts>.log
#
# OUT defaults to /usr/data/mnt/sd_0/hiby_probe (SD card, to avoid wearing internal flash).

if [ -n "$HPROBE_OUT" ]; then OUT="$HPROBE_OUT"
elif [ -d /usr/data/mnt/sd_0 ]; then OUT="/usr/data/mnt/sd_0/hiby_probe"
else OUT="/tmp/hiby_probe"; fi
mkdir -p "$OUT" || exit 1

now() { cut -d' ' -f1 /proc/uptime; }

# sub-second sleep: busybox usleep, else sleep with fraction, else 1s
nap_ms() {
    if command -v usleep >/dev/null 2>&1; then usleep $(( $1 * 1000 ))
    else sleep "$(awk -v m="$1" 'BEGIN{printf "%.3f", m/1000}')" 2>/dev/null || sleep 1; fi
}

# run "<title>" <cmd...>  -> prints header + output, never fails
run() {
    t="$1"; shift
    echo "### $t"
    echo "\$ $*"
    "$@" 2>&1
    echo
}

# run_to <secs> "<title>" <cmd...>  -> like run(), but kills the command after <secs>.
# The device busybox has no `timeout`, and some tools here never exit (e.g. getevent -p).
run_to() {
    lim="$1"; t="$2"; shift 2
    echo "### $t"
    echo "\$ $* (max ${lim}s)"
    "$@" > "$OUT/.run_to.$$" 2>&1 &
    cpid=$!
    i=0
    while [ "$i" -lt "$lim" ]; do
        kill -0 "$cpid" 2>/dev/null || break
        sleep 1; i=$((i+1))
    done
    if kill -0 "$cpid" 2>/dev/null; then
        kill -9 "$cpid" 2>/dev/null
        cat "$OUT/.run_to.$$"
        echo "(timed out after ${lim}s, killed)"
    else
        cat "$OUT/.run_to.$$"
    fi
    rm -f "$OUT/.run_to.$$"
    echo
}

# dump every readable regular file under a dir (depth-limited), skipping huge/binary ones
dumpdir() {
    d="$1"; depth="${2:-2}"
    [ -d "$d" ] || { echo "(missing $d)"; return; }
    find "$d" -maxdepth "$depth" -type f 2>/dev/null | sort | while read -r f; do
        case "$f" in
            */uevent|*/power/*|*/subsystem/*|*/driver/*) continue ;;
        esac
        [ -r "$f" ] || continue
        v=$(head -c 512 "$f" 2>/dev/null | tr '\0' ' ' | head -n 5)
        echo "$f = $v"
    done
}

codec_sysfs_dirs() {
    find /sys/devices /sys/bus/i2c/devices -name reg_val 2>/dev/null | while read -r f; do dirname "$f"; done | sort -u
}

# Card numbers. This kernel may be built without sound procfs (R3 Pro II 1.x has no
# /proc/asound at all), so fall back to the control devices in /dev/snd.
cards() {
    if [ -d /proc/asound ]; then
        ls /proc/asound 2>/dev/null | sed -n 's/^card\([0-9]*\)$/\1/p'
    else
        ls /dev/snd 2>/dev/null | sed -n 's/^controlC\([0-9]*\)$/\1/p'
    fi
}

# ---------------------------------------------------------------- snapshot
snapshot() {
    label="$1"
    [ -n "$label" ] || { echo "need a label"; exit 1; }
    D="$OUT/$label"; mkdir -p "$D"
    echo "snapshot -> $D"

    { run "uname" uname -a
      run "uptime" cat /proc/uptime
      run "cmdline" cat /proc/cmdline
      run "cpuinfo" cat /proc/cpuinfo
      run "meminfo" head -n 8 /proc/meminfo
      run "version files" sh -c 'cat /etc/version* /usr/resource/version* 2>/dev/null; ls /etc | grep -i ver'
      run "mounts" cat /proc/mounts
      run "df" df -h
      run "mtd" cat /proc/mtd
      run "partitions" cat /proc/partitions
    } > "$D/system.txt"

    { run "ps" ps -o pid,ppid,user,vsz,stat,args
      run "lsmod" lsmod
      run "listening sockets" netstat -lnpx
      run "tcp/udp" netstat -lntup
      run "/var/run" ls -la /var/run /tmp
      for p in hiby_player sys_server bluetoothd bluealsa bt-agent adbd dbus-daemon mdev; do
          for pid in $(pidof $p); do
              run "${p}[$pid] cmdline" sh -c "tr '\0' ' ' < /proc/$pid/cmdline"
              run "${p}[$pid] open fds" ls -l /proc/$pid/fd
              run "${p}[$pid] maps (libs)" sh -c "grep -oE '/[^ ]+\.so[^ ]*' /proc/$pid/maps | sort -u"
          done
      done
    } > "$D/processes.txt"

    { run "aplay -l" aplay -l
      run "aplay -L" aplay -L
      run "asound cards" cat /proc/asound/cards
      run "asound devices" cat /proc/asound/devices
      run "asound pcm" cat /proc/asound/pcm
      for c in $(cards); do
          run "card$c id" cat /proc/asound/card$c/id
          run "amixer -c $c contents" amixer -c "$c" contents
          for s in /proc/asound/card$c/pcm*/sub*; do
              [ -d "$s" ] || continue
              run "$s/status" cat "$s/status"
              run "$s/hw_params" cat "$s/hw_params"
              run "$s/sw_params" cat "$s/sw_params"
          done
          for i in /proc/asound/card$c/pcm*/info; do run "$i" cat "$i"; done
      done
      run "dev/snd" ls -l /dev/snd
    } > "$D/alsa.txt"

    { for d in $(codec_sysfs_dirs); do
          echo "=== codec sysfs: $d"
          ls -l "$d"
          for f in reg_val write_lr_flag; do
              [ -r "$d/$f" ] && run "$d/$f" cat "$d/$f"
          done
      done
      echo "=== platform devices of interest"
      for d in /sys/devices/platform/hm100 /sys/devices/platform/earpods_adc \
               /sys/devices/platform/jz-i2c.1/i2c-1/1-0048 /sys/devices/platform/sa-snd-hp1000bt.0; do
          dumpdir "$d" 1
      done
      run "switch class" sh -c 'for s in /sys/class/switch/*; do echo "$s: $(cat $s/name 2>/dev/null) state=$(cat $s/state 2>/dev/null)"; done'
      run "sa devices" ls -l /dev/sa-config /dev/sa_hgl_dma /dev/uac_sa /dev/hidg0 /dev/uinput
      run "module params" sh -c 'for m in /sys/module/*/parameters; do for p in $m/*; do echo "$p=$(cat $p 2>/dev/null)"; done; done | grep -E "cs43198|sass_|hbc|sa_|snd|aic"'
    } > "$D/audio_hw.txt"

    { run "fb0 fbset" fbset -i
      dumpdir /sys/class/graphics/fb0 1
      dumpdir /sys/class/backlight 2
      run "input devices" cat /proc/bus/input/devices
      run_to 5 "getevent -p" getevent -p
      dumpdir /sys/class/leds 2
    } > "$D/display_input.txt"

    { dumpdir /sys/class/power_supply 2
      run "axp power-on type" cat /sys/class/axppower/axppoweron_type
      run "power state" cat /sys/power/state
      run "wakeup sources" cat /sys/kernel/debug/wakeup_sources
      run "typec" sh -c 'for f in /sys/class/typec/*/*; do [ -f "$f" ] && echo "$f=$(cat $f 2>/dev/null)"; done'
    } > "$D/power.txt"

    { run "udc" sh -c 'ls /sys/class/udc; cat /sys/class/udc/*/state'
      run "android_usb" sh -c 'cat /sys/class/android_usb/android0/functions /sys/class/android_usb/android0/state 2>&1'
      run "configfs gadgets" sh -c 'find /sys/kernel/config/usb_gadget -maxdepth 3 2>/dev/null'
      run "uac_sa" sh -c 'for f in /sys/class/android_usb/f_uac_sa/*; do [ -f "$f" ] && echo "$f=$(cat $f 2>/dev/null)"; done'
      run "disableadb flag" ls -l /usr/data/disableadb
    } > "$D/usb.txt"

    { run "rfkill" sh -c 'for r in /sys/class/rfkill/*; do echo "$r $(cat $r/name) type=$(cat $r/type) state=$(cat $r/state)"; done'
      run "hciconfig" hciconfig -a
      run "bt init flag" ls -l /tmp/bt_init_ok
      run "bluealsa pcms" bluealsa-cli list-pcms
      run "bluealsa services" bluealsa-cli list-services
      run "bt-adapter info" bt-adapter -i
      run "paired devices" bt-device -l
      run "user alsa.conf" cat /usr/data/alsa.conf
      run "bt mac" cat /usr/data/bt_macaddr.txt
      run "wlan" sh -c 'ip addr show wlan0; cat /data/wifi_status.txt'
    } > "$D/bluetooth_net.txt"

    { run "init.d" ls -l /etc/init.d /etc/init.d/adb
      run "md5 of key binaries" md5sum /usr/bin/hiby_player /usr/bin/sys_server /usr/bin/bluealsa /usr/bin/hiby_player.sh
      run "data dir" ls -la /usr/data /data
      run "dmesg (tail 400)" sh -c 'dmesg | tail -n 400'
    } > "$D/misc.txt"

    echo "done: $(ls "$D" | tr '\n' ' ')"
}

# ---------------------------------------------------------------- watch
# Poll audio-related state and emit only lines that changed, timestamped with uptime.
audio_state() {
    for c in $(cards); do
        amixer -c "$c" contents 2>/dev/null | awk -v c="$c" '
            /numid=/ {name=$0; sub(/.*name=/,"",name)}
            /: values=/ {v=$0; sub(/.*values=/,"",v); print "amixer" c " " name " = " v}'
        for s in /proc/asound/card$c/pcm*/sub*/hw_params; do
            [ -r "$s" ] || continue
            echo "$s = $(tr '\n' ' ' < "$s")"
        done
        for s in /proc/asound/card$c/pcm*/sub*/status; do
            [ -r "$s" ] || continue
            echo "$s = $(head -n 1 "$s")"
        done
    done
    for d in $(codec_sysfs_dirs); do
        [ -r "$d/reg_val" ] && echo "$d/reg_val = $(tr '\n' ' ' < "$d/reg_val")"
    done
    for s in /sys/class/switch/*/state; do echo "$s = $(cat "$s" 2>/dev/null)"; done
    for f in /sys/devices/platform/hm100/filter_path /sys/devices/platform/hm100/osr_bypass \
             /sys/class/backlight/backlight_pwm0/brightness /sys/class/power_supply/usb/online; do
        [ -r "$f" ] && echo "$f = $(cat "$f" 2>/dev/null)"
    done
}

watch_audio() {
    secs="${1:-60}"; ms="${2:-200}"
    L="$OUT/watch_$(date +%Y%m%d_%H%M%S).log"
    prev="$OUT/.w_prev"; cur="$OUT/.w_cur"
    audio_state > "$prev"
    { echo "# watch start uptime=$(now) interval=${ms}ms duration=${secs}s"; sed 's/^/= /' "$prev"; } > "$L"
    end=$(awk -v u="$(now)" -v s="$secs" 'BEGIN{print u+s}')
    echo "watching for ${secs}s -> $L  (operate the stock UI now)"
    while awk -v u="$(now)" -v e="$end" 'BEGIN{exit !(u<e)}'; do
        nap_ms "$ms"
        audio_state > "$cur"
        if ! cmp -s "$prev" "$cur"; then
            t=$(now)
            diff "$prev" "$cur" | grep -E '^[+-][^+-]' | sed "s/^/[$t] /" >> "$L"
            mv "$cur" "$prev"
        fi
    done
    rm -f "$prev" "$cur"
    echo "done: $(grep -c '^\[' "$L") change lines"
}

# ---------------------------------------------------------------- trace
trace_player() {
    secs="${1:-30}"
    pid=$(pidof hiby_player | awk '{print $1}')
    [ -n "$pid" ] || { echo "hiby_player not running"; exit 1; }
    command -v strace >/dev/null || { echo "strace not found on device"; exit 1; }
    L="$OUT/trace_$(date +%Y%m%d_%H%M%S).log"
    echo "tracing pid $pid for ${secs}s -> $L  (operate the stock UI now)"
    strace -f -tt -s 128 -p "$pid" \
        -e trace=open,openat,close,ioctl,write,read,mmap,execve,vfork,clone \
        -o "$L.raw" &
    sp=$!
    sleep "$secs"
    kill "$sp" 2>/dev/null; wait "$sp" 2>/dev/null
    # keep hardware-relevant lines; drop audio buffer write/read noise on regular files
    grep -E '/dev/|/sys/|/proc/asound|ioctl\(|execve|vfork|clone' "$L.raw" > "$L"
    echo "done: $(wc -l < "$L") filtered lines ($(wc -l < "$L.raw") raw in $L.raw)"
}

# ---------------------------------------------------------------- input
record_input() {
    secs="${1:-20}"
    L="$OUT/input_$(date +%Y%m%d_%H%M%S).log"
    echo "recording input for ${secs}s -> $L  (press keys / touch now)"
    getevent -lt > "$L" 2>&1 &
    gp=$!
    sleep "$secs"; kill "$gp" 2>/dev/null; wait "$gp" 2>/dev/null
    echo "done: $(wc -l < "$L") lines"
}

case "$1" in
    snapshot) snapshot "$2" ;;
    watch)    watch_audio "$2" "$3" ;;
    trace)    trace_player "$2" ;;
    input)    record_input "$2" ;;
    *) sed -n '2,12p' "$0"; exit 1 ;;
esac
