# 0040 — the trial loader, and the mended `soc_aic.ko` on the device

- Date: 2026-11-28
- Device: R3 Pro II, hiby-shell as frontend; both jacks empty unless said; digital silence
- Operator: maintainer (flashed; at the power button), agent: Claude Code
- Follows [0039](0039-swapping-the-audio-module.md)
- Raw data: `measurements/results/0040/` (git-ignored)

## The flash **[VERIFIED]**

`_build/trial-loader/r3proii-trial-loader.upt` (md5 `f771deed…`), made by
`kernel/soc_aic/loader/make_image.sh` from the BaseOS image of 2026-09-21. Compared entry by entry,
its root file system differs from that one in two files: `/etc/init.d/S22audio` added,
`driver_default_init_script.sh` without its `soc_aic.sh` and sound card lines. Flashed by
hand with Volume Up + Power, the package as `r3proii.upt` on the card (renamed afterwards).

| checked after | result |
|---|---|
| root file system partition | the new image's bytes (md5 `16c29301…`) |
| kernel partition | unchanged (`0d8c3e34…`) |
| modules, `/dev/snd`, the four parameters | as before |
| `soc_aic.ko` code in memory (`aic_poke`, read only) | stock: 277 words, none differ |
| kernel warnings or oopses this boot | none |
| hiby-shell device selftest | 876 ok, 0 fail |

## T0: the trial path itself, with the stock module

**Prediction, written before running.** With a copy of the stock `soc_aic.ko` and its md5 in
`/usr/data/audio-trial/`, after a reboot: `boot.log` says it is tried, loaded, and the sound card
loaded; the file is now `soc_aic.tried.ko`; 24 bit 176.4 kHz with 4096 frames gives a 2 ms timer, 345
interrupts a second, no underrun. After one more reboot nothing is tried again.

**T0 held.** `boot.log`: "trying 403e8f2c…", "trial loaded", "sound card loaded"; the stream gave 2 ms
and 344.1 a second with no underrun; after one more reboot the log gained only "sound card loaded".

## B0: the public module as it is (edlf/hiby-custom-kernel 6cd42db)

md5 `dd06188b…`. All 63 imports are exported by the running kernel. **It has the slip**, so safe
settings only. **Predictions, written before running:** it loads and the sound card with it; timers
and interrupt rates as the stock module's; no underruns.

| id | stream | predicted T, irq/s |
|---|---|---|
| B0-1 | 24 bit 176.4 k, 4096 | 2 ms, 345 |
| B0-2 | 16 bit 44.1 k, 4096 | 23 ms, 43 |
| B0-3 | 24 bit 176.4 k, 1536 | 1 ms, 919 |

**B0 held.**

| id | measured T, irq/s | underruns |
|---|---|---|
| B0-1 | 2 ms, 343.7 | 0 |
| B0-2 | 23 ms, 43.3 | 0 |
| B0-3 | 1 ms, 921.3 | 0 |

## B1: mended

md5 `178feb2a…` (`kernel/soc_aic/build.sh`; its test passed). All 64 imports exported by the running
kernel. **Predictions, written before running:** loads as B0; and

| id | stream, period in frames | on stock | predicted T | irq/s |
|---|---|---|---|---|
| B-1 | 24 bit 176.4 k, 4096 | 2 ms | 23.220 ms | 43 |
| B-2 | 16 bit 44.1 k, 4096 | 23 ms | 92.880 ms | 11 |
| B-3 | 24 bit 176.4 k, 1024 | **stops** | 5.805 ms | 172 |
| B-4 | 24 bit 96 k, 512 | **stops** | 5.333 ms | 188 |
| B-5 (last; tests the floor) | 24 bit 768 k, 512 (0.667 ms) | **stops** | 1.000 ms | 1500; underruns allowed, no stop |

| id | measured T, irq/s | underruns | result |
|---|---|---|---|
| B-1 | 23.22 ms, 43.3 | 0 | as predicted |
| B-2 | 92.8798 ms, 10.7 | 0 | as predicted |
| B-3 | 5.80499 ms, 171.9 | 0 | as predicted |
| B-4 | 5.33333 ms, 187.8 | 0 | as predicted |
| B-5 | **1 ms** (floor held), **187.3** | 0 | **no stop**, but 6 s of sound took **48 045 ms**: an eighth of the pace |

