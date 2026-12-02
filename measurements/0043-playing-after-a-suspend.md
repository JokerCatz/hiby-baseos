# 0043 — playing after a suspend hangs the device

- Date: 2026-12-01
- Device: R3 Pro II, this BaseOS image (mended `soc_aic.ko`), hiby-shell `7ac7fc1`, jacks empty
- Operator: maintainer; agent: Claude Code
- Raw data: `measurements/results/suspend-play-reboot-2026-12-01/` (git-ignored)

## Reproduced

Play, pause (the PCM closed), Sleep now, wake, play: the player never returned from
`SNDRV_PCM_IOCTL_PREPARE`, the last kernel line was `cs43198_dai_prepare pcm`, and the device rebooted by
itself. Traced with `strace` and `/proc/kmsg` written to the card and synced every second. **[VERIFIED]**,
one traced run (the maintainer had seen it once before).

Sleep and wake without playing: the kernel reports every device resumed (238 ms). ADB did not come back
within 10 minutes with the cable left in; it did after the cable was plugged in again. (0027 saw it
come back by itself after minutes.)

## Why

The first route written after a boot (`Output Port Switch` 4) loads the HBC3000 (`hbc3000_program_ram`,
`hbc3000_enabled`). After the resume the same write loaded nothing. **[VERIFIED]** That HiBy's driver
skips it because the route has not changed is **[INFERRED]** from the GPL rewrite, whose route handler
returns at once for the current route; 263 compared cases show the two the same there
([../kernel/sound_card](../kernel/sound_card/README.md)).

## Predicted, then tried

After a resume and before playing, route 2 then 4 were written by hand (approved). Expected: the chip is
loaded again, and playing works. Both happened: loaded at 2, and again at 4, where the first try read id
`0xffffffff` and the driver's retry a second later succeeded; playing then worked. **[VERIFIED]**, once,
route 4 only; the 3.5 mm and 4.4 mm routes after a resume have not been tried.

Also seen: "Mute Output" read `off` after the resume although `on` had been written before the suspend,
and a write of `on` was accepted but read back `off`. Not explained.

## Chosen

The fix belongs in the driver (the maintainer's decision), not in each frontend:
[../kernel/sound_card](../kernel/sound_card/README.md). Until an image carries it, an automatic standby
leads to this at the next play.

## The rewrite sound card module, tried once (2026-12-01)

Loader image flashed (only `S22audio` differs), then the module from
[../kernel/sound_card](../kernel/sound_card/README.md) put in `/usr/data/audio-trial/` and the device
rebooted. Loaded at 3.3 s; no kernel error. Jacks empty throughout, volume 10.

**Expected before it:** after a suspend and before playing, `Output Port Switch` reads 0 (4 with HiBy's
module), and playing then loads the HBC3000 and works. **Seen [VERIFIED]:** reads 0; playing works. Then
in the same boot 8 suspends and 8 resumes with no reboot; in each of the 6 wakes that played, the HBC3000
was loaded once and enabled once with no id retry; 2 wakes did not play before the next suspend. Rates
played: 44.1 and 48 kHz. **Route 4 only** in this part.

**3.5 mm, the same boot** (over-ear headphones on the table): route 2 was set and played at volume 10 with the
kernel loading the HBC3000 (the first try read id `0xffffffff`, the driver's retry succeeded); at 10 nothing was
heard from the table. After one suspend on that route, playing loaded the HBC3000 at the first try, with no
reboot, and **the maintainer heard it**, at 42, which the maintainer had set by the volume keys for these
headphones. (With HiBy's module this is the same route written again, the case that hangs.) Pops were not
reported either way. One suspend only on this route.

Not yet: the 4.4 mm route (no cable at hand), a boot after the trial, rates other than 44.1 and 48 kHz, a long
suspend, Bluetooth or a USB DAC around a suspend.

At boot, with this module and with HiBy's alike: `PO_HP_MUTE GPIO[F]_10 error:-16`. The pin is also the
charger module's `otg_enable_gpio=PF10`, which presumably took it first [INFERRED]. Both card modules
then still write it. What this does to the 3.5 mm mute, or to OTG power, is not known.

## With the module in the image (2026-12-01)

Image `717cf12e…` flashed. Jacks empty: play and pause, then three times Sleep now, wake, play: no reboot
(one boot, the player started once), each play after a wake loaded the HBC3000 once, with no id retry
**[VERIFIED]**. Later, developer mode off and the cable in: the idle standby suspended the device, **pulling the cable
woke it** (the maintainer's account, and the kernel's detach right after the resume), and playing then
loaded the HBC3000 once with no reboot, once. Not yet: 3.5 mm on the image itself
(passed with the trial, same module), 4.4 mm, long suspends, Bluetooth or a USB DAC around one.
