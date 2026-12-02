# Measurements

- `NNNN-<topic>.md` — committed session summaries (use [TEMPLATE.md](TEMPLATE.md)). Numbering is sequential.
- `results/` — raw probe output pulled by `tools/probe/host/hprobe.sh`. Git-ignored: it contains device
  identifiers (BT MAC, serial) and dumps of proprietary files. Quote only the relevant lines in summaries.
- Before quoting, remove BT/Wi-Fi MAC addresses and serial numbers.

## Index

"Corrected or superseded" lists only what the record itself or a later record says. The records are
kept as they were written.

| no. | date | topic | corrected or superseded by |
|---|---|---|---|
| [0001](0001-baseline.md) | 2026-09-20 | Idle baseline on hiby-mods v1.5 |  |
| [0002](0002-input-mapping.md) | 2026-09-21 | Input devices and key codes |  |
| [0003](0003-backlight-and-jacks.md) | 2026-09-21 | Bring-up: display, touch, keys, backlight, jacks; recovery path |  |
| [0004](0004-sd-mount-is-player-triggered.md) | 2026-09-21 | Nothing in the boot sequence mounts the SD card |  |
| [0005](0005-indicator-led.md) | 2026-09-21 | The indicator LED | corrected 2026-12-01 by the note at its top (see [docs/LED.md](../docs/LED.md)): the kernel triggers do not drive the LED |
| [0006](0006-volume-tables.md) | 2026-09-21 | Volume tables, gain and the safety caps (static) |  |
| [0007](0007-opening-the-pcm-reboots.md) | 2026-09-21 | Opening the PCM without the SA devices reboots the device | corrected by 0008 (the SA devices are ruled out); cause found in 0009 |
| [0008](0008-stock-audio-sequence.md) | 2026-09-21 | How the stock player opens the audio path | carries its own correction: `/dev/sa_hgl_dma` is graphics, not audio |
| [0009](0009-why-the-pcm-rebooted.md) | 2026-09-21 | Why opening the PCM rebooted the device: set the output route first |  |
| [0010](0010-port-routing-and-volume.md) | 2026-09-21 | Output routing follows the jack; volume and the ALSA controls | its section on ALSA volume is retracted in place; see also 0030 |
| [0011](0011-app-feasibility.md) | 2026-09-21 | Feasibility: colour temperature, internet radio, chiptune | corrected by 0034 (there is an FPU); superseded in part by 0018 (radio) and by 0021 (chiptune) |
| [0012](0012-sd-card-read-latency.md) | 2026-09-21 | Cost of a random read from the SD card |  |
| [0013](0013-exfat-directory-mtime.md) | 2026-09-21 | exFAT updates a directory's mtime when its contents change |  |
| [0014](0014-library-refresh-cost.md) | 2026-09-21 | Cost of a library refresh; the one-second blind spot |  |
| [0015](0015-cover-art.md) | 2026-09-21 | Cover art decode and cache | corrected by 0034 (there is an FPU) |
| [0016](0016-cjk-font.md) | 2026-09-21 | CJK font: three options |  |
| [0017](0017-frontend-memory.md) | 2026-09-21 | Memory used by the player and by tmpfs |  |
| [0018](0018-radios.md) | 2026-09-21 | Bluetooth and Wi-Fi: what is already there |  |
| [0019](0019-soak.md) | 2026-09-21 | Ten minutes of playback: what drifts |  |
| [0020](0020-audio-verified.md) | 2026-09-21 | Fifteen minutes of frames accepted by the PCM, jacks empty | 0029: it is true of frames accepted and says nothing about sound |
| [0021](0021-chiptune.md) | 2026-09-21 | Chiptune decoder costs |  |
| [0022](0022-colour-temperature.md) | 2026-09-21 | Colour temperature: no hardware for it; cost in software |  |
| [0023](0023-wifi.md) | 2026-09-21 | Wi-Fi: cost, and what "off" means |  |
| [0024](0024-internet-radio.md) | 2026-09-21 | Internet radio: cost, and why there is no HTTPS |  |
| [0025](0025-aac-module.md) | 2026-09-21 | AAC stations | corrected by 0034 (there is an FPU) |
| [0026](0026-bluetooth-power.md) | 2026-09-21 | Powering the Bluetooth chip off and on | corrected by 0028 (stock does power the chip down, at standby) |
| [0027](0027-suspend.md) | 2026-09-21 | Suspend to RAM, power key and RTC wake |  |
| [0028](0028-stock-as-control.md) | 2026-09-21 | What the stock player does, as a control for 0023, 0026 and 0027 |  |
| [0029](0029-the-volume-chain.md) | 2026-09-21 | Seven reasons the player made no sound |  |
| [0030](0030-the-stream-that-never-started.md) | 2026-09-21 | The stream that never started |  |
| [0031](0031-bluetooth-a2dp.md) | 2026-09-21 | Bluetooth A2DP output |  |
| [0032](0032-ui-idle-cost-and-redraw.md) | 2026-09-23 | Idle cost of the interface; redraw cost by page and theme |  |
| [0033](0033-flash-layout.md) | 2026-09-24 | The flash layout, read only |  |
| [0034](0034-the-fpu-exists.md) | 2026-11-27 | The CPU has a hardware FPU |  |
| [0035](0035-effect-kernels.md) | 2026-11-27 | Cost of audio effect kernels |  |
| [0036](0036-low-sample-rates.md) | 2026-11-27 | The codec does not run below 32 kHz |  |
| [0037](0037-high-rate-hang.md) | 2026-11-28 | High sample rates and 24 bit: what stopped the device | followed by 0038, which found the cause; the rule described here was replaced |
| [0038](0038-what-stops-it.md) | 2026-11-28 | Which buffer condition stops the device (answer at the top) |  |
| [0039](0039-swapping-the-audio-module.md) | 2026-11-28 | Whether `soc_aic.ko` can be swapped on a running device | its "passes where it stopped" comparison is corrected by 0040 |
| [0040](0040-trial-loader-and-mended-module.md) | 2026-11-28 | Trial loader and the mended `soc_aic.ko` |  |
| [0041](0041-mended-module-in-the-image.md) | 2026-11-28 | The mended `soc_aic.ko` in the image |  |
| [0042](0042-bluetooth-receive.md) | 2026-12-01 | Bluetooth receive with SBC, to a file |  |
| [0043](0043-playing-after-a-suspend.md) | 2026-12-01 | Playing after a suspend hangs the device |  |
| [0044](0044-the-dac-volume-works.md) | 2026-12-01 | The DAC's volume control works: the player attenuates twice | corrects 0010 and 0029 |
| [0045](0045-the-input-current-on-a-computer.md) | 2026-12-01 | The charger drops on a computer through a C-to-A cable; the input current mends it |  |