**B-5 differs from the prediction.** The kernel log has `hbc3000_set_samplerate samplerate=768000
failed`, with `spdif=1`. Looking back: **every stream of today's runs went out with `spdif=1`**, the
stock baseline of 0039 included, because both jacks were empty; the runs of 0037 and 0038, where the
stops were seen, had `spdif=0` (3.5 mm in) and 768000 took (`0x02a8 End`).

**A flaw in the design, to be said plainly:** from 0039 on, "passes where it stopped" changed two
things, the driver **and the output route**. The timers measured are the driver's own and moved with
the one word, but the cells that stop on stock have not been run mended **on the route they stopped
on**.

**Suspicion:** the clock chip takes no 768 kHz on that route and stays at the rate before (96 kHz, from
B-4: 768 / 96 = the eight). **Prediction, written before running,** on the **stock** module, jacks
empty, after a reboot: 3 s at 24 bit 96 kHz (4096 frames) plays at pace; then 3 s at 24 bit 768 kHz
(8192 frames; safe on stock, its timer is 1 ms) logs `samplerate=768000 failed` and takes about 24 s.

## The reboot after B-5 did not come up

`adb reboot` was sent after B-5, from the boot that had run the mended module (the reproduction on the
stock module was to follow and **never ran**). USB disconnected and did not return;
the device was found **held at the yellow boot logo**. The card, read on the host, read only: no
`r3proii.upt`; `baselaunch.log` is still the one of the B1 trial boot (19:53), and nothing on the card
is newer than B-5's files. **So the boot that hung wrote nothing to the card** (or never began: from
the card alone, a hang in shutting down cannot be told from one early in starting).

