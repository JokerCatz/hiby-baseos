# 0028 — what the stock player actually does, as a control for 0023, 0026 and 0027

- Date: 2026-09-21
- Device: R3 Pro II
- Why: the obvious question after three measurements about power - *does the stock
  app do these things too?* Without that, "we turn the radio off" is a claim with nothing to compare it
  against, and worse, it risks reinventing something the vendor already solved.
- Agent: Claude Code.

## The short answer: yes to suspend, half yes to Bluetooth, and we match it on Wi-Fi

| | stock | hiby-shell |
|---|---|---|
| Wi-Fi off | `wifi_off.sh`: kill `udhcpc`/`wpa_supplicant`, `ifconfig wlan0 down` | the same, in `wifi.c` |
| Wi-Fi off, deeper | `wifi_down.sh` also does `rfkill block wifi` | not done, **and measured to add nothing** |
| Bluetooth "off" in the UI | adapter only; the chip stays enabled | the chip's enable line goes low (0026) |
| Bluetooth at standby | `bt_suspend`: **`echo 0 > /sys/class/rfkill/rfkill0/state`** | our toggle does the same chip step |
| Bluetooth back on | `bt_resume`: rfkill 1, firmware, `hciconfig hci0 up` | the same recipe, arrived at independently |
| suspend to RAM | **yes** - `echo mem > /sys/power/state` lives in the player binary | not yet; `--suspendtest` only |
| RTC alarm before suspending | no | armed in `--suspendtest`, as a safety net |
| power key as a wake source | `md-gpio-keys/power/wakeup` = **`enabled`** | untouched |

## Stock suspends, and that settles most of Q-058

`strings /usr/bin/hiby_player` contains, literally:

```
echo mem > /sys/power/state
```

alongside `standby`, `sleep_time`, `the standby time has reached` and a pile of `test_standby_*` dialog
identifiers - so the stock player has a **user-configurable standby timer that suspends the machine**,
and it is the thing people use every day on this hardware.

It arms no RTC alarm before doing it (no `wakealarm` string anywhere in the binary). Meanwhile
`/sys/devices/platform/md-gpio-keys/power/wakeup` reads `enabled` right now, on this boot, untouched by
us.

A shipped player that suspends with no timer to wake it, on a device whose power key is armed as a
wakeup source, only makes sense one way. **The power key wakes it.** That is not the same as having
pressed it - 0027 still wants that press - but it moves suspend from "unknown, possibly bricking" to
"the vendor ships it and the wake source is enabled in `/sys` as we speak".

## A correction to 0026

0026 concluded "stock never powers the BT chip down". **That is wrong as stated**, and this is the
control that shows it. Stock has `/usr/bin/bt_suspend`:

```sh
hciconfig hci0 down
killall bluetoothd
killall brcm_patchram_plus
echo 0 > /sys/class/rfkill/rfkill0/state     # bluetooth power off
sleep 1     # if invoke this script in c with system(), must sleep for a while!!!!!
killall bluealsa
killall dbus-daemon
```

So the vendor does know the chip can be powered down, and does do it - **at standby, not at the
Bluetooth toggle**. What 0026 measured is still true: turning Bluetooth off in the stock UI, and
`bt_done`, leave the chip enabled. The difference is when, not whether.

`bt_resume` is the way back, and it is the same sequence `bt.c` now performs: rfkill to 1, pick the
firmware by the chip-vendor byte, run `brcm_patchram_plus` with the stored BD address, wait, then
`hciconfig hci0 up`. Two independent derivations landing on the same steps is the best evidence
available that the steps are right.

**One difference, and it is deliberate.** `bt_suspend` also kills `dbus-daemon`, `bluetoothd` and
`bluealsa`, and `bt_resume` starts dbus again - which is fine when the machine is about to stop
entirely, and wrong for a toggle someone might press twice in a minute. That teardown is exactly what
made re-running `bt_init` leak a `dbus-daemon` per call (0026). Ours leaves the three daemons alone and
the count stays flat.

## Wi-Fi: we already match the deepest thing stock does

`wifi_down.sh` ends with `rfkill block wifi`, which looks like it should do for Wi-Fi what
`rfkill0` does for Bluetooth. Measured, it does not:

```
wlan0 down (= stock wifi_off.sh)     wlan_reg_on = lo
plus rfkill block wifi               wlan_reg_on = lo
```

The line is already low once the interface is down (0023), so the block is redundant on this board.
Nothing to copy.

## Idle cost, ours

Three minutes of our player sitting on the home screen, screen on, nothing playing:

```
RSS      1124 kB, unchanged across every sample
CPU      26 -> 29 ticks over 150 s  = 30 ms  = 0.02 % of one core
```

**There is no equivalent number for stock**, and that is worth saying rather than leaving a gap: the
stock player no longer runs on this device for more than about a minute. It exits complaining about the
mixer and the USB gadget, both of which BaseOS has taken over (`Invalid mixer control`,
`mass_storage.0: File exists`). A side-by-side idle figure would need the stock firmware back, which is
not worth a flash.

## Conclusions

- Stock suspends to RAM on a standby timer. Suspend is a supported, shipped behaviour on this hardware,
  not an experiment.
- Stock powers the BT chip down at standby via `bt_suspend`; 0026's wording is corrected here.
- Our Bluetooth toggle does the chip step that stock only does at standby, and skips the daemon
  teardown that makes stock's version unsuitable for a toggle.
- Our Wi-Fi off already equals stock's deepest Wi-Fi off, measurably.

## Surprises / new questions

- **Q-058 is closed.** The key was pressed: 7 s into a 30 s alarm, so the key wakes it
  (0027). The inference in this note - that a shipped player which suspends with no alarm armed must
  rely on the key - was right.
- **Q-061** Stock's standby timer is the model to copy for suspend: a timeout, not a key press, with
  the key as the way back. Worth reading `pull_down_menu_tv_sleep_time` out of its settings before
  choosing our own default.
- **Q-062** `bt_suspend` kills `dbus-daemon`. If we ever suspend, we have to decide whether to follow -
  it is right before a suspend and wrong otherwise.
- **Q-063** The stock player will not run under BaseOS for more than a minute. Fine for now, but it
  means "compare against stock at runtime" is not a tool we have; only its scripts and strings are.
