# 0021 — chiptune, measured at last, and the answer is a build flag

- Date: 2026-09-21
- Device: R3 Pro II. Libraries cross-compiled with the Bootlin toolchain from copies of their sources
  vendored in earlier work by the same author, benchmarked on the device the same way as `hiby-shell --bench`: render as fast as
  possible, report the realtime factor.
- Why: measurement 0011 reasoned about chiptune from the MP3 numbers and **guessed**. It called SPC "the
  heavy one, measure specifically" and libsidplayfp "the doubtful one". It was wrong about which one is
  the problem, and the real problem was not a format at all.

## The numbers

| Format | Engine | Realtime | One core |
|---|---|---|---|
| NSF (NES) | libgme | **314.5x** | 0.3 % |
| MOD | libxmp | **297.0x** | 0.3 % |
| S3M | libxmp | **299.7x** | 0.3 % |
| VGM (Genesis) | libgme, **GENS** core | **16.4x** | 6.1 % |
| SPC (SNES, a deliberate worst case) | libgme | **13.0x** | 7.7 % |
| VGM (Genesis) | libgme, MAME core | 9.6x | 10.4 % |
| SID (C64) | libsidplayfp, sidlite | **4.1x** | 24.6 % |
| VGM (Genesis) | libgme, **Nuked** core — *the default* | **0.6x** | **159.6 %** |

Everything is comfortable except the last line, and the last line is the same format as the fourth.

## The finding: one CMake option is a 26x difference

libgme defaults to the **Nuked OPN2** core for Genesis, which is cycle-accurate and emulates the chip
tick by tick. On this CPU that is **0.6x realtime** - it cannot play Sega music at all, it falls behind
by two thirds. Switching to the GENS core:

```
-DGME_YM2612_EMU=GENS    16.4x realtime,  6.1 % of a core
-DGME_YM2612_EMU=MAME     9.6x realtime, 10.4 %
(default, Nuked)          0.6x realtime, 159.6 %
```

**Twenty-six times faster from a build flag**, and it is not a floating-point problem - `Ym2612_Nuked.cpp`
contains one `double` in the whole file. It is simply accurate emulation costing what accurate emulation
costs. Anyone building libgme for a device like this and taking the default would conclude Genesis music
is impossible.

## Where 0011 was wrong, and why that is worth saying

| 0011 guessed | Measured |
|---|---|
| SPC "the heavy one, **measure specifically**" | 7.7 % of a core - comfortable |
| libsidplayfp "**the doubtful one**", floating point | 24.6 % with sidlite - the most expensive, but fine |
| VGM — not mentioned as a risk | **the only one that fails**, and only on the default core |

The reasoning in 0011 was sound and the conclusion was still wrong, because it reasoned about *formats*
and the answer was about an *implementation choice inside a library*. No amount of thinking about SPC
would have found this.

Note the SID number is the **sidlite** builder, which libsidplayfp 3.1.1 ships for weak CPUs. The
float-heavy reSIDfp builder that 0011 was actually worried about did not install in this build and is
still unmeasured - so "the doubtful one" is answered for sidlite and open for reSIDfp.

## What it costs in space

| | |
|---|---|
| `libgme.a` | 691 KB |
| `libxmp.a` | 1333 KB |
| `libsidplayfp.a` | 706 KB |
| a static MIPS binary with libgme + libstdc++ | 1.54 MB |
| with libsidplayfp | 2.94 MB |

**None of this touches the firmware.** The rootfs partition is 45.0 MiB with about 5.8 MiB free, but our
player lives on the SD card, so these libraries grow a file on a 477 GB card rather than the image.

## Integrated, and measured again through our own decoder

libgme and libxmp are now in `decode.c`. The same files, benchmarked through `hiby-shell --bench` on the
device rather than through a standalone harness:

| File | Format reported | Realtime | One core |
|---|---|---|---|
| `test.mod` | tracker | 263.0x | 0.4 % |
| `pently-demo-24tracks.nsf` | Nintendo NES | 257.5x | 0.4 % |
| `worst_case.spc` | Super Nintendo | 12.9x | 7.7 % |
| `ellsworth-...vgm` | Sega SMS/Genesis | **15.0x** | 6.7 % |

The Genesis figure is the one to check: 15.0x against 16.4x standalone and 0.6x with the default core,
so the `GME_YM2612_EMU=GENS` flag is confirmed to have survived into the real build.

All three then played to the **actual DAC**, jacks empty, volume 8: 270336 frames each, **0 write
errors**, 6.1 s of audio in 6 s of wall clock.

### Two things the integration needed

**A chip tune does not end.** The emulator keeps running the program until something stops it, so a
track with no length never advances a queue and never draws a progress bar. gme reports a length when
the file carries one - 180 s for this SPC, 150 s for that NSF - and where it does not, the tune gets the
150 s default that chip-music players have settled on, with an 8 s fade. Use `gme_set_fade_msecs`, not
`gme_set_fade`: the one-argument form fades over gme's own default and the track reports itself ended a
good deal later than expected.

**`GME_ZLIB=OFF`.** The toolchain ships only a shared `libz` for MIPS and this binary is static. The
cost is `.vgz`; plain `.vgm` plays.

### Memory, which decided the architecture

Peak RSS while playing, *including* the static binary's own pages:

| | |
|---|---|
| SPC (libgme) | 1092 kB |
| VGM (libgme) | 1448 kB |
| SID (libsidplayfp) | 1920 kB |

hiby-shell/docs/PROCESSES.md had grouped chiptune with internet radio as something to run in a
child, because of "large or unpredictable state - emulator cores". That is an MP3 decoder's shape, not a
browser's. Chip music decodes in-process like everything else, and the document was corrected.

## Conclusion

Chiptune is affordable here - most of it costs less than MP3 (4.7 %, measurement 0011). The order to
add it in, cheapest and most useful first: libxmp (MOD/XM/S3M/IT) and NSF, then SPC and VGM, and SID
last because it is a quarter of a core.

**And whenever libgme is built, pass `-DGME_YM2612_EMU=GENS`.**