No trial was waiting by the boot log read earlier (B1's had been consumed, "trying 178feb2a…"), so a
new boot would load the stock module. `/usr/data/audio-trial/boot.log`, on the internal flash, says how
far `S22audio` got; it has not been read yet. **The cause is not known.**

### After a cold start

The device was powered fully off and on; it came up. Read then: stock `soc_aic.ko` in
memory (277 words, none differ), no kernel warnings, no unclean-card note. `boot.log` had gained **two**
lines after B1's, both only "sound card loaded" (3.31 s and 4.16 s). With two boots known since B1
(the one that hung and the cold one), **[INFERRED]** the hung boot ran `S22audio` to its end with the
stock module, and stopped **later** (or the kernel stopped under it: the sound card's drivers go on
working after `insmod` returns).

So: not a trial module being loaded. **Not ruled out:** the loader's later loading of the sound card;
hardware state left by the run before over a warm reboot (the mended module, and a 768 kHz the clock
chip refused); or something in boot that has nothing to do with audio. Boots on this image so far:
this one hang in seven that are known of. **Cause not known.**

### Taking the hang apart

| step | result |
|---|---|
| 1. five restarts by hand, no test audio | all came up. Their `boot.log` times (4.2 s) are the cold start's, not a warm `adb reboot`'s (3.3 s): [INFERRED] power-off restarts, which is not what hung |
| 2. stock module, jacks empty: 96 kHz, then 768 kHz (8192 frames) | **as predicted**: 96 kHz at pace; 768 kHz logs `samplerate=768000 failed`, 3 s take 23 408 ms, 93.6 interrupts/s (96 kHz's). **The eighth is stock behaviour on the S/PDIF route, not the mending** |
| 2 (after). warm reboot right after that, then five more | all six came up (about 31 s each) |

Not reproduced so far. Left to try is what actually came before the hang: the mended module's boot,
B-1 to B-5, `adb reboot`. No prediction: there is no ground for one.

### Replay

The replay did **not** hang: the trial boot loaded the mended module; B-1 to B-4 passed again with no
underrun; B-5 as before (48 046 ms); the warm `adb reboot` came back in 31 s.

**The hang stays unexplained and unreproduced: once**, in about eighteen starts of this image known of
(from `boot.log` and the first start after the flash), roughly half of them warm. It is not shown to
belong to the loader, to the mended module, to the refused 768 kHz, or to none of them. Watch for it;
a second time, add a trace to the later boot scripts to learn where it stops (that takes another
image).

## Step 3: the route the stops were on (3.5 mm in, not worn)

**Predictions, written before running**, mended module, `spdif=0`:

| id | stream | predicted |
|---|---|---|
| C-1 | 24 bit 176.4 k, 1408 (stopped, 0038) | passes; 7.982 ms; 125/s |
| C-2 | 24 bit 176.4 k, 1024 (stopped) | passes; 5.805 ms; 172/s |
| C-3 | 24 bit 96 k, 512 (stopped) | passes; 5.333 ms; 188/s |
| C-4 | 24 bit 768 k, 512 | the clock takes 768000 (`0x02a8`); no stop; 1.000 ms; about 1500/s; underruns allowed, at pace between them |

| id | timer | interrupts/s | clock | underruns | result |
|---|---|---|---|---|---|
| C-1 | 7.98186 ms | 125.0 | `0x0088`, `spdif=0` | 0 | as predicted |
| C-2 | 5.80499 ms | 172.0 | `0x0088` | 0 | as predicted |
| C-3 | 5.33333 ms | 187.1 | `0x0290` | 0 | as predicted |
| C-4 | 1 ms | 1324 over the window | **`0x02a8` End** | 5 | **no stop**; 6 s of sound in 6672 ms, the five recoveries in it. The probe says FAIL because it counts underruns |

**[VERIFIED] The three settings that stop the stock module, on the route they stopped on, play with the
mended one.** The confound of 0039 is gone.

## Stress and limits (mended module, 3.5 mm in, same boot)

**Predictions, written before running.** A stop of the device fails any row; underruns do not where
said.

| id | what | predicted |
|---|---|---|
| S-1 | C-2's stream, 1 s without feeding it | recovers |
| S-2 | C-2's stream opened 40 times | nearly all clean (0039 saw one underrun in 90) |
| S-3 | C-1, C-2, C-3 under CPU load and card reads | no stop; underruns possible in these small buffers |
| L-1 | 16 bit 8 kHz **mono**, 2048 frames x 8 | passes; 256 ms |
| L-2 | 24 bit 44.1 k, 32768 frames x 4 (the longest period in a 1 MB buffer) | passes; 743.039 ms |
| L-3 | 24 bit 96 k, 512 frames x **512** periods (2 MB) | passes if the module's 2 MB is to be had; 5.333 ms |
| L-4 | 24 bit 96 k, 512 frames x **4** (21 ms of buffer) | no stop; underruns possible |
| L-5 | 128 kHz | refused |
| L-6 | 1 536 000 Hz asked with `aplay`, 1 s of zeros | not given: refused, or a lower rate offered |

### L-3: a limit of the DMA driver

L-3 was refused in its third second: `AIC: Failed to prepare dma desc`, then `DMA address[0] ...
illegal!`, `Input/output error` and `Device or resource busy`; no stop, and L-4 after it ran clean.
In the SDK's `ingenic_dma.c` **[STATIC]** a cyclic transfer takes one hardware descriptor a period from
a channel's `hdesc_max = PAGE_SIZE / sizeof(struct hdma_desc)` = 4096 / 32 = **128**. The AIC module
advertises `periods_max` 512. **Prediction, written before running:** 24 bit 96 kHz, 512-frame
periods: **128 of them play; 129 fail** the same way.

By the same code the stock module, whose DMA period is `period_frames` bytes, would need *periods x
frame bytes* descriptors: at most 16 periods of 24 bit stereo [INFERRED, not run].

**As predicted [VERIFIED]:** L-7, 128 periods, played 5 s with no underrun; L-8, 129, was refused in its
first second with "Failed to prepare dma desc" in the kernel log; an ordinary stream after it played.
**A third fault, then: the module advertises 512 periods and can run 128.** The stock module needs
`frame bytes` times as many descriptors for the same count, so with it the limit comes sooner. Not
mended yet.

### All stress and limit rows (mended module, 3.5 mm, one boot; no stop and no kernel oops in any)

| id | result | against the prediction |
|---|---|---|
| S-1 forced underrun | recovered (4123 ms, 1 underrun) | as predicted |
| S-2 40 opens | 40 clean | as predicted |
| S-3 a, b, c under load (core 100 %, card reading) | one underrun each in 10 s, played on | as predicted (underruns allowed) |
| L-1 16 bit 8 kHz mono | 8 s of sound gone in 1815 ms; `hbc3000 samplerate=8000 failed` | **my prediction was wrong**: stock behaviour, measurement 0036; the player lifts rates under 32 kHz and this run bypassed that |
| L-2 32768 frames x 4 | 743.039 ms, no underrun, 9854 ms for 12 s with 3 s of it still in the buffer | as predicted |
| L-3 512 periods | refused in second 3 | **differs**: the limit below |
| L-4 512 frames x 4 | passes, no underrun | as predicted |
| L-5 128 kHz | would not open | as predicted |
| L-6 1 536 000 Hz by `aplay` | `aplay` refused the number itself | **not a test of the driver**; the driver reports 768 000 as its top |
| L-7 / L-8 128 / 129 periods | plays / refused | as predicted |

## Listening (mended module, 3.5 mm, over-ear headphones, by ear)

Played through hiby-shell, with its own buffers: the log shows 16 bit 44.1 kHz, 24 and 16 bit 192 kHz,
16 and 24 bit 384 kHz. **Nothing wrong was heard, up to 24 bit 384 kHz**, but for one
thing:

**Once, something sounded higher, "very like twice the pitch". It did not come again**; the listener's guess was
the buffer. Afterwards, from the logs: the player's has no underrun or write error; the kernel's ring
buffer had by then kept only the last 170 s, where the seven clock settings match the player's last
seven opens, none failed. Earlier ones were gone, the player's log has no times, and the level it
prints says test tones were playing (1 kHz, then a sweep, `tools/mktesttones.py`). **Neither explained
nor placed.** A pitch an octave up would be the output taking samples at twice their rate (the clock, or
a conversion) more than a buffer running short, which gives gaps or repeats: [INFERRED], and the sweep
at a file's end has not been ruled out. One difference of the mended module that bears on buffers: its
timer, which also clears what has been played, runs once a period, where the stock one ran several
times.

**To catch it again:** with the mended module the DMA interrupts once a period, so interrupts a second x
period frames is the rate samples are really taken. Keep `/proc/kmsg` and `pdmad`, with times,
streaming to the host while listening.

### More about the high sound, and what the code says

It was **clean**, it was **the test tone's sweep** (100 Hz to 10 kHz, the files' last 4 s), **higher by
more than an octave** it seemed, it came "while a 16 bit file was playing and a 24 bit one was
switched to", and it has not come again.

- **The earlier "buffer left over" guess, and a mechanism found for it:** this kernel's `snd_pcm_hw_params`
  (SDK source) does not clear the DMA buffer and silence filling is off, so a stream that runs past
  what was written can play what an earlier one left [STATIC; not shown on the device]. The mended
  module's timer, once a period, would notice an underrun later than the stock one. **But it does not
  fit this sound:** 16 bit left-overs read as 24 bit would be noise, not clean, and a buffer holds
  milliseconds to a fraction of a second, not a sweep one recognises.
- A clean sweep pitched up is what **one rate's samples played at a higher rate** would sound like.
- hiby-shell, read: choosing a track, resuming and the gapless change all reopen the output when the
  rate, channels or depth differ, and what is written is converted to the open stream's width. **No
  path was found** that leaves the output at another file's rate. Not proof there is none.
- The kernel's clock lines for the moment are gone and the player's log has no times.

**Open.** Both the leftover buffer (a real gap, whatever made this sound) and the sound itself.

## A: switching formats over and over

100 opens of 2 s of silence by `--pcmprobe` with the player's own buffers, cycling 16/44.1, 24/192,
16/192, 24/192, 16/384, 24/384, 16/384, 24/44.1, mended module, 3.5 mm in. **Prediction, written
before running:** every open takes its 2 s within 10 % (less the little still in the buffer at the
end), and every clock setting in the kernel log is the rate asked for, none failed. Judged by those two,
not by the probe's own, looser, pace test. It sends silence, uses a fresh process for each open and
not the player's track change: a clean run would not clear either.

**As predicted: 100 of 100.** Each open gave the rate and width asked, took 1925-2078 ms for its 2 s,
no underrun. 101 clock settings asked on the codec route (`spdif=0`), 101 ended, none failed, every
open's rate among them in order; 44.1 k `0x00a0`, 192 k `0x0288`, 384 k `0x0280` every time. No kernel
trouble. **The high sound was not reproduced**; this says the clock followed 100 switches made this
way, and nothing about the player's own track change or what it writes.

For catching it again, hiby-shell now logs the time of each open, `audio: FAST` when its writes are
taken over 1.3 times their pace for half a second or more (a pure check with its own tests; shorter or
smaller is not told), and `engine: MISMATCH` if decoded data and the open stream differ in rate or
channels.

## B2: the three further patches

B2 is `c38b2dec…` (0001-0004).

### Is an earlier stream left in the buffer? (no sound: neither step starts the stream)

`kernel/soc_aic/test/leftover.c`, 24 bit 96 kHz. `fill` marks the mapped buffer and closes without
starting; `peek` opens again and counts. **Predictions, written before running:**

| module | `peek` after `fill`, 4096 x 8 |
|---|---|
| B1 (no clearing) | the marks are still there, all or nearly all |
| stock | the same |
| B2 | **no mark; the buffer all zero** |

Then on B2: 128 periods plays; **129 is refused at the open**, with no "Failed to prepare dma desc";
the timers of the four-a-period table (reckoned: period / 4, never under 1 ms).

**All as predicted [VERIFIED].**

| what | B1 | B2 |
|---|---|---|
| `peek` after `fill` (65536 words) | **all 65536 marks still there, twice**: a new open finds what the last one left | **0 marked, all zero** |
| D-1..D-4 timers (period / 4) | | 5.80499, 23.22, 1.45125, 1.33333 ms as reckoned; interrupts 43.2, 10.6, 172.1, 187.1/s; no underrun |
| 128 periods | plays | plays (4 s in 3250 ms with 683 ms still held) |
| 129 periods | refused at a write, "Failed to prepare dma desc" | **refused at the open** (`cannot set hw params`, -22); no such kernel line |

**The gap is real on the device:** the buffer is not cleared between streams without 0003. That it
made the sound that was heard is not shown, and does not fit it (above).

## Device selftest, three drivers, one hiby-shell build (`3827d22c…`)

The run on B1 passed (880 ok, 0 fail) but took about 6 minutes, 152 s of it between two opens in the
lyric-slide section, where an earlier build on the stock driver paused about 24 s. **To tell driver
from code, the same build is run on B2 and then on the stock module.**

| driver | selftest | whole run | flat stretch in the lyric section (about, from the 10 s samples) |
|---|---|---|---|
| B1 | 880 ok, 0 fail | about 363 s | about 140-150 s |
| B2 | 880 ok, 0 fail | 236 s | about 70-80 s |
| stock | 880 ok, 0 fail | 244 s | about 45-60 s |

No `audio: FAST` or `engine: MISMATCH` in any. **B2's whole run is as long as stock's; B1's, run
once, was some two minutes longer.** Why is not known (one run; nothing failed). The stretch itself
varies between all three and what it waits for has not been looked into.

`leftover` on the stock module: all 65536 marks survive, as on B1. **Not clearing the buffer is the
stock driver's behaviour**, not something the mending brought.

## B2 on the route the stops were on (3.5 mm in, not worn)

**Predictions, written before running.**

| id | stream | predicted: timer, interrupts/s |
|---|---|---|
| E-1 | 24 bit 176.4 k, 1408 | 1.995 ms, 125; clock `0x0088`; no underrun |
| E-2 | 24 bit 176.4 k, 1024 | 1.451 ms, 172; no underrun |
| E-3 | 24 bit 96 k, 512 | 1.333 ms, 188; clock `0x0290`; no underrun |
| E-4 | 24 bit 768 k, 512 | 1.000 ms; clock `0x02a8`; **no stop**; underruns allowed |

Then, as on B1: a forced underrun recovers; 40 opens of E-2's stream nearly all clean; E-1 to E-3
under load do not stop it (underruns allowed); 32768 frames x 4 and 512 x 4 play; 128 periods play,
129 are refused at the open.

**All as predicted [VERIFIED]; no stop and no kernel trouble in any.**

| id | result |
|---|---|
| E-1 | 1.99546 ms, 125.3/s, `0x0088`, 0 underruns |
| E-2 | 1.45125 ms, 172.7/s, `0x0088`, 0 underruns |
| E-3 | 1.33333 ms, 188.1/s, `0x0290`, 0 underruns |
| E-4 | 1 ms, `0x02a8`, 7 underruns in 6 s (6929 ms with the recoveries); B1's run had 5 |
| F-1 forced underrun | recovered |
| F-2 40 opens | 39 clean, one with one underrun (B1: 40 clean) |
| F-3 a, b, c under load | 0, 1, 1 underruns in 10 s |
| F-4 32768 x 4 / F-5 512 x 4 / F-6 128 periods | play, 0 underruns |
| F-7 129 periods | would not open |
| F-8 an ordinary stream after | plays |

## Listening on B2, recorded (`results/0040/listen2/`)

hiby-shell on B2, 3.5 mm; the log shows opens of 16 and 24 bit from 44.1 to 384 kHz, many switched
within a second or two. In what was recorded: **no `audio: FAST`, no `engine: MISMATCH`**, no failed
clock setting, no kernel trouble. (What was heard: to be filled in.)

### 24 bit 768 kHz files were skipped: a hiby-shell fault **[VERIFIED]**

Is `768000Hz-24bit.wav` skipped? It is, and it never reached the output:
its row in the card's index was marked unreadable. `dr_wav` refuses files over 384 000 Hz
(`DRWAV_MAX_SAMPLE_RATE`); hiby-shell marks a file it cannot open and skips it from then on, saying
nothing. **So the player never could play a 705.6 or 768 kHz WAV: every run at those rates before this
was the probe's silence.** Fixed in the source (limit 1 536 000; a test that fails at 705.6, 768 and
1536 k without it; a log line when a file is marked). Marks already made stay.
Not tried: whether such a file decodes and plays fast enough.

