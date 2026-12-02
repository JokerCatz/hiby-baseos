# 0003 — Bring-up gate: display, touch, keys, backlight, jacks

- Date: 2026-09-21
- Device: R3 Pro II, hiby-mods v1.5, stock UI stopped, hiby-shell running
- Session: M1 (partial), M8 (partial)
- Operator: maintainer (plugged the jack), agent: Claude Code
- Raw data: read directly over ADB, values inline below

## Backlight [VERIFIED]

`/sys/class/backlight/backlight_pwm0`, `max_brightness = 101`.

Swept 0, 1, 5, 10, 20, 40, 60, 80, 100, 101. `brightness` and `actual_brightness` both read back exactly
the value written, at every step. Out-of-range writes are rejected by the driver (`200` and `-1` both fail
and leave the previous value), so a frontend cannot drive it out of spec by accident.

## Jack detection [VERIFIED for 3.5 mm]

| State | `switch/headset` | `switch/balance` | ALSA `Output Port Switch` (numid=9) |
|---|---|---|---|
| Nothing plugged | 0 | 0 | 0 |
| 3.5 mm inserted | **1** | 0 | **0 — unchanged** |

Two conclusions:

1. `/sys/class/switch/headset/state` is the 3.5 mm detect; `balance` is presumably the 4.4 mm detect
   (unverified, no cable yet — see docs/TODO-HARDWARE.md H-1).
2. **The kernel does not route on insertion.** `Output Port Switch` stayed 0 with a headphone plugged in,
   so output routing is entirely user space's job — the stock player does it, and any frontend must do it
   too. This is the first thing `hibyctl audio port` has to own.

Insertion latency was not captured: see the note below.

## Bring-up gate — all six hwtest pages pass [VERIFIED]

Run from `hiby-shell`'s Hardware test app on the panel, with the stock UI stopped.

| Page | Result | Evidence |
|---|---|---|
| System info | pass | values match measurements/0001 |
| Panel / colors | pass | black/white/R/G/B/grid sweep, judged by eye — no dead pixels, no cast, grid square |
| Touch | pass | dots follow the finger after the coordinate fix below |
| Keys | pass | full mapping in measurements/0002 |
| Backlight | pass | `set 79 reads 79`, plus the automated sweep above |
| Power / jacks | pass | `headset=0 balance=0 changes=4 batt=100%` — every 3.5 mm insert/remove counted live |

Raw report: `measurements/results/0003-hwtest-report.txt`.

This is the bring-up gate: with these six green, the UI layer has no unknowns left and
frontend work can proceed without the device in hand. Audio is the only large block still untouched, and
it has its own precondition (per-port volume caps, H-4).

## Three bugs this session found, all in our own code

1. **The panel never scans out unless the fbdev driver is poked.** Writing the mapped framebuffer is not
   enough on `jzfb`: backlight on, correct pixels in memory, screen black. Fixed with LVGL's force-refresh
   (`FBIOPUT_VSCREENINFO` per flush); the stock boot logo tool uses `FBIOBLANK` + `FBIOPAN_DISPLAY`.
2. **Blocking evdev fds make every device but one go silent** — see measurements/0002.
3. **Touch dots landed far from the finger** because the drawing code mixed screen coordinates with
   parent-relative ones (`lv_obj_get_x()` instead of `lv_obj_get_content_coords()`). Worth naming because
   it presented exactly like a miscalibrated digitiser, and the digitiser was fine.

None of the three was a hardware fault. On a device this undocumented the first instinct is to blame the
hardware; all three times the evidence (interrupt counters, `/proc`, the driver's own init script) said
the hardware was doing its job.

## Q-005 status

Half closed. 3.5 mm as above; 4.4 mm and line-out still open (H-1, H-2).

## Note for the next person

Background shell loops started over ADB do not survive on this device, with or without `nohup` — two
attempts at a polling watcher were gone within seconds, and the second one took its latency measurement
with it. A compiled binary started with `nohup` (`hiby-shell --keylog`) stays up for as long as you like.
For anything that must observe a transition, use a binary; for a state, just read the node after the
hardware has been put in that position and left there.

## Recovery path verified [VERIFIED] — 2026-09-21

The failsafe updater was exercised on this unit before flashing anything of our own: powered off, held
**Volume Up + Power** until the HIBY logo, and the updater reflashed `r3proii.upt` (hiby-mods v1.5, the
same version already installed) and rebooted normally.

This matters more than the flash itself. The two documented ways a repacked image fails — a wrong md5 in
the chunk manifests, and wrong file permissions in the rootfs — both leave a device that cannot reach the
stock UI, so the in-UI update path is gone and this is the only way back. It is now a tested path on this
hardware rather than a community claim.

Note for afterwards: the device came back in USB mass storage mode with no ADB, because `T90adb` starts
with `T` and `rcS` only runs `S??*`. That is expected until `baselaunch` is installed, which starts ADB
itself.

## Boot ordering: the SD card is not there when the launcher starts [VERIFIED] — 2026-09-21

First boot of the BaseOS image went to rescue and ran the stock player. The launcher's own log, recovered
from the ubifs directory hidden under the mount point, gives the timing:

```
3.83  baselaunch start, contract 0
3.90  adb requested
9.01  RESCUE: no valid frontend (wanted 'none')
9.05  falling back to the stock player
```

`S92_03_start_music_player` runs the launcher at **~3.8 s uptime**, and `/usr/data/mnt/sd_0` is still not
mounted more than five seconds later. `sys_server` (S50) mounts the card asynchronously and finishes
after that. Anything that reads the SD card at boot has to wait for the mount, not for a directory, and
has to allow far more than a few seconds.

Two consequences, both fixed:

- Writing to `/usr/data/mnt/sd_0/...` before the mount silently creates the files on the **ubifs under
  the mount point**, where they vanish the moment the card appears and where they wear internal flash.
  This is how the first boot's log was almost lost. Log to tmpfs and mirror to the card once it is up.
- The failure was graceful, which is the point: no reboot loop, ADB up, stock player running, and the
  evidence needed to fix it was on the device.
