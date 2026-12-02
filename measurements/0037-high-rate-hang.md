# 0037 — high sample rates and 24 bit: what stopped the device

- Date: 2026-11-28
- Device: R3 Pro II, hiby-shell as frontend, 3.5 mm headphones in and **not worn** for every run
  after the first selftest
- Operator: maintainer (present, at the power button), agent: Claude Code
- Raw data: `measurements/results/0037/` (git-ignored): probe logs, kernel messages, player logs

> **Followed by [0038](0038-what-stops-it.md), which found the cause:** the stock audio driver takes the
> period size in frames for bytes and sets its playback timer to 0 ms when periods are small for the
> rate. The period size is what mattered here; **starting only when full was not part of it**, and the
> hiby-shell rule described below has been replaced.

## Summary

Playing at some high rates stopped the whole device (USB still enumerated, ADB gone, power button
needed). **It was the buffer hiby-shell asked for, not the data rate, the clock chip or the SD card.**

| | buffer | result |
|---|---|---|
| before | 8 periods of 1024 frames, started on the first | stopped at 24 bit 176.4 / 192 kHz and 16 bit 352.8 / 384 kHz |
| now | 8 periods of 4096 / 8192 / 16384 frames (to 192 / 384 / 768 kHz), **started when full** | every standard rate tried to 24 bit 768 kHz ran; an underrun at 176.4 and 384 kHz was recovered from |

- **[VERIFIED]** with silence: S16_LE and S24_LE at 176.4, 192, 352.8, 384, 705.6 and 768 kHz stereo
  run with the roomy buffer (table in "The ladder"; 16 bit 176.4 / 192 also ran the old way).
- **[VERIFIED]** the driver refuses 128 kHz.
- **Not known:** whether the size or the start threshold is what matters (they were changed together),
  and what in the kernel stops. No trace of the stop itself was ever captured.
- **Not done:** nothing above 192 kHz has been **heard**; no long run; no decoder at these rates.

What hiby-shell does with this: `audio_buffer_for()` gives the built-in DAC the roomy buffer above
96 kHz in 24 bits and 192 kHz in 16, whoever opens it, and a selftest holds it to that. **Change
neither the sizes nor the start threshold there without repeating the ladder.**

## What the driver reports

`hiby-shell --pcminfo`: S16_LE and S24_LE only; rate 8000..768000; 1..2 channels; period 512..262144
frames; periods 4..512. The reported range says nothing about what works (measurement 0030: a period
is at least 4096 bytes; 0036: rates under 32 kHz; below: 128 kHz). Measurement 0006 lists rates to
768 kHz. The stock firmware carries `/usr/resource/dac_out_more_than_384k_fail` = `1`; what it means
is not known (768 kHz ran here with silence).

## The clock chip

The kernel logs what it writes to `hbc3000` at each rate change (the driver's strings name Gowin GW1N
parts, so it is taken to be an FPGA: **[INFERRED]**). The same for both widths:

| multiple | 44.1 kHz family | 48 kHz family |
|---|---|---|
| x1 | `0x00a0` | `0x02a0` |
| x2 | `0x0090` | `0x0290` |
| x4 | `0x0088` | `0x0288` |
| x8 | `0x0080` | `0x0280` |
| x16 | `0x00a8` | `0x02a8` |

The x16 values do not continue the pattern. The pace at 705.6 and 768 kHz is right; what the DAC puts
out there has not been heard.

## Method

`hiby-shell --pcmprobe BITS RATE [SECONDS]` opens one rate and width through the player's own audio
layer, writes silence and closes. Each step is synced to the card **before** it is tried. Kernel
messages were streamed to the host at the same time (`cat /proc/kmsg`). Bytes per second below are
rate x channels x 2 (16 bit) or 4 (S24_LE, in 32-bit words). Environment: `HSH_ANY_RATE`,
`HSH_PERIOD`, `HSH_PCOUNT`, `HSH_START`, `HSH_PROBE_CHANNELS`, `HSH_PROBE_STALL`.

## The first stops (old buffer, not controlled)