The file was then tried: skipped, with the installed (unmended) player. Decision for the
marks: forget them all. The mark moved from bit 0 to bit 1 (`FIDX_FLAG_UNREADABLE`), with a test that
an old mark is not honoured and a new one is. `tools/mktesttones.py` now also makes WAVs at 705.6 and
768 kHz (16, 24), 32 bit at 96, 192, 384 and 768 kHz, and 1411.2 and 1536 kHz (24). Ten were put on the
card in `hsh-tones-high/` (md5s compared; `768000Hz-24bit.wav` replaces a shorter one). All 26 WAVs of
a full run read to their ends on the host with the same reader and limit. Player build `be9fc2c8…`:
host and sanitizer selftests pass; **not yet on the device.**

### That build's device selftest ran the device out of memory: a fault of the tests

`be9fc2c8…` was killed at 602 ok (exit 137): the kernel's OOM killer took the selftest and then the
installed player (which `baselaunch` restarted). `/tmp`, which is memory, held 20 MB: the lyric test's
two minute-long WAVs of written zeros (`write_short_wav`; with the album test, three tests of this
session's made long ones). The helper now writes the header and extends the file, leaving a hole; a test
that a minute's file reads as a minute of silence and takes under 64 KB failed first. Rebooted (which
empties `/tmp`), B2 loaded again:

