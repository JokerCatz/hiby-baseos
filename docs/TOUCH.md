# The touch panel

**What is there.** A Goodix **GT967** (`IC Version: 967_1060`), five touch points, on i2c1 at 0x14 (IRQ PA16,
reset PA17, power from the AXP2101's aldo2), driven by Goodix's reference driver V2.4.0.1 as HiBy built it on
2026-01-16 (`/module_driver/gt9xx_touch.ko`, loaded by `gt9xx_touch.sh`). The driver sends the old multitouch
protocol (a position, sizes and an id for each finger, `SYN_MT_REPORT` after each, `SYN_REPORT` after the last).

**What HiBy's build does with it.** One finger, 30 times a second, and nothing for two:
- `gtp_max_touch_number=1` on the `insmod` line, and in `goodix_ts_work_func` a frame in which the chip counts
  more touches than that is **dropped whole**;
- in the loop over the touches a point is **skipped when fewer than 2 jiffies have passed** since the last one was
  reported. The points of one frame are microseconds apart, so only the first can pass, and on average one frame in
  three: about 29 reports a second where the chip makes about 90.

Measured 2026-12-06 (hiby-shell `docs/DEVICE_STATUS.md`): read raw over I2C, the chip counts 2, 3 and 4 touches
when that many fingers are down; with the throttle removed and the limit raised the evdev node gave 5 contacts in
a frame, ids 0..4, one frame every 11 ms.

**Five is the most it reports.** The configured touch number was raised to 10 in the chip's RAM and the owner held as many fingers as two hands allow: the chip's own count never went above 5 (3589 of 4299 frames at 5). It is the GT967's limit, not HiBy's setting, so the image leaves the configuration at 5.

**What the image changes.** `kernel/touch/make_image.sh` replaces the throttle's one branch (`bgez v0,...` at
`.text`+0x186c, file offset 0x18cc, bytes `46 00 41 04`) by a nop, in the copy of `gt9xx_touch.ko` that is already
in the image - after checking its MD5 is HiBy's (`1af724abfa92a502c5b726bc9c48ef22`) and the four bytes are what
they should be - and refuses to give an image in which anything else differs from the one it was given. Nothing of
HiBy's is kept here and nothing is added: the script is the whole of what is ours.

**What it does not change.** The `insmod` line still says `gtp_max_touch_number=1`. The parameter is writable while
the module runs (`/sys/module/gt9xx_touch/parameters/gtp_max_touch_number`, read by the driver at every frame), so
the frontend decides: hiby-shell leaves it at 1 on every page, as HiBy's driver gave it, and raises it only for a
page that is about fingers (the hardware test, a game) while that page is up. With 1, the one finger is now
reported at the chip's own rate and not a third of it.

**The way back.** The stock module is `/module_driver/gt9xx_touch.ko` in the image this one was built from
(`_build/2026-12-01-sound/`); flashing that image restores it. Without flashing, a copy of the patched module
loaded by hand from the card (`insmod` after `rmmod gt9xx_touch`) did the same job in the test; a reboot undoes that.

**On the unit.** Flashed 2026-12-07 from `r3proii-baseos-touch.upt` (SHA-256
`f9509953e85de23c3048757678fb08c9364d4fbc3c3a14aa882dd3af3fb60d69`, built from the 2026-12-01 sound-card image;
the way back is that image). After the flash `/module_driver/gt9xx_touch.ko` is the patched one (MD5
`ed9c932bde81f53b2a4f2a82fb9311ad`), the module's limit is still 1 from HiBy's `insmod` line, the chip's
configuration is HiBy's (5), and everything else in `/module_driver` and `/usr/bin` matches the base.