| width, rate | KB/s | how | where it stopped |
|---|---|---|---|
| 24 bit 192 kHz | 1536 | device selftest, silence | the log's last line is the one printed **after** the open returned; so a write or later (lines may be lost to the power-off) |
| 16 bit 352.8 kHz | 1411 | the player, a FLAC | not known: its last lines were not on the card yet |

During listening to 16 and "24 bit up to 192 kHz" between the two, the player's log shows
24-bit opens at **44.1 and 48 kHz only**; with 24 bit chosen, 192 kHz went out at 16 bit (the limit in
force then).

## Controlled runs, old buffer

Predictions written before E0. H-A: the data rate stops it. H-B: the x8 rates do. H-C:
only the odd 352.8 does, 384 may work. (H-D: the player or decoder does; ruled out by any probe stop.)

| id | what | KB/s | H-A | H-B | H-C | result |
|---|---|---|---|---|---|---|
| E0 | 16 bit 192 kHz stereo (control) | 768 | pass | pass | pass | pass, 3064 ms, 0 underruns |
| E1 | 16 bit 384 kHz stereo | 1536 | stop | stop | pass | **stopped**, first write never returned |
| E2 | 16 bit 384 kHz mono | 768 | pass | stop | pass | did not stop, but never ran steadily |
| E3 | 24 bit 176.4 kHz stereo | 1411 | stop | pass | pass | **stopped**, first write never returned |

- E1: kernel messages end at `cs43198_dai_prepare pcm`, 0.17 s after the clock chip was set; no oops,
  no warning.
- E2: 375 underruns in 39 s, one on every write, ~0.1 s to recover from each; cut off by the host.
  **Cause: a hiby-shell fault** (below, "Mono"). It says nothing about whether 384 kHz mono plays.
- E3 followed E2 without a reboot (see "A wedged transfer"), so it was not a clean run. The ladder
  repeated its format from a clean boot. A first attempt at E3 lacked a variable, opened at 16 bits,
  and the probe failed itself for it.

## The ladder: the same, with a roomy buffer

The idea: the driver and the hardware cannot be changed here, so give them the best
buffer and see where they stop. One clean boot, stereo silence, 3 s a step, climbing until the device
stops. 8 periods of 4096 frames up to 192 kHz, 8192 to 384 kHz, 16384 above; start threshold and stop
threshold both the whole buffer. Each step logged the buffer the driver gave: it was what was asked.

| step | format | KB/s | old buffer | result | 3 s took | underruns | clock |
|---|---|---|---|---|---|---|---|
| 1 | 24 bit 96 k | 768 | passed | pass | 2784 ms | 0 | `0x0290` |
| 2 | 24 bit 128 k | 1024 | not tried | **refused** (`cannot set hw params`, -22) | | | |
| 3 | 24 bit 176.4 k | 1411 | stopped | pass | 2928 ms | 0 | `0x0088` |
| 4 | 16 bit 352.8 k | 1411 | stopped | pass | 2933 ms | 0 | `0x0080` |
| 5 | 24 bit 192 k | 1536 | stopped | pass | 2943 ms | 0 | `0x0288` |
| 6 | 16 bit 384 k | 1536 | stopped | pass | 2946 ms | 0 | `0x0280` |
| 7 | 16 bit 705.6 k | 2822 | | pass | 2954 ms | 0 | `0x00a8` |
| 8 | 16 bit 768 k | 3072 | | pass | 2955 ms | 0 | `0x02a8` |
| 9 | 24 bit 352.8 k | 2822 | | pass | 2934 ms | 0 | `0x0080` |
| 10 | 24 bit 384 k | 3072 | | pass | 2948 ms | 0 | `0x0280` |
| 11 | 24 bit 705.6 k | 5645 | | pass | 2961 ms | 0 | `0x00a8` |
| 12 | 24 bit 768 k | 6144 | | pass | 2960 ms | 0 | `0x02a8` |

Nothing stopped the device.

## A forced underrun

The worry after the ladder: if the stop is the driver's handling of an underrun at a high rate, a large
buffer only makes one unlikely. So: one second written, then nothing for 1000 ms (longer than any of
these buffers holds), then the rest, with the player's own recovery (`PCM_NORESTART`, `pcm_prepare`,
write again). Same boot, same buffer.

