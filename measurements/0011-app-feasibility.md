# 0011 — Feasibility: colour temperature, internet radio, chiptune

> **Correction (0034):** the CPU does have a hardware FPU; the "no FPU" reading here is wrong.

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image
- Question: another player (earlier work by the same author) has colour temperature, internet radio and
  chiptune playback. Which of those are possible here, and what would each cost?

## CPU: there is far more headroom than expected

`hiby-shell --bench` decodes a file as fast as it can and reports the realtime factor. Run on the device,
reading from the SD card, so the numbers include I/O:

| Format | Realtime factor | Share of the one core |
|---|---|---|
| MP3, 44.1 kHz stereo | **21.3x** | **4.7 %** |
| FLAC, 44.1 kHz stereo | **73.6x** | **1.4 %** |

The CPU is `XBurst V0.0`, single core, **BogoMIPS 1099**, and `/proc/cpuinfo` reports **`FPU V0.0`** —
there is no floating point unit worth using. No `cpufreq` either, so the clock is fixed and there is no
power state to manage: work done is battery spent, directly.

Decoding is not the constraint. What matters is whether a format's *emulation* is integer work.

## Colour temperature: not in hardware [VERIFIED]

`/sys/class/graphics/fb0/` exposes only `bits_per_pixel`, `blank`, `pan`, `rotate`, `stride`, `mode`,
`modes`, `virtual_size`, `console`, `cursor`, `state`, `name`. The panel driver's module parameters are
GPIO and SPI pin assignments and nothing else. A search of `/sys` for `color`/`gamma` finds only the
console's `vt` parameter.

So the `color_temperature` sysfs attribute that the earlier player writes does not exist here.

**Software is plausible and probably cheap.** The framebuffer is RGB565, so the whole colour space is
65536 entries: a 128 KB lookup table maps every possible pixel to its adjusted value in one indexed
load. LVGL only flushes dirty rectangles, so the cost is per changed pixel, not per frame. Worth
measuring before promising, but this is not the 24-bit-per-pixel arithmetic it would be elsewhere.

## Internet radio: every piece is already on the device [VERIFIED]

> Partly superseded by measurements/0018, which found the radios and the whole Bluetooth stack already
> running and the adapter powered down at boot. Wi-Fi is still unmeasured in power terms.

| Piece | State |
|---|---|
| `wlan0` | present, `cywdhd` (BCM4343A1) loaded |
| `wpa_supplicant`, `wpa_cli`, `udhcpc` | all in the rootfs |
| `/usr/data/wpa_supplicant.conf` | exists, one saved network |
| Running? | **no** — nothing starts it |

That last line is Q-028 again: `sys_server` brings Wi-Fi up when a client asks, and with the stock player
gone nobody asks. Same shape as the SD card in measurement 0004. So radio needs us to start
`wpa_supplicant` and `udhcpc` ourselves — ordinary work, no unknowns.

MP3 at 4.7 % of the core leaves plenty for HTTP and ICY parsing. The open question is power, not CPU:
Wi-Fi on a small battery is expensive in a way decoding is not.

## Chiptune: likely yes, with one exception

> **Superseded by measurements/0021, which measured it.** The table below reasoned from the MP3 numbers
> and got the risk backwards: SPC is comfortable at 7.7 % of a core, SID is affordable at 24.6 %, and the
> one that fails is **VGM/Genesis** - not because of the format but because libgme defaults to the
> cycle-accurate Nuked core, which runs at 0.6x realtime here. `-DGME_YM2612_EMU=GENS` makes it 16.4x.
> Keep the reasoning below as a record of what thinking-it-through produced, and what it missed.

The earlier player uses gme, libxmp, AdPlug and libsidplayfp. Judged against the numbers above and the missing FPU:

| Library | What it does | Outlook here |
|---|---|---|
| **libxmp** (MOD/XM/S3M/IT) | sample playback and mixing, integer | Very likely fine — lighter than MP3 |
| **AdPlug** (OPL) | integer OPL emulation | Likely fine |
| **gme** (NSF/GBS/VGM/SPC) | chip emulation; SPC is the heavy one because it emulates a CPU and a DSP | Probably fine, **measure SPC specifically** |
| **libsidplayfp** (SID) | reSID models the analogue filter, and does it in floating point | **The doubtful one.** No FPU means soft-float on every sample |

The method is settled and repeatable: cross-compile the library, add a source to `decode.c`, run
`--bench` on the device. The same command that produced the table above answers each of these in one
minute, with a real number instead of an opinion.

## What this says about scope

Nothing here is blocked by the hardware. The decisions are about **battery**, which is the project's
first principle: Wi-Fi costs power, `libsidplayfp` may cost a third of the CPU, and a colour
lookup costs a little on every redraw. Each is affordable alone; the point is to decide deliberately and
to measure rather than assume.
