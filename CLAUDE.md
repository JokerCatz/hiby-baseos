# Instructions for AI agents (and humans) in this repo

You are helping build **HiBy BaseOS**: a frontend-less base system for HiBy OS players (R3 Pro II first).
Read [README.md](README.md) and [docs/ROADMAP.md](docs/ROADMAP.md) before doing anything.

## While developing: screen off, cyan-green light on

This is a firm rule of the project, not a preference to work around. The device sits on a desk; a panel
lighting up by itself is the thing that makes a development session intrusive, and the backlight is also
the largest single draw on the board.

So: leave the screen off, and put the indicator LED on cyan-green (pattern 3) while you are working on
the device. It is a work light - it says "the agent has the device", and it is visible from across a
room without waking anything.

```sh
adb shell 'echo 3 > /sys/class/leds/sgm31324-leds/led_pattern'
adb shell 'echo 0 > /sys/class/backlight/backlight_pwm0/brightness'
```

Put it back when you hand the device over: only `led_pattern` matters (docs/LED.md), and while a
frontend runs, baselaunch's charge monitor drives it. It writes only when the pattern it wants changes
from the one it wrote last, so write back the one for the present state yourself (the word in
`/run/baseos-charge`; the table in docs/LED.md, "What BaseOS shows").

A launcher that follows charging (docs/FRONTEND_CONTRACT.md, "Charging") sets the LED itself, every
time the charging state changes. For a work light that stays, stop the whole launcher for the while
(`kill -STOP` on every `baselaunch` process, then `kill -CONT`). Only `led_pattern` changes what the LED
shows; `trigger` and `brightness` do not.

To see what was drawn without turning the panel on, pull `/dev/fb0` and convert it - see
hiby-shell/docs/DEVELOPING.md. The screen being off does not stop you checking the UI.

## Talk to the maintainer in Traditional Chinese (zh-TW). Write repo docs and code comments in English.

## Hard safety rules — never break these

1. **No flashing** of any `.upt` or partition without the maintainer's explicit "yes" in the current session,
   and only after [docs/SAFETY_AND_RECOVERY.md](docs/SAFETY_AND_RECOVERY.md) preconditions are met.
2. **Hearing safety:** never set output volume above the stock warn level
   (headset 34 / balance 28 on the 0–100 scale; see STOCK_FIRMWARE.md) during tests.
   Before any audio test, ask the maintainer to unplug headphones or use a load/recorder, and start at volume ≤ 10.
3. **Read before write:** the probe tool is read-only. Any command that writes to `/sys`, `/proc`, `/dev`,
   codec registers (`write_reg_val`), `amixer cset`, `/dev/mtd*`, `nandwrite`, `flash_erase`, or `bootmode.sh`
   needs the maintainer's approval first. State exactly what it writes and how to undo it.
