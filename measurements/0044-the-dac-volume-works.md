# 0044 — the DAC's volume control works: the player attenuates twice

- Date: 2026-12-01
- Device: R3 Pro II, hiby-shell `dbfaa5d`, HiBy's `codec_cs43198_dual.ko` and sound card module, 3.5 mm
  over-ear headphones held a few centimetres from the ear, not worn
- Operator: maintainer (ears); agent: Claude Code
- Raw data: `measurements/results/volume-2026-12-01/` (git-ignored)

## Why

The maintainer found the loudest setting quiet. Disassembly of the device's `codec_cs43198_dual.ko`
**[STATIC]**: `cs43198_vol_left_put` / `right_put` keep the value and, when it changed, write four DAC
registers over I2C; the controls' read side gives nothing back. So a mixer logger sees 0 and no writes, which
is how [0010](0010-port-routing-and-volume.md) and [0029](0029-the-volume-chain.md) came to say that
writes are ignored.

## Test

Predicted: if the control works, a larger value is quieter and 255 silent. While one track played at UI 33
(the player had written 78 to numid 1 and 2, read from its `execve` calls), both were written, 10 s each:
78, 255, 78, 102, 78, 255, 78. Nothing below 78 was written; 78 was written back at the end.

## Result **[VERIFIED]**, by ear, one run

As predicted in all seven parts: silent at 255, quieter at 102, back to the first level at 78, no pop or
noise at the changes. The maintainer knew the order beforehand. **How many dB a step is was not measured**
(0.5 dB is the CS43198's usual step, assumed).

## What follows

- hiby-shell writes numid 1/2 = HiBy's `HDB[ui]` **and** scales the samples by HiBy's software table:
  **two attenuations in a row.** With 0.5 dB a step, about −59 dB at UI 33 and −36 dB at the 3.5 mm cap
  of 55; 100 is 0 dB on both.
- The software one is applied before the DAC at 16 or 24 bits, so low levels lose resolution.
- **There is a hardware attenuator**, against what 0010, 0029 and hard rule 4b (CLAUDE.md) say. The rule's
  text is the maintainer's to change; its instruction to scale in software still holds for the code as it is.
- **Taking either attenuation away without moving it into the other makes every number much louder** (at UI
  33 by about 20 or 39 dB). Nothing was changed.
