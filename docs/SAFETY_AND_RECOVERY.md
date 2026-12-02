# Safety and recovery

## Hearing
- The stock firmware has per-port warn/lock levels (headset 34/55, balance 28/43 on 0–100) [STATIC].
- **BaseOS itself does not enforce any volume limit.** The companion player,
  [hiby-shell](https://github.com/JokerCatz/hiby-shell), sets the volume of both wired jacks on the
  DAC, 0-100, and **does not stop you**: above the stock **warn** level (34 / 28) and above the stock
  **lock** level (55 / 43) it only shows a notice, without asking for confirmation, and never changes the
  number. Any other program or frontend gets no limit from BaseOS.
- During tests the rule is stricter ([CLAUDE.md](../CLAUDE.md), hard safety rule 2): never above the
  warn level, the user is asked first to unplug headphones or use a load/recorder, start at volume ≤ 10.
- 4.4 mm balanced can deliver ~480 mW. Never test with headphones on the head. Start at volume ≤ 10.
- Port changes must mute first; unplug must mute before re-routing (Q-005, Q-006).

## Device (brick) safety
Known-good recovery path **[VERIFIED]** on this unit (2026-09-21,
[measurements/0003](../measurements/0003-backlight-and-jacks.md)): powered off, hold **Volume Up +
Power** until the HIBY logo; the updater flashes `r3proii.upt` from the SD card's root. The same keys
can be hit by accident while forcing a stuck device off, so do not leave a package of that name on the
card. (The stock UI can also update from Settings.)
Details: hiby_os_crack `guides/INSTALLING_FIRMWARE.md`.

Preconditions before **any** flash:
1. A known-good `.upt` is on the host, and there is a way to give it to a device that does not start:
   a spare SD card holding it as `r3proii.upt`, **or** a card reader to put it on the card (the way
   chosen for the test unit on 2026-11-28, using the same card).
2. The recovery path above has been tried once successfully on this unit.
3. The image to flash was built with this repository's scripts, all of which pack it with
   `tools/build_image.sh` (run on its own, which leaves out the audio driver fix, or through
   `kernel/soc_aic/make_baseos.sh`, `kernel/soc_aic/loader/make_image.sh`,
   `kernel/soc_aic/make_fixed_image.sh`, `kernel/sound_card/make_trial_image.sh` or
   `kernel/sound_card/make_image.sh`), and differs from its base image only in documented files,
   checked by comparing the two root file systems.
   **Compare against the image the device runs,** and check its files' hashes against the device's.
   Its base is hiby-mods v1.5 (README): an image built from stock 1.4 instead, as the build example
   then said, differed in the stock player, its resources, the boot pictures and several system scripts
   (found by this comparison, 2026-12-01, before flashing).
4. Maintainer says yes in the current session.

Never: `flash_erase`, `nandwrite`, `bootmode.sh`, `/data/recovery_all`, writing `/dev/mtd*`.
`/dev/mtd5` holds boot mode (`ota:kernel` / `ota:kernel2`) and theme — corrupting it may prevent booting.

## Runtime safety during development
- Stopping the stock UI: `killall hiby_player.sh; killall hiby_player` (the .sh reboots otherwise).
- Audio may stay unusable until reboot after the stock player is killed mid-playback (open_hiby_player TODO).
- Test binaries run from SD. The image's rootfs does carry some of ours: `base/overlay/`, two indicator
  LED patterns ([LED.md](LED.md)) and the mended `soc_aic.ko` (README, "The audio driver").

## Rebooting when reboot does not work

`adb reboot`, `/sbin/reboot`, `reboot -f` and a direct `reboot(RB_AUTOBOOT)` syscall from a compiled
binary were **all** ignored on this device in one session: each returned, and `/proc/uptime` kept
counting. Do not assume a reboot happened - check the uptime.

What does work is the watchdog, which is real hardware and has no opinion:

```c
int fd = open("/dev/watchdog", O_WRONLY);
int t = 3; ioctl(fd, WDIOC_SETTIMEOUT, &t);
for (;;) pause();          /* hold the fd open, stop feeding it */
```

`sync` first, hold the descriptor open (a driver built without NOWAYOUT would stop the timer on close),
and the board resets in about the timeout. It came back with ADB in under 30 s and the exFAT card
mounted clean. This is the way out of a wedged kernel, and it is the only one that has worked here.

**With the power button** (the maintainer's account, 2026-12-01; not measured here): a long press
turns the machine off. Wait about 8 seconds before pressing again to start it. It needs no computer.
Whether it also works with a wedged kernel is not recorded.

**`rmmod lcd_st7701_sbtc033001` panics the kernel.** The panel driver is the second module here that
cannot be removed: unloading it takes the machine down and it reboots. That reboot does at least bring
the display back, which is the only reason anyone would reach for it - see measurements/0027 for the
supported way to keep the panel alive across a suspend, which is to power it down before suspending.

**`rmmod cywdhd` is a one-way trip.** The Wi-Fi/BT driver unloads, but it cannot be reinserted - the
next `insmod` fails `File exists` and leaves a kernel trace - and afterwards reading
`/sys/kernel/debug/gpio` oopses in `gpiolib_seq_show`, because the GPIO labels it prints belong to the
module that is gone. Wi-Fi is then unavailable until a reboot, and reboot is the problem above. Do not
unload it to "save power": measurement 0023 shows the interface's admin state already controls the
chip's power line.