**`a019163f…`: 891 ok, 0 fail, 164 s; least memory available about 21 MB, `/tmp` at most 32 KB, no
OOM. Installed.** The lyric section's pause was about 30 s. So the long and uneven runs above (236 to
363 s, the 152 s pause on B1) were **[INFERRED]** the same shortage, not the drivers; one run since.

## Listening to the high rate files (B2, player `a019163f…`, 3.5 mm; by ear)

**Normal up to 384 kHz** (16 and 24 bit, and the 32 bit files, which go out as 24). **No sound at
705.6 kHz (16, 24) or above.** At the top rates the sound also broke up and hiby-shell offered to
pause. (Nothing was said of the earlier high sound.)

From the logs (`results/0040/listen3/`): every clock setting ended, 705.6 k `0x00a8` and 768 k
`0x02a8`; no `FAST`, no `MISMATCH`. By the count of the player's once-per-90112-frames lines, the
705.6 and 768 kHz files were written at about their pace (7.4-8.0 a second against 7.8-8.5 reckoned),
and the 1411.2 and 1536 kHz ones, halved on the way, at about nine tenths of theirs (14.3-15.5 against
15.7-17.0): **[INFERRED]** the one core does not keep up there, hence the breaking up. Rough figures.

**Why silent:** Cirrus gives the CS43198's PCM rates as up to **384 kHz**
([product page](https://cirrus.com/products/cs43198); from search results, the full datasheet was not
read). The clock chip and the DMA take 705.6 and 768 kHz; the converter is not rated for them
**[INFERRED]**. It fits the stock firmware's `/usr/resource/dac_out_more_than_384k_fail` = `1`. All
earlier runs at those rates were digital silence, which could not show it. **Not compared with the
stock module** by ear.

**With the datasheet stopping at 384 kHz, 384 was taken as the ceiling.** hiby-shell now
brings 705.6 and 768 kHz down by two and 1411.2 and 1536 by four (tests changed first and seen to
fail). The output's widths are the driver's two, 16 and 24 (in 32-bit words): 32-bit sources go out as
24, the low bits dropped after the volume, without dither. The kernel's side is unchanged and still
takes 768 kHz. Player build not yet on the device. Whether 1411.2/1536 kHz files keep up when
quartered is not tried.

**The player with the 384 kHz ceiling (`36d33ae3…`): device selftest on B2, 892 ok, 0 fail, 163 s, no
OOM. Installed** (the previous one kept as `hiby-shell.prev`). Files above 384 kHz have not been
listened to with it.