4. **Never** run `flash_erase`, `nandwrite`, `bootmode.sh`, `recovery_all.sh`, or write `/data/recovery_all`.
4b. **Set `Output Port Switch` to a non-zero route before opening `hw:0,0`.** At its power-on value of
   0 the open reboots the device - three times before we found out (measurements/0007, 0008, 0009).
   With it at 4, the same command completes. Until the eight values are mapped to physical outputs
   (Q-021), open it only with digital silence and with the jacks empty.
   **Volume** (changed with the maintainer's yes, 2026-12-01): the DAC's `Left/Right Playback Volume`
   works (measurements/0044; it cannot be read back; 0 is full scale, 255 silent). The main volume on the
   3.5 mm and 4.4 mm jacks is the DAC's: **before any sample that is not silence goes out, the DAC volume
   for it must have been written successfully, and if the write fails nothing is played.** Bluetooth, a
   USB DAC and S/PDIF (route 4: it does not pass the DAC) have their own volume paths; where a path has no
   attenuator of its own, scale the samples. The register acts on both jacks (heard on the device, 2026-12-02:
   on the 4.4 mm jack 0 is silent and 10, 20 and 28 differ clearly; measurements/0044 for the 3.5 mm one).
   hiby-shell now writes the DAC volume this way and no longer scales the jacks' samples. A program that
   still scales the main volume in software must keep doing so until it writes the DAC volume this way:
   **never take one attenuation away without the other in place.**
5. **Don't kill `hiby_player` alone** — `/usr/bin/hiby_player.sh` reboots when it exits.
   Use `killall hiby_player.sh; killall hiby_player` and warn the maintainer that audio may need a reboot to recover.
6. Keep ADB reachable. Never create `/usr/data/disableadb`. Never stop adbd.
7. Put test binaries and logs on the SD card (`/usr/data/mnt/sd_0/`), not internal flash.
8. Do not commit HiBy proprietary files (binaries, `.upt`, extracted rootfs, `ot_devices.json` copies) to git.
   Summaries of facts and numbers are fine. **The one exception is the built image** (changed 2026-12-03 at
   the maintainer's decision, the maintainer bearing the risk): the `.upt` that `make_baseos.sh` builds may be
   attached to a GitHub **release** (never committed), only together with `docs/IMAGE_NOTICE.md` and the
   checksum, and only the image the maintainer names. It contains HiBy's firmware, which stays HiBy's; if HiBy
   or a rights holder objects, take the asset down at once. Nothing else of HiBy's (stock `.upt`, extracted
   files, dumps) is ever published. `stock/` and `measurements/results/` raw dumps are git-ignored.

## Device facts you will need

- Arch: MIPS32r2 little-endian (mipsel), glibc 2.22, Linux 4.4.94, BusyBox. No GPU. Screen 480×720 (portrait panel).
- **Getting ADB is not what the guides say.** On **stock 1.4 (Jan 2026) the About x10 tap does nothing
  useful**: the "developer mode on" toast appears and no adbd ever starts. Verified 2026-09-20 by
  watching the USB bus in storage, DAC and unplugged states — the ADB gadget (`18d1:d002`, interface
  `ff/42/01`) never appears — and by reading the rootfs afterwards. Every community guide, including
  hiby_os_crack's ACCESSING_ADB.md, says the tap is enough; on this firmware it is not.
  A working ADB needs firmware that provides it: **hiby-mods v1.3+ makes the About x10 tap actually
  start adbd**, which is why this unit runs hiby-mods v1.5.
  Do not send the maintainer off to tap the About screen again as a first move — check the USB bus for
  `18d1:d002` and check which firmware is running (`/usr/resource/config.json`).
- SD card mount: `/usr/data/mnt/sd_0` (a.k.a. `/data/mnt/sd_0`).
- On-device tools available: `strace`, `getevent`, `fbset`, `amixer`, `aplay`, `i2cdump`, `devmem`, `bluetoothctl`, `bluealsa-cli`.

## This environment will waste your time in specific ways

Everything here was paid for once already (2026-09-20/21 bring-up, measurements 0001-0003). Read it
before you debug anything, and add to it when the device surprises you.

### The device lies about hardware faults. Suspect your own code first.

Three symptoms during bring-up looked exactly like broken hardware. All three were our code:

| Symptom | Actual cause |
|---|---|
| Panel black, backlight on, correct pixels in the framebuffer | `jzfb` does not scan out until the driver is poked |
| Power and prev keys dead, while `/proc/interrupts` counted their GPIO interrupts | our reader used blocking fds and deadlocked in `read()` |
| Touch badly offset, like an uncalibrated digitiser | screen coordinates mixed with parent-relative ones |

Before concluding "the hardware is broken" or "the driver is broken", find a counter-signal that isolates
the layer: interrupt counters, a control device that must respond, the stock tool doing the same job.
`/proc/interrupts` and `strace` on a stock binary answered two of the three above in one shot.

### Display

- **The panel only scans out when the fbdev driver is poked.** Writing mapped memory is not enough. The
  stock boot logo tool does `FBIOBLANK` + `FBIOPAN_DISPLAY`; LVGL's force-refresh (`FBIOPUT_VSCREENINFO`
  per flush) is equivalent. Without it: backlight on, right pixels in `/dev/fb0`, black screen.
- `fbset -i` prints nothing here. Read `/sys/class/graphics/fb0/*` instead.
- `/dev/fb0` is one page (691200 bytes) to `read`/`write`, but `mmap` maps both pages (1382400).
- 480x720, RGB565, stride 960, `virtual_size 480,1440`, `rotate 0`, driver `jzfb`.

### Input

