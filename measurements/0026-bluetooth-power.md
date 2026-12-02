# 0026 — the Bluetooth chip is on from boot, and what it takes to turn it off

- Date: 2026-09-21
- Device: R3 Pro II, BCM4343A1 (BT side), combo package shared with Wi-Fi
- Why: measurement 0023 noticed `bt_reg_on` high at boot with `hci0` down and filed it as Q-050. This
  answers it. Battery life is the project's first principle, so a radio powered for the whole life
  of every charge is worth investigating.
- Agent: Claude Code.

> **Corrected by 0028.** The heading below and the conclusion "stock never powers the BT chip down" are
> wrong as stated. Stock *does* power it down - in `/usr/bin/bt_suspend`, at standby, with the same
> `rfkill0` write used here. What this note measured is still true: the stock UI's Bluetooth toggle and
> the vendor's `bt_done` both leave the chip enabled. The difference is when, not whether.

## The finding

`bt_reg_on` (PF03 on the aw95016 expander, handed to the driver as `gpio_bt_reg_on`) is **high from
boot and stays high** through every "off" the stock system has:

| | `bt_reg_on` |
|---|---|
| fresh boot, adapter never used | **hi** |
| `hciconfig hci0 down` | hi |
| `bt-adapter --set Powered Off` (what `/usr/bin/bt_init` itself ends with) | hi |
| the vendor's own `/usr/bin/bt_done` | hi |
| `echo 0 > /sys/class/rfkill/rfkill0/state` | **lo** |

So stock powers the *adapter* off and leaves the *chip* on. `bt_done` kills `bt-agent` and
`brcm_patchram_plus` and touches nothing else.

This is the opposite of the Wi-Fi side, where `ifconfig wlan0 down` drops `wlan_reg_on` by itself
(0023). Same package, two different stories.

## Turning it off is easy; turning it back on is the work

Dropping the rfkill switch powers the chip down, and **the firmware patch goes with it**. On the way
back, `hci0` never appears and `hciconfig hci0 up` fails with `Connection timed out (145)`: the chip is
alive and blank. What brings it back is re-running the firmware loader:

```
echo 1 > /sys/class/rfkill/rfkill0/state
brcm_patchram_plus --enable_hci --baudrate 3000000 --no2bytes \
    --patchram /lib/firmware/bt_bcm/<the same .hcd bt_init picks> /dev/ttyS0 \
    --tosleep=50000 --use_baudrate_for_download --enable_lpm --bd_addr <from /usr/data/bt_macaddr.txt>
# wait for /sys/class/bluetooth/hci0, then: hciconfig hci0 up, then bt-agent
```

**Not `/usr/bin/bt_init`.** Re-running the vendor script leaks a `dbus-daemon` every single time -
measured at 3 → 4 → 5 over three cycles - because it starts one unconditionally after deleting the pid
file. Worse, the leaked ones are load-bearing: killing the three extras took the system bus down with
them (`Couldn't connect to DBus system bus: Connection refused`) and the machine needed a reboot. The
minimal sequence above leaves `dbus`, `bluetoothd` and `bluealsa` alone, and the count stays at 2
across any number of cycles.

## Verified, three times, through the player's own code

`hiby-shell --bttest` now drives the whole thing:

| | |
|---|---|
| chip off | `bt_reg_on=lo`, `hci0` gone from `/sys`, no `brcm_patchram_plus` |
| chip on | `bt_reg_on=hi`, `hci0` UP, firmware reloaded in ~1 s |
| scan after a cycle | **6, 7 and 8 devices** found on three runs, names resolved |
| `dbus-daemon` count | 2 before, 2 after, every time |
| turning it on when already on | no second loader started, no error |

The last row is not free: starting a second `brcm_patchram_plus` on a live UART breaks the one that was
working, which is exactly how the first attempt failed. `hci0` existing is the test for "already up",
because it only exists once the loader has the UART.

## What this is worth

**Unknown, and unmeasurable on this device.** 0023 settled that: there is no usable current sensor, and
the thing is on USB power whenever ADB is attached, which is whenever anyone can watch. A BCM4343A1
idling with LPM enabled is a milliamp or two in the datasheet's world; over a day of standby that is
real but small, and this note is not going to pretend to a number it cannot produce.

What can be said without a number: **"off" now means the same thing for Bluetooth as it does for Wi-Fi**
- the chip's enable line is low - and it costs about a second to come back.

## Conclusions

- Q-050 answered: stock never powers the BT chip down; the platform rfkill switch does.
- The player's Bluetooth toggle now does it, and the round trip is verified three times over.
- The magnitude of the saving remains unmeasurable here. Do not plan around a number for it.

## Surprises / new questions

- ~~**Q-056** A2DP to a real speaker after a chip power cycle is **not verified**~~ - **answered
  2026-09-21** with a pair of iQOO TWS 1 earbuds: power on, scan, pair, connect and A2DP playback all
  work across a chip power cycle and across reboots, including the automatic reconnection BlueZ does
  at boot. What did not work was the system's own ALSA definition for BlueALSA; see
  measurements/0031.
- **Q-057** If the player exits with Bluetooth off, the chip stays off until something turns it on or
  the device reboots (`bt_init` runs at boot). That is correct behaviour and worth knowing about.
