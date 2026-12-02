#!/bin/sh
# Replaced by BaseOS. The stock version ran /usr/bin/hiby_player and then `reboot` unconditionally,
# which turns any crash into a boot loop.
#
# ADB is started here, before baselaunch, on purpose: this file is the one thing the stock init is
# guaranteed to run. If baselaunch is missing, unreadable or has a syntax error, the device still comes
# up reachable over USB and can be fixed without flashing. Do not move this below the exec.
[ -f /usr/data/disableadb ] || {
    [ -x /etc/init.d/T90adb ] && /etc/init.d/T90adb start >/dev/null 2>&1
}

[ -x /usr/bin/baselaunch ] && exec /usr/bin/baselaunch

# Last resort: baselaunch is gone. Run the stock player rather than leaving a black screen.
echo "baselaunch missing, running the stock player" >&2
exec /usr/bin/hiby_player