- **Open evdev nodes `O_NONBLOCK` when polling more than one.** With a blocking fd the usual
  "drain until short read" loop blocks inside `read()` after the first burst and never returns to
  `poll()`; every other device then looks dead forever.
- Keys are spread across nodes: two GPIO keys on `event0`, four ADC keys on `event2`, touch on `event1`,
  headset remote on `event3`. Reading only the node that carries volume loses half the buttons.
- `getevent` ignores its arguments (`-p`, `-h`, `-c`) and never exits, so it is useless in a script.
  Use `hiby-shell --keylog <file>`.

### Filesystems and storage

- `/` is **read-only squashfs**. Only `/usr/data` (ubifs) and the SD card are writable. Nothing in the
  stock boot path sources a script from a writable location, so on a stock-based image **there is no way
  to run code at boot without rebuilding and flashing the image**. The BaseOS image is different: its
  `baselaunch` runs the frontend, and a `_r3proii/baselaunch` if there is one, from the SD card.
- The SD card is mounted `delayed_meta`: a growing file's size stays 0 until the writer closes it.
  `ls -l` and `adb pull` will both lie to you. `sync` on the device before reading from the host.
- `cat`/`dd` into a file buffer through stdio, so a capture you kill with `kill -9` can be empty even
  though the data arrived. Write and flush per record, or use `dd bs=<record size>`.

### Processes

- **Background shell loops started over ADB do not survive**, with or without `nohup`. Two polling
  watchers died within seconds and took their measurements with them. A compiled binary started with
  `nohup` stays up indefinitely. If you need to observe something over time, write a small tool; if you
  only need a state, ask the maintainer to leave the hardware in that state and read the node.
- `/usr/bin/hiby_player.sh` runs `reboot` when the player exits. Always `killall hiby_player.sh` first.
- `T90adb` starts with `T`, and `rcS` only globs `S??*`, so **ADB does not come back after a reboot** on
  the stock or modded image. It has to be re-enabled by hand (About x10) until `baselaunch` is installed.
- ADB and USB mass storage are mutually exclusive by design: `adbon` stops mass storage, `adboff`
  restarts it. Anything that switches USB modes has to go through that pair.

### Hardware nodes worth knowing

- Battery: `/sys/class/power_supply/battery`. **`axp_battery` is a decoy** - it reports 0% and 0 V.
- Codec registers are **not readable**: `reg_val`, `write_reg_val`, `write_lr_flag` are all write-only.
  Read back over i2c (`i2cdump`/`i2cget`, bus 3, address 0x30) instead.
- No `/proc/asound` on this kernel. Enumerate cards from `/dev/snd/controlC*`, use `amixer -c 0`.
- Jack detect is `/sys/class/switch/{headset,balance}/state`. The kernel **does not route on insertion** -
  `Output Port Switch` stays where it was, so output routing is entirely user space's job.

## Workflow

1. Pick the next unchecked item in [docs/ROADMAP.md](docs/ROADMAP.md).
2. If it depends on an open question, check [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md). Answer questions by measurement.
3. Measure with `tools/probe/host/hprobe.sh` (see [docs/MEASUREMENT_PLAN.md](docs/MEASUREMENT_PLAN.md)).
4. Record every measurement session in `measurements/` using [measurements/TEMPLATE.md](measurements/TEMPLATE.md).
   Raw dumps go in `measurements/results/` (ignored); the summary `.md` is committed.
5. Update docs: change tags from **[STATIC]/[INFERRED]** to **[VERIFIED]** with a link to the measurement file,
   or record the contradiction. Close the Q-xxx with the answer.
6. Keep changes small; one topic per commit. Commit messages: `area: what` (e.g. `docs: verify output port modes`).

## Documentation conventions

- Every hardware claim carries a tag: **[VERIFIED]**, **[STATIC]**, or **[INFERRED]**.
- Paths are absolute device paths in backticks.
- When something is unknown, add a Q-xxx instead of guessing.
- Prefer tables for mappings (control → values → effect).

## Related code to read before writing new code

See [docs/PRIOR_ART.md](docs/PRIOR_ART.md). Reuse (with license compliance) rather than rewrite:
Compás Player and open_hiby_player (C + LVGL, GPL-3.0), Rockbox HiBy port (ALSA code, GPL-2.0+), hiby_os_crack (firmware tools).
