#!/usr/bin/env bash
# Host-side wrapper: push probe.sh to the R3 Pro II over ADB, run it, pull results.
#
#   ./hprobe.sh check                    verify adb + device identity
#   ./hprobe.sh snapshot <label>         e.g. baseline, out_balance, gain_high, bt_ldac
#   ./hprobe.sh watch <secs> [ms]        log audio-state changes while you operate the stock UI
#   ./hprobe.sh trace <secs>             strace hiby_player while you operate the stock UI
#   ./hprobe.sh input <secs>             record key/touch events
#   ./hprobe.sh diff <labelA> <labelB>   compare two pulled snapshots locally
#   ./hprobe.sh pull                     pull everything from device
#
# Results land in <repo>/measurements/results/ on the host.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PROBE_LOCAL="$HERE/../device/probe.sh"
PROBE_REMOTE="/usr/data/mnt/sd_0/hiby_probe/probe.sh"
REMOTE_OUT="/usr/data/mnt/sd_0/hiby_probe"
RESULTS="${RESULTS:-$HERE/../../../measurements/results}"
ADB="${ADB:-adb}"

die() { echo "error: $*" >&2; exit 1; }

check() {
    command -v "$ADB" >/dev/null || die "adb not found in PATH"
    "$ADB" get-state >/dev/null 2>&1 || die "no device. ADB must be running on it (on stock 1.4, tapping About 10x does not start it: measurements/0001)"
    arch=$("$ADB" shell uname -m | tr -d '\r')
    [[ "$arch" == mips* ]] || die "unexpected arch '$arch' (expected mips)"
    "$ADB" shell 'test -e /usr/bin/hiby_player' || die "this does not look like HiBy OS"
    "$ADB" shell 'test -d /usr/data/mnt/sd_0' || echo "warning: no SD card mounted; results go to /tmp on device (lost on reboot)"
    echo "ok: $("$ADB" shell 'uname -r; cat /proc/asound/cards | head -n 2' | tr -d '\r' | tr '\n' ' ')"
}

push() {
    "$ADB" shell "mkdir -p $REMOTE_OUT" >/dev/null
    "$ADB" push -q "$PROBE_LOCAL" "$PROBE_REMOTE" >/dev/null
}

pull() {
    mkdir -p "$RESULTS"
    "$ADB" pull "$REMOTE_OUT/." "$RESULTS/" >/dev/null
    echo "pulled -> $RESULTS"
}

remote() { push; "$ADB" shell "sh $PROBE_REMOTE $*" | tr -d '\r'; pull; }

cmd="${1:-}"; shift || true
case "$cmd" in
    check)    check ;;
    snapshot) [[ $# -ge 1 ]] || die "label required"; check >/dev/null; remote snapshot "$1" ;;
    watch)    check >/dev/null; remote watch "${1:-60}" "${2:-200}" ;;
    trace)    check >/dev/null; remote trace "${1:-30}" ;;
    input)    check >/dev/null; remote input "${1:-20}" ;;
    pull)     pull ;;
    diff)
        [[ $# -eq 2 ]] || die "usage: diff <labelA> <labelB>"
        a="$RESULTS/$1"; b="$RESULTS/$2"
        [[ -d "$a" && -d "$b" ]] || die "missing $a or $b (run pull?)"
        # ignore volatile lines (uptime, pids, timestamps, dmesg)
        for f in alsa.txt audio_hw.txt display_input.txt power.txt usb.txt bluetooth_net.txt; do
            out=$(diff -u \
                <(grep -vE 'uptime|^\$ |dmesg|trigger_time|tstamp|hw_ptr|appl_ptr|avail' "$a/$f" 2>/dev/null) \
                <(grep -vE 'uptime|^\$ |dmesg|trigger_time|tstamp|hw_ptr|appl_ptr|avail' "$b/$f" 2>/dev/null) || true)
            if [[ -n "$out" ]]; then echo "======== $f"; echo "$out" | tail -n +3; fi
        done
        ;;
    *) sed -n '2,12p' "$0"; exit 1 ;;
esac