| step | format | result | underruns | 3 s and the stall took |
|---|---|---|---|---|
| S1 | 24 bit 96 k (control) | recovered | 1 | 3550 ms |
| S2 | 24 bit 176.4 k | recovered | 1 | 3857 ms |
| S3 | 24 bit 384 k | recovered | 1 | 3910 ms |

Once each. With this buffer an underrun at a high rate does not stop the device. For the old stops,
**[INFERRED]** only: the stream started on 3-6 ms of sound and had likely run dry before the ~100 ms
starting write returned.

## What the large buffer costs

The question: should the largest buffer be set aside at boot, against fragmentation?
`/proc/meminfo` and `/proc/buddyinfo` while silence played:

| | MemAvailable |
|---|---|
| idle | 31640 kB |
| 32 KB buffer (16 bit 44.1 k) | 31536 kB |
| 1 MB buffer (24 bit 768 k, 16384 x 8) | 31480 kB |

The last two differ by 56 kB, and the probe process was 64 kB larger in the second. The one free 1 MB
block in the buddy lists stayed free while the 1 MB stream ran. **[INFERRED]** the driver has its DMA
buffer (at least 1 MB) set aside already; user space has nothing to reserve. The cost is delay: 0.17-
0.19 s held at the rates that use it (as long as the ordinary buffer holds at 44.1 kHz).

## The SD card is not it

Checked because the card was a possible cause. E1 and E3 play silence from memory, and the line before the write that never
returned had been written and synced. Measured anyway (512 GB SDXC on `mmc1`, "high speed"): 20 MB/s
sequential on three files cold since boot (128 MB in 6.31, 6.25, 6.23 s; `--cardbench` 20.5 MB/s);
random reads 0.55 / 0.93 / 2.42 ms for 512 B / 4 KB / 32 KB; 11.5 MB/s writing 32 MB with fsync; no
card errors in the kernel log. An uncompressed file needs at most 4.6 MB/s (24 bit 768 kHz, three
bytes a sample).

## Two other faults found on the way

### Mono (hiby-shell, fixed)

For a mono 16-bit stream it asked for periods of 1024 frames = 2048 bytes. The driver takes none under
4096 bytes and gave 2048 frames without an error (`asked for 1024 x 8 periods, driver gave 2048 x 8`,
the trap of measurement 0030). The stop threshold, worked from the number asked, was half the real
buffer, and ALSA stops a stream once that much is free: **at the first write, and at every one after**.
A 48 kHz mono probe took 3.8 s for 1 s of silence with 46 underruns. After the fix: 0 underruns.
Stereo and 24-bit mono were never affected. A mono file has not been listened to since.

### A wedged transfer (cause not known)

Once, the audio transfer stopped working without the device stopping: every write `Input/output
error`, every `pcm_prepare` after it `Device or resource busy`, no process holding the PCM, and the
DMA interrupt count (`pdmad`) unmoved through a 13 minute selftest, until a reboot. It began during
the run before, which the host had cut off part-way with a timeout. **Do not cut a running test off,
and start an experiment from a fresh boot.** A rebooted run passed whole.

## What was said wrongly on the way

Kept so the next person does not rebuild on it.

| said | why it was wrong |
|---|---|
| the 24-bit 192 kHz run stopped in the open | the last line is printed after the open returns |
| streams from about 1.4 MB/s stop the device | the ladder: it was the buffer. Every observation fitted the rate and the buffer was the same in all of them |
| neither the interrupt rate nor the period size is the cause | only that neither alone explained the stops |
| `0x0080` / `0x0280` may be a failed table lookup | both rates run with them |
| E2 underran because the starting write is slow | it was the mono threshold fault |

## Still open

- Which of the two buffer changes matters, and what in the kernel stops with the old one. Finding out
  costs one stopped device per try and the player does not need the answer.
- Listening above 192 kHz, 24 bit above 48 kHz, and the x16 rates in particular.
- Whether files decode fast enough at these rates; long runs; pause, seek and track changes there.

## Risks

Each stop needs the power button and leaves the card not cleanly unmounted (the next boot says
`Volume was not properly unmounted ... Please run fsck`). The card has not been checked on a computer.
