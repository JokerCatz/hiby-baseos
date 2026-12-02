# kernel/sound_card — the sound card module, so that sound survives a suspend

**Licence: this directory is GPL-2.0** ([COPYING](COPYING)); the rest of the repository is LGPL-2.1.

## The fault

Playing after a suspend to RAM hangs the device, which then reboots:
[measurements/0043](../../measurements/0043-playing-after-a-suspend.md). The HBC3000 (clock and output
switches, an FPGA) loses its power in a suspend. HiBy's `x1600_hiby_r3proii_sound_card.ko` keeps the
route it last had, and writing that route again does nothing, so nothing loads the chip again.

## The change

Replace that one module with the one from
[edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) at `6cd42db`, **unchanged**. Before a
suspend it mutes the outputs, powers the DAC down and forgets the route, so the next route written
loads everything again. **A program must write `Output Port Switch` after a resume** before it opens the
device, as after a boot (it reads 0; hard rule 4b).

`./build.sh <kernel kit> <out dir>` builds it ([../soc_aic](../soc_aic/README.md) says what the kit is).
2026-12-01: md5 `4b8a17ccaea9ec25a68a661c0c8f6a24`, the same bytes as the kit's own build of 11-28.

## Compared with HiBy's module

[test/compare.sh](test/compare.sh) links [test/harness.c](test/harness.c) with a module's own machine
code, every imported function replaced by one that writes the call down. Both were run on the device
as user programs (no hardware touched) and their output compared. HiBy's module: md5
`d9e5ae67f50661c8111abcc5f94fbd6d`, from the device; not kept in the repository.

263 cases: the probe; every route from every route (0-7 to 0-7), with "Balance Lineout En" off and on;
a walk through the routes; 11 sample rates with DoP off and on, each with the parameters, the
controller's start and stop, the delayed work and the free; PCM trigger commands 0-7. **220 gave the
same calls, arguments, delays and return values. 43 differ, in two ways:**

| cases | HiBy's | the rewrite |
|---|---|---|
| 27: a change to route 1 or 2 | sets the switches and unmutes | waits 50 ms before unmuting |
| 16: a change to route 3 | sets the switches, **unmutes, then** loads the HBC3000 and powers the DAC up | loads the HBC3000 and powers the DAC up, sets the switches, waits 50 ms, then unmutes |

The same output lines (which, in what order within each table, to what value), GPIOs, rates, formats
and same-route behaviour. [test/tables.py](test/tables.py) compares what is declared and not run (the DAI
links, the controls and their ranges, the card, the operations, the driver, the device): **the one
difference is the added `suspend_pre`.**

Before loading: same vermagic and `struct module` size, no symbol versions, and all 35 imports are
exported on the device.

**What this does not show:** anything inside the HBC3000, DAC or I2S modules; real timing; two things
happening at once; module removal (not run); what is heard. HiBy's printk lines were not compared. Tried once on the
device, 2026-12-01 ([measurements/0043](../../measurements/0043-playing-after-a-suspend.md)): playing after a
suspend passed with empty jacks and on 3.5 mm; 4.4 mm not tried; no image carries it yet. It controls the output mutes and the DAC's power: first runs with both
jacks empty, and nothing on anyone's head until each route has been checked.

## Trying it on a device

The module is not put in the image until it has been tried. In two steps, each needing the maintainer's
yes:

1. **The loader.** `./make_trial_image.sh <the image the device runs> <out.upt>` replaces only
   `/etc/init.d/S22audio` with [../soc_aic/loader/S22audio](../soc_aic/loader/S22audio), which can try a
   sound card module once (its test: `../soc_aic/loader/test_s22audio.sh`), and checks that nothing else
   differs. Flash it ([docs/SAFETY_AND_RECOVERY.md](../../docs/SAFETY_AND_RECOVERY.md)). With no trial
   waiting, the same modules load as before.
   2026-12-01: on `r3proii-baseos-2026-12-01.upt` (md5 `7d7f6c48…`), md5 `08c1888de0ed685270eec28b7f1cd927`
   (a rebuild gives another md5: file times). **Flashed 2026-12-01** by the maintainer. Checked after:
   of the files under `/etc`, `/usr/bin`, `/usr/sbin`, `/module_driver` and `/usr/share/baselaunch`
   only `S22audio` differs from before, and is the tested one; the loaded modules, the sound and power
   nodes and the mixer controls are the same. Playing was not part of that check.
2. **The trial.** With both jacks empty, put the module in `/usr/data/audio-trial/` as `sound_card.ko`,
   its md5 (32 digits) beside it as `sound_card.md5`, `sync`, reboot. It is renamed
   `sound_card.tried.ko` before it is loaded: **the next boot loads the image's module again.**
   `boot.log` there says what happened; `grep codec_board_suspend_pre /proc/kallsyms` finds a line
   only with the rewrite loaded.

If the trial hangs the boot: hold power to turn the machine off, wait about 8 s, start it again; the
image's module loads. If the loader itself fails, sound is missing but ADB starts (it does not depend on
S22audio); if the device does not start, flash the previous image by the recovery (Volume Up + Power).
**Neither promises that a hang recovers by itself.**

## The image that carries it

`./make_image.sh <the image the device runs> <the module from build.sh> <out.upt>` replaces the module,
`/usr/bin/baselaunch` and (by `tools/build_image.sh`) the LED load script, and checks that nothing else
differs. 2026-12-01: on the loader image (md5 `08c1888d…`), md5 `717cf12ee3b162f1d862335fcc288afc`.
**Flashed 2026-12-01** by the maintainer. Checked after: of the files under `/etc`, `/usr/bin`,
`/usr/sbin`, `/module_driver` and `/usr/share/baselaunch` the three differ and no other, module and
baselaunch being the ones meant; loaded modules, sound and power nodes and mixer controls as before; the
rewrite is the module loaded; 15 LED patterns; with the card's old launcher switched off the image's own
runs. The `PO_HP_MUTE ... -16` line is there as before. Sleep and playing: see measurements/0043.

### What to check, in order (nothing on anyone's head until the last)

1. The trial boot: loaded (above), no kernel error, `Output Port Switch` reads 0.
2. Jacks empty: play and pause on route 4; Sleep now; wake; play. Several times. The kernel shows the
   HBC3000 loaded at the first route after each wake.
3. Jacks empty, the other routes, by the player with a plug in and the headphones lying on the table:
   3.5 mm, then 4.4 mm, each: play, sleep, wake, play. Listen from the table for pops at the changes.
4. Reboot without a trial: the image's module is back.
Only then an image with the module in it.
