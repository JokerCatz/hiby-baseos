# 0039 — can `soc_aic.ko` be swapped on a running device

- Date: 2026-11-28
- Device: R3 Pro II, hiby-shell as frontend (stopped with `SIGSTOP`), both jacks empty
- Operator: maintainer (at the power button), agent: Claude Code
- Raw data: `measurements/results/0039/` (git-ignored)

## Summary

**No. With the vendor modules, unloading and loading again stops the device**, even with the very same
file. Stages A and B cannot be run by swapping modules.

| step | result |
|---|---|
| S-base: stock as booted, 24 bit 176.4 k, 4096 frames | T 2 ms, 344.7 DMA interrupts/s, passes: as 0038 predicts |
| S0: `rmmod` sound card | done, with a kernel **WARNING** |
| `rmmod soc_aic` | done |
| `insmod` the unmodified `soc_aic.ko` | done (the next step was reached) |
| `insmod` the sound card | **the last step announced; the device stopped answering** and did not come back within 60 s |

## The warning **[VERIFIED]**

`dma_release_channel`: "chan reference count 0 != 1", from `aic_dma_pcm_free`, from
`snd_soc_unregister_card`, from `codec_board_exit`. The kernel log captured on the host ends there;
nothing about the stop itself was seen.

## Why **[STATIC]** for the code, **[INFERRED]** for what it did here

In the public replacement source (the vendor's own was not compared instruction by instruction for
this), `aic_dma_pcm_new` takes a playback and a capture DMA channel into **one** pair of pointers, and
`aic_dma_pcm_free` releases that pair. The sound card has **two** links on this platform
(`x1600-i2s`, `x1600-spdif`), so both run twice: the first pair is overwritten and stays taken, the
second is released twice. The second release is the warning. That the leftover channels are why loading
again stops the device is inferred (a failed request there is a `panic`).

A second fault, then, independent of the period slip, and in the public source too.

## Consequences

- No test by `rmmod` / `insmod` with these modules.
- What remains without flashing: changing the one instruction **in the loaded module's memory**
  (nothing is unloaded). A whole replacement module can only be tried from an image.

## The boot afterwards: an upgrade screen was seen once

The upgrade screen was seen once, then an ordinary start into hiby-shell. (As observed,
an ordinary start shows a yellow logo and the upgrader a white one.) ADB was not visible to the
host for a while; after the cable was plugged again it was. Read only, afterwards:

| checked | result |
|---|---|
| kernel partition against the kernel inside `/usr/data/mnt/sd_0/r3proii.upt` | **same bytes** (md5 `0d8c3e34…`, 3760192 bytes) |
| root file system partition against the one inside that package | **same bytes** (md5 `5979d0b6…`, 37355520 bytes) |
| `soc_aic.ko`, the sound card module | the stock files (Jan 16 2026) |
| `/usr/bin/hiby_player.sh`; `/usr/bin/baselaunch` | the repository's; the one of commit 392214b (2026-09-21), the package's date |
| `/usr/data/disableadb` | absent |
| `ota` partition, printable text | none |

**[VERIFIED]** the running kernel and root file system are what the package on the card holds.
**Not known:** what showed the upgrade screen, and whether the package was written again: writing the
same image again would leave every check above as it is. `r3proii.upt` lies in the card's root; the
public kernel kit's notes say Power + Volume up at power-on starts a recovery that flashes the file of
that name (not tested here). No flashing command was run in this session. The second pair of
partitions (`kernel2`, `rootfs2`) was not read.

## Stage A without unloading: one word written into the loaded module

The package `r3proii.upt` was deleted from the card first (approved; a copy is kept on the
host outside the repositories). Then, after the reboot of the section above:

`aic_poke.ko` (source in [kernel/soc_aic/helper](../kernel/soc_aic/helper/aic_poke.c)), built with
Ingenic's SDK through [edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) at
6cd42db, parity configuration. Before loading: vermagic as the stock modules'; its six imports all
exported by the running kernel; `struct module` 0x160 bytes with init at 0xd0, as in three stock
modules.

