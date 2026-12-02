# 0041 — the mended `soc_aic.ko` in the image

- Date: 2026-11-28
- Device: R3 Pro II
- Operator: maintainer (flashes), agent: Claude Code
- Follows: [0040](0040-trial-loader-and-mended-module.md)

## The image

It was decided to flash it rather than re-arm the trial at each boot.
`_build/audio-fix/r3proii-audio-fix.upt` (md5 `b1f19311…`), made by
`kernel/soc_aic/make_fixed_image.sh` from the running image (`r3proii-trial-loader.upt`, `f771deed…`).
Compared entry by entry (4807): **one file differs**, `/module_driver/soc_aic.ko`: stock `403e8f2c…`
to `c38b2dec…` (patches 0001-0004; `build.sh` gives these bytes again). Kernel unchanged. `S22audio`
loads it as it was tried.

On the card, read after a reboot: the new image as `r3proii.upt`; the way back,
`r3proii-trial-loader.upt`, whose root file system is the one the device was running.

## After the flash: predictions, written before it

Root file system `9607e4ae…`; both modules load; the module in memory is not the stock code, with no
trial waiting; with both jacks empty: `leftover` finds 0 marks; 24 bit 176.4 kHz with 1024 frames
(stops the stock module) plays with a 1.451 ms timer; 129 periods are refused at the open; the
hiby-shell selftest passes (892).

## After the flash (jacks empty)

All as predicted **[VERIFIED]**: root file system `9607e4ae…`, kernel unchanged, `soc_aic.ko`
`c38b2dec…`, no trial waiting, both modules loaded, no kernel trouble; the package renamed to
`r3proii-audio-fix.upt`. `leftover`: 65536 marked by `fill`, **0** by both `peek`s. The three that stop
the stock module (S/PDIF route): 1.995 ms, 1.451 ms, 1.333 ms timers, no underrun in 8 s each. 129
periods: refused at the open, no "Failed to prepare dma desc". hiby-shell `36d33ae3…` selftest: **892
ok, 0 fail**, 164 s, no OOM.

Upstream, the same day: Tartarus6 `2f44beb`, edlf `6cd42db`, Starnished66 `6d82e53`: the four patches
apply to each, the host test passes, the patched file is the same in all three.

**Still to run:** the three on the 3.5 mm route, where the stops were seen.

## On the 3.5 mm route

**As predicted [VERIFIED]:** 1.99546 ms and 124.9/s; 1.45125 ms and 172.4/s (both clock `0x0088`);
1.33333 ms and 187.4/s (`0x0290`). No underrun in 8 s each, no kernel trouble. The `.run` and kernel
logs are `H-1` to `H-3`.

## Sent upstream

With every row above passed and the maintainer's approval: three pull requests, linked in
[kernel/soc_aic/README.md](../kernel/soc_aic/README.md). Each: five commits, two files, mergeable
when opened.

## The card afterwards

On request, the five `.upt` files and the generated test tones (`hsh-tones/`,
`hsh-tones-high/`) were deleted from the card, after each image was matched by md5 to a copy on the
host. Kept on the host, outside the repositories, in `_archive/`: `baseos-image-2026-11-28/` (the
flashed image, the one before it, the mended module), `baseos-image-2026-09-21/`, `mod/`, `stock/`.
**To recover a device that does not start, put one on the card from the host with a card reader, as
`r3proii.upt`.** The tones are made again by `hiby-shell/tools/mktesttones.py`.
