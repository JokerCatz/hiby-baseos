# Audio output limits, and why

R3 Pro II, built-in output. **Decided 2026-11-28:** the ceiling is **24 bit** (no
32 bit) and **384 kHz**; the kernel driver is mended as far as not stopping the device, and no further.
Records: measurements [0036](../measurements/0036-low-sample-rates.md),
[0037](../measurements/0037-high-rate-hang.md), [0038](../measurements/0038-what-stops-it.md),
[0039](../measurements/0039-swapping-the-audio-module.md),
[0040](../measurements/0040-trial-loader-and-mended-module.md).

## The limits

| limit | why | how sure |
|---|---|---|
| **24 bit at most** | The X1600E's audio controller (AIC) takes samples of up to 24 bits (SoC datasheet, read through search results, not the whole PDF: [X1600/X1600E](https://www.mouser.lt/datasheet/2/198/X1600_X1600E_DS-3196268.pdf)). The driver offers `S16_LE` and `S24_LE` only. The DAC could take 32, but nothing above 24 can reach it | [STATIC] |
| **384 kHz at most** | Cirrus rates the CS43198's PCM to 384 kHz ([product page](https://cirrus.com/products/cs43198)). At 705.6 and 768 kHz the clock chip and the DMA run at pace and **nothing is heard** (0040, by ear). That the rating is the reason is inferred; not compared by ear with the stock module | rating [STATIC]; silence [VERIFIED]; cause [INFERRED] |
| 32 kHz at least | the clock chip refuses lower rates and the stream runs on a left-over clock (0036) | [VERIFIED] |
| 128 kHz not at all | the driver refuses it (0037) | [VERIFIED] |

What a player does with other files: 32 bit goes out as 24 (the low bits dropped, no dither); 705.6 and
768 kHz at half, 1411.2 and 1536 at a quarter; under 32 kHz up to 44.1 or 48.

**Resampling is not moved into the driver.** It would be the same single core (no resampling hardware
is known here), a fault there stops the whole device where in the player it ends one program, and the
driver's DMA reads the program's buffer directly, so it would need a second buffer and a copy.

## What stopped the device, and what the mending changes

**The stock `soc_aic.ko`** takes the period size in frames for bytes. Its playback timer becomes 0 ms,
and the device stops, when `bytes_per_second / period_frames > 1000` (0038, 0039). **This happens far
below the limits above** (24 bit 96 kHz with 512-frame periods), to any program.

**The mended module** (`kernel/soc_aic/`, patches 0001-0004): the timer is a quarter of the period's
time and **never under 1 ms** whatever is asked, so that mechanism cannot occur; more than 128 periods
are refused; the playback buffer is cleared at each open.

**Which one a device runs matters.** Since 2026-11-28 the test unit has the mended module **in
its flashed image** ([0041](../measurements/0041-mended-module-in-the-image.md)). A device on stock
firmware, or on an earlier BaseOS image, runs the stock one. Programs that must also run there
(hiby-shell) keep their own rule: no more than 750 for the figure above.

## What can and cannot be promised, with the mended module

**Not expected:** a stop from periods being small for the rate. The host test holds the timer at 1 ms
or more over every period size the module accepts at 20 rates; on the device, the settings that stop
the stock module played, as did the extremes tried (0040). Too small a buffer gives **underruns**
(heard as breaks), seen and recovered from.

**Not promised:** that nothing else can stop the device.

- Tried on one unit, mostly with silence, minutes at a time. **No long runs.**
- **Capture** uses the changed fields and has **not been tested**.
- **One boot hung once** on the trial-loader image, not reproduced, cause unknown (0040).
- **Unloading** the audio modules stops the device (a DMA channel released twice, 0039). Not mended.
- Once, with patch 0001 alone, a test tone sounded sped up. Not reproduced, unexplained (0040).