| step | result |
|---|---|
| H0 (`write=0`) | 277 words of `aic_dma_pcm_hw_params` compared with the file, **0 differ**; the target holds `8ca20140`; nothing written |
| H1 (`write=1`) | written, reads back `8ca2014c` |

`insmod` runs the init twice (it reports an error by design, and BusyBox then tries its second way of
loading: [INFERRED]). In H1 the second run saw the changed word and refused.

Safe streams after H1 (silence, jacks empty, 8 s, no underruns; predictions from the design):

| id | stream, period in frames | stock T, irq/s | predicted | measured |
|---|---|---|---|---|
| A1 | 24 bit 176.4 k, 4096 | 2 ms, 345 | 23 ms, 43 | **23 ms, 43.2** |
| A2 | 16 bit 44.1 k, 4096 | 23 ms, 43 | 92 ms, 11 | **92 ms, 10.6** |
| A3 | 24 bit 176.4 k, 1536 | 1 ms, 919 | 8 ms, 115 | **8 ms, 115.1** |

**[VERIFIED]** that one word decides both the driver's timer and the DMA's period.

### A5's forced underrun and repeats

Forced underrun: recovered. **20 opens: failed at the 10th** (one underrun, 1145 ms for 1 s against
about 1042; nine clean before it). The device carried on; no kernel error. This differs from the
prediction.

Suspected first, our own tool: the probe starts the stream on one period (5.8 ms queued) and then
`fsync`s a log line to the card before its second write. **Prediction, written before running**, at the
same period, changing only the start threshold, 40 opens each without stopping at a failure:

| id | starts at | if the sync is the cause |
|---|---|---|
| U-1 | 1024 frames (as before) | some opens underrun again |
| U-2 | 8192 frames (full: nothing is playing during that sync) | none |

| id | starts at | opens | opens with an underrun |
|---|---|---|---|
| U-1 | 1024 frames | 40 | **0** |
| U-2 | 8192 frames | 40 | 0 |

**The prediction for U-1 did not come true**, so the runs give the suspicion no support (nor do they
rule out something this rare). At this setting: one underrun in 90 opens, 46 ms of buffer, the player
running beside the probe. **Its cause is not known.** Whether the stock driver would do the same cannot
be seen, since it stops at this setting. hiby-shell does not use it: at 24 bit 176.4 kHz its periods
are 2048 frames or longer.

### Stage A, taken together

| id | stream (stops on stock) | timer, interrupts/s | result |
|---|---|---|---|
| A4 | 24 bit 176.4 k, 1408 | 7 ms, 125.4 | passes, 0 underruns, as predicted |
| A5 | 24 bit 176.4 k, 1024 | 5 ms, 172.6 | passes, 0 underruns, as predicted; forced underrun recovered; 89 of 90 opens clean |
| A6 | 24 bit 96 k, 512 | 5 ms, 188.0 | passes, 0 underruns, as predicted |

**[VERIFIED]** that this one word sets both the driver's timer and the DMA's period, to the values
reckoned from the code.

**Correction (see [0040](0040-trial-loader-and-mended-module.md)): the "passes where it stopped" above
is not a clean comparison.** Every run here had both jacks empty, so the sound went out the S/PDIF
route (`spdif=1`); the stops of 0037 and 0038 were with headphones in (`spdif=0`). Two things differ.
The timer's arithmetic does not depend on the route, so the same is expected there; **it has not been
run.** No stop in any run after the change, on this route.
The change is in memory only; a reboot restores the stock module.

## The updater with no package on the card (tried by hand, 2026-11-28)

With no `r3proii.upt` in the card's root, powering on with Volume Up held showed "no update file",
counted down ten seconds, showed "failed" and started the device normally. Read afterwards: kernel and
root file system partitions unchanged (md5 `0d8c3e34…`, `5979d0b6…`), hiby-shell running, both audio
modules loaded. **[VERIFIED]** the keys reach the updater on the BaseOS image, and entering it without a
package changes nothing.
