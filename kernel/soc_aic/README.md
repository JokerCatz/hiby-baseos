# kernel/soc_aic — mending the period slip in the audio driver

**Licence: this directory is GPL-2.0** (it works on, and is to carry patches for, a GPL-2.0 kernel
module). The rest of the repository is LGPL-2.1. The full text is in [COPYING](COPYING). The files that
carry a tag say `SPDX-License-Identifier: GPL-2.0`, and none says "or later" (as an SPDX identifier,
GPL-2.0 means version 2 only).

The stock `soc_aic.ko` takes the period size in frames for bytes, and a small period stops the whole
device: [measurements/0038](../../measurements/0038-what-stops-it.md).

## helper/: the one-word proof (stage A)

`aic_poke.ko` changes one instruction in the **loaded** module (`lw v0,320(a1)` to `lw v0,332(a1)`).
It is an experiment, not a fix: periods under 1 ms still stop the device.

- It always refuses to stay loaded (`insmod` reports an error by design); read `dmesg` for what it did.
- Without `write=1` it only compares and reports.
- It writes only if every word of `aic_dma_pcm_hw_params` that no relocation touches is the expected
  one. Undo: reboot.

`expect.h`, those words, is made by `gen_expect.py` from your own copy of the stock module and is not
committed: it is HiBy's code.

## The fix (stage B)

`0001-soc_aic-period-in-bytes.patch`, against `modules/soc_aic/soc_aic.c` of
[edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) at 6cd42db:

- the DMA's period is the period in bytes;
- the playback timer is the period's own time in ns, never under 1 ms (`aic_timer_ns`), in 64 bits;
- the first-stream silence is at most 4 KB: left at "a period" it would have become a coherent
  allocation 4 to 8 times larger, and a failed one asserts.

`./build.sh <kernel kit> <out dir>` tests `aic_timer_ns` as it stands in the patched source
(`test/test_period.py`, every period the module accepts at 20 rates) and then builds. The kit and
Ingenic's SDK are not part of this repository; see the kit's README.

**Checked on the host before the first run:** the test; vermagic and `struct module` as the stock
module's; it exports what the stock sound card needs (`aic_slave_trigger`). **To know before running it:** the public
source is not the vendor's module: it also exports `aic_playback_hooks` and fades out before stopping,
and imports three symbols the vendor's does not (`__div64_32`, `snd_pcm_stream_lock_irq`,
`snd_pcm_stream_unlock_irq`). It cannot be swapped in on a running device
([measurements/0039](../../measurements/0039-swapping-the-audio-module.md)): trying it needs a firmware
image, which means flashing, and that needs the maintainer's explicit yes.

**Run on the device since:** loaded through the trial loader
([measurements/0040](../../measurements/0040-trial-loader-and-mended-module.md)), then flashed in an
image ([measurements/0041](../../measurements/0041-mended-module-in-the-image.md)).

**Not mended:** the double release of DMA channels on unload (0039).

## Three more patches

Applied by `build.sh` after 0001, in order:

| patch | what | why |
|---|---|---|
| 0002 | `periods_max` = `PAGE_SIZE / 32` (128) | the DMA driver has that many descriptors a channel; 129 periods fail in the first writes (measured, 0040) |
| 0003 | the playback buffer is cleared at `hw_params` | one preallocated buffer serves every stream, and this kernel's ALSA core, as in the SDK, does not clear it [STATIC]: a DMA running past what was written could play an earlier stream. Not shown on the device |
| 0004 | the playback timer runs 4 times a period, never under 1 ms | with 0001 alone it ran once, against the stock driver's several: an underrun, and with it any stale audio, would be noticed later |

`test/test_period.py` checks 0004's timer (it fails on 0001 alone). 0002 and 0003 have no host test. All of 0001-0004 together were run on the device, where 128 periods
played, 129 were refused at the open, and a new open found the buffer cleared (measurements/0040, "B2").

## State, 2026-11-28

All four patches are in the flashed image ([measurements/0041](../../measurements/0041-mended-module-in-the-image.md))
and offered upstream:

- https://github.com/Tartarus6/hiby-custom-kernel/pull/2
- https://github.com/edlf/hiby-custom-kernel/pull/1
- https://github.com/Starnished66/compas-kernel/pull/1

The limits taken for the output are in [docs/AUDIO_LIMITS.md](../../docs/AUDIO_LIMITS.md).

## Building the whole image

```sh
./build.sh <kernel kit> <out dir>                         # the mended soc_aic.ko
./make_baseos.sh r3proii-v1.5-hmod.upt <out dir>/soc_aic.ko out.upt   # the base: ../../README.md
```

**`tools/build_image.sh` on its own builds an image without the fix.** Verified on the host on
2026-11-28 from stock 1.4: against `build_image.sh` alone, the result differs in `S22audio`, the
driver script and `soc_aic.ko`, and nothing else. That particular image has not been flashed; the one
flashed (0041) was made by the last two steps on the running BaseOS image.

