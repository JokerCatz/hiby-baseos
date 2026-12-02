# 0038 — which buffer condition stops the device

- Date: 2026-11-28

## Answer (read this first; the parts below are in the order they were run)

**The stock audio driver `soc_aic.ko` takes the period size in frames where it needs bytes.** Its
playback timer is set to `(1000 * period / rate) / frame_bytes` whole milliseconds. When that comes to
**0** the device stops. That happens exactly when bytes a second / period frames is over 1000
(measured: 991 passed, 1002 stopped). Part 7 has the evidence: the code, a public replacement driver
with the same line, and the timer measured on the running device.

The interrupt rate found in Parts 3-6 is **the other effect of the same slip** (the cyclic DMA is
given the frame count as its length in bytes). It predicts the stops because it is the same number,
**not because the interrupts cause them**. Where the text below says that interrupts coming too often
stop the device, read it as what was known then. It is not the FPGA.
- Device: R3 Pro II, hiby-shell as frontend
- Operator: maintainer (at the power button; stops accepted), agent: Claude Code
- Follows: [0037](0037-high-rate-hang.md)
- Raw data: `measurements/results/0038/` (git-ignored)

## Why

0037 ends with a setting that works and two changes made at once. Knowing the
reason is better than carrying a margin nobody can explain: it may allow smaller buffers (less delay, a shorter
silence at a track's end) and it says what else must not be done.

## Part 0, first: try to knock the premise down

An objection to test first: the real cause may be something else, and then what has been built to avoid
it is wasted or wrong. And there is a hole: **0037's stops and passes were not made by the same
program.** E1 and E3 ran an earlier build of the probe; the ladder ran a later one, with the output's
opening rearranged, the depth rules and the mono period fix between them. By the code none of that
changes a stereo stream's buffer, but no run shows it. So 0037 has not shown that the buffer **alone**
turns a stop into a pass.

One build throughout, the two settings chosen only by the environment, each run from a clean boot,
24 bit 176.4 kHz stereo:

| run | setting |
|---|---|
| 0-1 | A, the old buffer (1024 x 8, starts on the first) |
| 0-2 | D, the new one (4096 x 8, starts when full) |
| 0-3 | A again |

| outcome | means | then |
|---|---|---|
| stop, pass, stop | in one build the buffer setting alone switches it: the buffer is causal | parts 1-4 |
| **A passes** | **0037's explanation is wrong** | stop; compare the older build and the state of the device; do not go on to B and C |
| A sometimes | something else is not held, or it is chance | find that first, count runs |
| D stops | the protection in the player is not safe either | back to the conservative limits (16 bit 192 kHz, 24 bit 96 kHz) and start again |

If the premise falls: the roomy buffer rule (`audio_buffer_for`) and `audio_finish()` may be unneeded
and are each in one place; the mono period fix stays (its own before and after: 46 underruns, 0); the
depth following the file is a feature and not part of this.

## Question

1. Is it the **period size**, the **start threshold**, either, or both?
2. Does an **underrun with small periods** at a high rate stop the device while a stream is running?
3. Where is the boundary for whichever matters?

## What was the same in every stop and every pass

Anything here could be part of the cause and has not been tested by being changed:

8 periods; stop threshold = whole buffer; 1024 frames handed over per write; `PCM_NORESTART`;
interleaved `writei`, not mmap; silence threshold 0; opened muted, route set first, unmuted (an
`amixer` run) 60 ms before the first write; route 2 (3.5 mm in); stereo; the same kernel and boot
image.

## Fixed for this experiment

24 bit **176.4 kHz** stereo (S24_LE, 1411 KB/s): stopped the old way (a selftest at 192 kHz and E3,
neither a clean run), passed the new way from a clean boot with a forced underrun. Its clock chip
value (`0x0088`) is one 16 bit uses without trouble. Eight periods throughout.

## Part 1: separate the two changes

| cell | period (frames) | starts at | buffer | known |
|---|---|---|---|---|
| A | 1024 (5.8 ms) | 1024: the first period | 8192 (46 ms) | old setting; stops (not yet from a clean boot at this rate) |
| **B** | 1024 | 8192: full | 8192 (46 ms) | unknown — the "fill every chunk first" idea |
| **C** | 4096 (23 ms) | 4096: the first period | 32768 (186 ms) | unknown |
| D | 4096 | 32768: full | 32768 (186 ms) | passes |

### Hypotheses and what each predicts (written before running)

| | idea | B | C |
|---|---|---|---|
| H1 | starting early: the stream has run dry before the starting write returns, and an underrun **at the start** stops it | pass | **stop** |
| H2 | the period is too short for the DMA path to be re-armed in time at this rate | **stop** | pass |
| H3 | either change is enough | pass | pass |
| H4 | both are needed | **stop** | **stop** |
| H5 | any underrun with **short periods** at a high rate stops it, at the start or later | pass if it never runs dry | stop or pass | 

H5 is told apart from H1 by part 2. The agent's guess is H1 or H5; it has guessed wrong twice here.
Against H1 alone: D survived a forced underrun, so an underrun as such is not fatal there. Against H2
alone: 16 bit 192 kHz runs 1024-frame periods at 187 interrupts a second, more than the 172 here
(but half the bytes in each).

### Order

After part 0: B, then C. Each from a clean boot (`adb reboot` if the one before did not stop; the
power button if it did).

## Part 2: an underrun while running

For every cell of part 1 that passes: the same, with nothing fed for 1000 ms after the first second
(`HSH_PROBE_STALL=1000`). For B this is the test of H5.

## Part 3: repeats

A fault at the start of a stream may not happen every time. A cell counts as **passing** only after
**20 opens in a row** (3 s the first, 1 s each after) and its part 2. With 20 of 20, a failure rate
above about 14 % is unlikely (95 %); it does not show the rate is nought. The report gives counts, not
"works".

## Part 4: the boundary

Only for what part 1 shows to matter, halving the distance between the stopping and the passing value,
each value through parts 2 and 3:

- if the **start threshold**: with 1024-frame periods, start at 4, then 2 or 6 periods (4096, 2048 or
  6144 frames);
- if the **period**: 2048 frames, then 1024 or 3072, with the passing kind of start;
- whichever it is, then the number of periods (8 → 4, the driver's least), and the same boundary at
  24 bit 384 kHz, to learn whether it goes by **time** or by **frames or bytes**: the answer decides
  how `audio_buffer_for` may be written.

## What counts

| outcome | means |
|---|---|
| **stop** | ADB does not answer within 15 s of the probe's time being up |
| **wedged** | device answers; writes return errors; `pdmad` does not move (see 0037). Reboot, record, not a pass |
| **fail** | device fine; the probe fails (refused, wrong pace, underruns without a stall) |
| **pass** | `PASS` in the probe's log, no underrun (except the forced one), `pdmad` moved |

## Recording

For each run: the probe's step log, synced before each step, with **the buffer the driver really gave**
(a run whose buffer is not the one asked is thrown out); kernel messages streamed to the host; the
DMA interrupt counts streamed to the host about five times a second, to see whether interrupts stop,
carry on or flood before the connection dies; after a stop, the card's logs read back.

One thing more, **needing the maintainer's approval** because it writes to `/sys`: set the indicator LED's
trigger to the kernel's `heartbeat`, if it offers it
(`echo heartbeat > /sys/class/leds/sgm31324-leds/trigger`; undone by a reboot, or by writing back
`battery-charging-blink-full-solid`). If the LED goes on beating after a stop, the kernel still runs
its timers and something narrower is stuck; if it freezes, the whole kernel has. It is read by eye.

## What this can and cannot find

It can find which setting brings the stop on and where the safe line is. It will **not** by itself
name the line of kernel code: so far a stop has left no oops and no warning. Seeing further would take
a serial console or the driver's source, neither of which is at hand.

## Safety

Digital silence only; 3.5 mm headphones in and **not worn**; the player not playing. Each stop needs
the power button and leaves the SD card not cleanly unmounted: check the card on a computer after
the series.

## Results

One build for every run (`md5 bd1fb427593d3b9ee8f7a69c29a9e045`, the installed player), 24 bit
176.4 kHz stereo, 3 s, 3.5 mm in and not worn, each from a fresh boot. The LED heartbeat was dropped:
the kernel has no such trigger. Every run logged the buffer the driver gave.

### Part 0

| run | setting | result | probe's last line | `pdmad` in the host's samples (~0.22 s apart) |
|---|---|---|---|---|
| 0-1 | A: 1024 x 8, starts at 1024 | **stopped** | `writing first 1024 frames` | 0 until the last sample, then 165; connection gone |
| 0-2 | D: 4096 x 8, starts at 32768 | **pass**, 2928 ms, 0 underruns | `PASS` | from 0, about 76 a sample (~345/s), 1023 in all |
| 0-3 | A again | **stopped** | (read after the power cycle) | 0 until the last sample, then **165 again** |

**Stop, pass, stop. [VERIFIED]** With one build, the buffer setting alone switches between the device
stopping and the stream running. The premise stands: the buffer settings are causal. It does not say
how.

Observed, not yet explained:
- In D a unit of `pdmad` goes with about 4 KB (1023 for 4.23 MB), at a steady pace.
- Both stops show 165 in the one sample after the start. That is more than twice what a sample holds
  at D's steady pace. **The timing of that sample cannot be trusted** (a machine going down may run
  the sampler late), but the same number twice is unlikely to be chance.
- In D the kernel logs the clock chip starting about 0.07 s after `cs43198_dai_prepare`; the stops
  show nothing from the clock chip after the prepare (the stream of kernel messages may lose its last
  lines).

### Part 1

| cell | period, start, whole buffer | result | probe's last line |
|---|---|---|---|
| B | 1024, when full, 46 ms | **stopped** | `first written` (the stream had not started: 1024 of 8192 queued) |
| C | 4096, on the first, 186 ms | pass, 2927 ms, 0 underruns | `PASS` |

B, like both A runs, showed `pdmad` 0 and then 165 in the last sample. B was predicted to pass by H1,
the agent's guess: **H1 is wrong.**

C parts 2 and 3: the forced underrun was recovered from (1 underrun, 3848 ms); **20 of 20** opens
passed with no underrun and the buffer as asked each time. C passes by the rules above: the start
threshold need not be full with 4096-frame periods.

**A fault in the design:** with the number of periods fixed at 8, B and C differ in the period **and**
in the whole buffer (46 and 186 ms). Cell E separates them.

#### Cell E (added after part 1; prediction written before running)

1024-frame periods, **32** of them, start on the first: A with only the count changed, the whole buffer
as long as C's.

| if the cause is | E |
|---|---|
| the period being too short (H2) | stops |
| the whole buffer being too short | passes |

**E stopped** (`pdmad` 0, then 165, as in A, B and the other A), from a clean boot.

### What parts 1 and E show

| cell | period | whole buffer | starts | result |
|---|---|---|---|---|
| A (x2) | 1024 | 46 ms | on the first | stopped |
| B | 1024 | 46 ms | full | stopped |
| E | 1024 | 186 ms | on the first | stopped |
| C (and 20 more, and an underrun) | 4096 | 186 ms | on the first | pass |
| D | 4096 | 186 ms | full | pass |

**[VERIFIED]** at 24 bit 176.4 kHz: **the period size decides it.** With 1024-frame periods the device
stops whatever the start threshold and whatever the whole buffer; with 4096 it runs, started either
way. Of the hypotheses written beforehand, **H2 matches every cell**; H1 (starting early) and H3 are
wrong; H4 is wrong (C passes); H5 cannot be the whole story, since B stopped before its stream was
due to start - or just after, which the probe's log does not tell apart.

So the "start only when full" half of `audio_buffer_for` is not what protects, at this format.

### Looking back at the 1024-frame results of 0037 (after the fact, not a prediction)

| format | bytes a period | period | result with 1024 |
|---|---|---|---|
| 16 bit 176.4 / 192 k | 4096 | 5.8 / 5.3 ms | passed |
| 24 bit 96 k | 8192 | 10.7 ms | passed |
| 24 bit 176.4 / 192 k | 8192 | 5.8 / 5.3 ms | stopped |
| 16 bit 352.8 / 384 k | 4096 | 2.9 / 2.7 ms | stopped |

Neither the period's time alone (5.3 ms both passes and stops) nor its bytes alone (4096 both) orders
these. Something of rate and period together does; part 4 has to find what.

#### Cell G (a further idea; prediction written before running)

The idea: the first chunk has to be full, later ones may be half of one or very little. Part of
that has data already: **every run, the passing ones too, hands the driver 1024 frames a write**, a
quarter of a 4096-frame period. B shows that filling everything before the start is not enough with
1024-frame periods. Not yet tried: starting before the **first period** is full.

G: 4096 x 8, start threshold **1024** (the stream starts on the first write, a quarter of a period).

| if | G |
|---|---|
| the first period must be full at the start (the idea) | stops |
| only the period size matters (what part 1 shows) | passes |

**G passed** (2924 ms, 0 underruns), recovered from the forced underrun (restarting on 1024 queued
again), and passed **20 of 20**. The first period need **not** be full when the stream starts. With
4096-frame periods every kind of start tried passes (a quarter period, one, all eight); with 1024
every kind tried stops (one period, all eight). **[VERIFIED]** at this format: it is the period the
stream is **configured** with, not how much is queued or handed over at a time.

#### Cell F (boundary, part 4): 2048 x 8, starts on the first

No prediction: the hypotheses do not say where the line is.

| cell (each: first run from a fresh boot, then the forced underrun, then 20 opens) | period | result | `pdmad` for the 3 s run |
|---|---|---|---|
| F | 2048 (11.6 ms, 16 KB) | **passes**: 3018 ms, underrun recovered, 20 / 20 | 2110 |
| H | 1536 (8.7 ms, 12 KB) | **passes**: 3041 ms, underrun recovered, 20 / 20 | 2855 |
| (C) | 4096 (23 ms, 32 KB) | passes | 1022 |
| (A, B, E) | 1024 (5.8 ms, 8 KB) | stops (4 of 4 runs) | - |

**At 24 bit 176.4 kHz the line lies between 1024 and 1536 frames.** Observed: `pdmad` grows about as
1 / period (some 8 a period for this width in 0037 and here), so shorter periods mean proportionally
more DMA interrupts or descriptors; at 1024 it would be some 1400 a second. Not shown to be the
cause: 16 bit 192 kHz with 1024-frame periods passes at a rate of about the same size by this reckoning.

## H7: how often the DMA interrupts (found after the fact; not yet tested)

**interrupts a second = bytes a second / period in frames.** (As if the driver cut each period into as
many pieces as a frame has bytes, so a piece is `period_frames` bytes.) Checked against twelve counted
3 s runs of 0037 and this report (three widths of period, 16 and 24 bit, 96 to 705.6 kHz): measured /
predicted between 0.94 and 1.04.

Ordered by it, every result so far falls on one side: **passes at 345-919 a second, stops at
1378-1500**. It orders what neither the rate, the period's time, its bytes nor its frames do (16 bit
192 kHz passes and 24 bit 192 kHz stops with the same 1024 frames).

It was found by looking at the results, so it counts for nothing until it predicts. **Written before
running:**

| id | run | by H7 | by "period under about 6-9 ms stops" | by "only high rates stop" |
|---|---|---|---|---|
| P-1 | 16 bit 384 kHz, period **2048** (5.3 ms) | 750/s: **passes** | stops (shorter than the 5.8 ms that stops) | no say |
| P-2 | 24 bit **96 kHz**, period **512** (5.3 ms, the least the driver takes) | 1500/s: **stops** | stops | passes |
| P-3 | 24 bit **44.1 kHz**, period 512 (11.6 ms) | 689/s: passes | passes | passes |

P-1 is the sharp one against time; P-2 is the sharp one against the rate: nothing at 96 kHz has ever
stopped. Not known whatever they show: why a high interrupt rate, if it is that, stops the machine
rather than only loading it.

### The predictions, run

| id | run | H7 said | result |
|---|---|---|---|
| P-1 | 16 bit 384 k, period 2048 (5.3 ms), 750/s | pass | **pass**: 3068 ms, underrun recovered, 20 / 20; `pdmad` 2424 (2250 reckoned, 1.08) |
| P-3 | 24 bit 44.1 k, period 512, 689/s | pass | **pass**: 3016 ms, underrun recovered, 20 / 20; `pdmad` 2134 (2067 reckoned, 1.03) |
| P-2 | 24 bit **96 k**, period 512, 1500/s | **stop** | **stopped**; `pdmad` 0, then 180 |

**All three as written.** P-1 rules out "a short period stops it" (5.3 ms ran; 5.8 ms had stopped).
P-2 rules out "it takes a high sample rate or much data": 24 bit 96 kHz, which had never stopped and
which passes with 1024-frame periods, stops with 512, and 44.1 kHz passes with that same period.

### The 165 and the 180

Earlier this was read as more interrupts in one sample than a steady stream would give, a hint of a
burst. **That was a wrong comparison** (against D's rate, a quarter of A's). Each stop's one non-zero
count, divided by that cell's own reckoned rate: 165 / 1378 = 0.120 s, 180 / 1500 = 0.120 s. The
counts are what the stream running **at its ordinary rate** for about 0.12 s would give, the host's
sample falling at the same moment after the start in each run. Nothing shows a burst; the machine goes
somewhere between that sample and the next, 0.2 s later.

## Conclusions

- **[VERIFIED]** What stops the device is a stream configured so that its DMA interrupts come too
  often: **bytes a second / period in frames** (the counted `pdmad` rate). Passes at every value
  tried up to **919 a second**; stops at every value tried from **1378** up. The line between is not
  narrowed.
- **[VERIFIED]** Not by itself: the sample rate, the bit depth, the data rate, the period's time or
  bytes or frames, the whole buffer's length, the start threshold, whether the first period is full,
  how much is handed over per write, an underrun, the SD card, the player, the clock chip's setting.
- **Not known:** why. A thousand-odd interrupts a second should be no load for this core, so the guess
  is a fault in how the kernel's DMA driver re-arms or acknowledges them (**not looked at**: no oops,
  no serial console, no source). Why the counted interrupts go as bytes / frames (a driver cutting a
  period into as many pieces as a frame has bytes would give it) is also only inferred.

### What this means for hiby-shell

- **The player as installed is inside the line**: its fastest is 750 a second (1024-frame periods at
  24 bit 96 k and 16 bit 192 k); its large periods give 188-375.
- The rule can be written as what it protects: **period in frames >= bytes a second / 750** (750 has
  hours of passes behind it; the line is somewhere above 919).
- **Starting only when full is not needed** (cells C, G; P-1 started on its first period). With it
  gone, `audio_slow_start()` and `audio_finish()` have no reason to be: **built for a cause that was
  not one.** Not removed yet at the time of writing.
- The ordinary case needed no more than this either: any stream the player or a tool opens has to
  satisfy the same rule, whatever the rate (P-2 is a 96 kHz one that does not).

## Part 5: the line with the core busy (next; predictions written before running)

Is this the FPGA's DMA interrupt limit? `pdmad` is on the **SoC's** own
interrupt controller (`INTC 4`), so the interrupts counted come from the X1600E side, **[INFERRED]**
from its DMA controller; the FPGA is downstream. One core (`nproc` = 1) takes every interrupt and
runs every program. Everything so far was measured idle, and the player plays with the core busy.

Load, started before the probe and left running through it: the effects bench (`--fxbench`, floating
point and memory) and a `dd` reading a large file from the card (card interrupts).

Ideas:
- **T1, a rate the hardware or driver cannot go beyond:** the line is the same busy or idle, and the
  same for any format.
- **T2, each interrupt must be dealt with before some deadline:** what delays that dealing moves the
  line **down** when the core or other interrupts are busy; near the line some opens pass and some
  stop.

| id | run (under load) | a second | T1 | T2 |
|---|---|---|---|---|
| L-1 | 24 bit 176.4 k, 4096 (control: the load itself) | 345 | pass | pass |
| L-2 | 24 bit 96 k, 1024: **the installed player's fastest** | 750 | pass | may stop |
| L-3 | 24 bit 176.4 k, 1536: the fastest that passed idle | 919 | pass | the likeliest to stop |

In that order; each from a fresh boot, with the 20 repeats (under load) and the forced underrun for
those that pass. A probe that merely underruns because the load starves it has **not** stopped the
device: it is recorded as such. If L-2 stops, the installed player's ordinary buffer is not safe and
has to change before anything else.

## Part 6: narrowing the line, idle

24 bit 176.4 kHz, so that only the period moves: **1280** (1103 a second) first; then 1152 (1225) if
it passes or 1408 (1002) if it stops, and once more between. Each pass through the 20 repeats: near a
line a fault may be a matter of chance, so counts are reported. Then the same rate a second at
24 bit 96 kHz (period = 768000 / that rate): T1 says it behaves the same.

(A limit in the size of a piece rather than their rate is already out: 24 bit 96 kHz passes with
pieces of 1024 bytes, which stop at 176.4.)

### Part 5, run

Load: `--fxbench` and a `dd` reading a large file from the card in a loop, started 3 s before the
probe; "core busy 100 %" in every run (`/proc/stat` over the probe's time), card interrupts about 30 a
second in a single run's window and several hundred a second early on (1665 in 5 s with no audio).

| id | setting | a second | first run | underrun | 20 opens |
|---|---|---|---|---|---|
| L-1 (control, one run only) | 24 bit 176.4 k, 4096 | 345 | pass, 3074 ms | - | - |
| L-2 | 24 bit 96 k, 1024: the installed player's fastest | 750 | pass, 3152 ms | recovered | 20 / 20, no underrun |
| L-3 | 24 bit 176.4 k, 1536: the fastest that passed idle | 919 | pass, 3175 ms | recovered | 20 / 20, no underrun |

Nothing stopped. **T2 gets no support** up to 919 a second under this load: the line has not come down
to it. That fits T1 but does not prove it: the load is user-space computing and card reads. **Not in
it:** Wi-Fi or Bluetooth traffic, card writes, the screen redrawing, long runs; a driver that holds
interrupts off for a while is what would matter, and none of these was provoked.

### Part 6, run (idle, 24 bit 176.4 kHz, each from a fresh boot)

| id | period | a second | result | `pdmad`, last sample | that / (a second) |
|---|---|---|---|---|---|
| (H) | 1536 | 919 | passes (all three tests) | | |
| N-1408 | 1408 | 1002 | **stopped** | 120 | 0.1198 s |
| N-1280 | 1280 | 1103 | **stopped** | 132 | 0.1197 s |
| (A) | 1024 | 1378 | stops | 165 | 0.1197 s |
| (P-2, at 96 kHz) | 512 | 1500 | stops | 180 | 0.1200 s |

**The line is between 919 and 1002 a second.** The last sample before each stop, divided by that
cell's reckoned rate, is the same 0.120 s in all four: the reckoning holds, and each stream ran at its
own rate up to the same moment of the host's sampling (which says nothing about the exact moment the
machine stops).

#### H8: one interrupt a millisecond (noticed after N-1408; prediction written before running)

1002 is just over a thousand. If the rule is "faster than one a millisecond stops":

| id | period | a second | H8 says |
|---|---|---|---|
| N-1424 | 1424 | **991** | passes |

If it stops, the line is under 991 and a thousand is not it. A pass here and the stop at 1002 would
put the line within 11 a second, around 1000; that would suggest something counted in milliseconds,
not show what.

**N-1424 passed all three** (3047 ms, no underrun; the forced one recovered; 20 / 20; `pdmad` 3073
against 2973 reckoned). H8 as written.

**The line is between 991 and 1002 DMA interrupts a second**, at 24 bit 176.4 kHz, idle. Within 1.1 %
of a thousand: one a millisecond. What counts in milliseconds there is not known; nothing of the
kernel's side has been seen. Passes at 991 are 22 opens, which does not make it a safe place to run:
the player's rule is 750.

## hiby-shell after this

`audio_buffer_for` now doubles the period until a stream interrupts no more than 750 times a second
(reckoned as for two channels) and starts on the first period; the start-when-full rule and the
silence it needed at a track's end are gone. A selftest holds every planned stream to 750. Host and
sanitizer selftests pass. **Still to run on the device:** its selftest, and a ladder of the player's
own buffers (no `HSH_PERIOD`) up to 24 bit 768 kHz, with and without load.

## Part 7: the stock driver's code

The question: is a value like this written somewhere in the base image or upstream?
`soc_aic.ko` (GPL, the same bytes on the device) was disassembled. Read from it **[STATIC]**:

- A high-resolution timer (`aic_hrtimer_callback`), not the DMA interrupt, calls
  `snd_pcm_period_elapsed`. Its interval is worked out in `aic_dma_pcm_hw_params` as
  `((1000 * P / rate) / frame_bytes)` whole milliseconds. `P` is read from offset 320 of
  `snd_pcm_hw_params`: **`PERIOD_SIZE`, in frames**. The arithmetic is right for the period in
  **bytes** (offset 332).
- The same `P` is given to the cyclic DMA as its period length **in bytes**: so the DMA interrupts
  every `P` bytes. That is the "bytes a second / period frames" found in Parts 3-4.
- Whenever the first gives under 1 ms it gives **0**: exactly when bytes a second / `P` is over 1000.
  A timer re-armed by nothing each time it fires would hold the one core in interrupt context
  **[INFERRED]**: no message, no power button but the long one.
- On the first stream after boot the driver first plays `aic_send_invalid_data_time_ms` = **120** ms
  of nothing (set by `/module_driver/soc_aic.sh`). The 0.120 s of interrupts counted before every
  stop is that.

Against the record: all ten distinct settings run give 0 for those that stopped and 1 or more for those
that passed; totals of `pdmad` agree with 3.12 s (3 s and the 120 ms) within 1 %.

### The check that costs no stop (prediction written before running)

`/proc/timer_list` shows the timer. While a **safe** stream plays, the times it is set to expire must
all lie a whole number of T apart, and never more than T ahead.

| id | stream | the period in time | T the code gives |
|---|---|---|---|
| V-1 | 16 bit 44.1 k, 4096 | 92.9 ms | **23 ms** |
| V-2 | 24 bit 96 k, 4096 | 42.7 ms | **5 ms** |
| V-3 | 24 bit 176.4 k, 4096 | 23.2 ms | **2 ms** |
| V-4 | 24 bit 176.4 k, 1536 | 8.7 ms | **1 ms** |

### The check, run

Silence, jacks empty, `/proc/timer_list` read 25 times during each stream. "Step" is the greatest
common divisor of the differences between the expiry times seen.

| id | T predicted | step seen | furthest ahead | stream |
|---|---|---|---|---|
| V-1 | 23 ms | **23 ms** | 21.6 ms | passed, 0 underruns |
| V-2 | 5 ms | **5 ms** | 4.2 ms | passed, 0 underruns |
| V-3 | 2 ms | **2 ms** | 1.5 ms | passed, 0 underruns |
| V-4 | 1 ms | **1 ms** | 0.9 ms | passed, 0 underruns |

**[VERIFIED]** the running driver's timer is what the code reads as. None of the four times is the
stream's period (92.9, 42.7, 23.2, 8.7 ms).

### The same line in public source

[edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) and
[Starnished66/hiby-custom-kernel](https://github.com/Starnished66/hiby-custom-kernel) (GPL-2.0) carry
`modules/soc_aic/soc_aic.c` (under `kit/` in the second; the two files are identical), described there
as a drop-in replacement for the vendor module. It has

```c
s->period_frames = params_period_size(params);
...
s->period_ns = s->period_frames * 1000 / aic_dev.rate / s->frame_bytes * 1000000;
```

with the comment "period_frames, the period size in frames, is also the DMA period in bytes; the timer
ticks every period_frames bytes' worth of audio, in whole milliseconds". No guard against 0 is in the
code read; no mention of a stop was seen. It also sets `.period_bytes_min = 0x1000`, the 4096-byte
floor of 0030. **It follows the vendor module, so a kernel built from it would be expected to stop the
same way** [INFERRED]. Ingenic's SDK, which that project names as its base, was not read: whether the
line comes from the chip maker is not known.

### What each earlier observation was

| seen | from the code |
|---|---|
| 991 a second passes, 1002 stops | `T` goes from 1 to 0 (at 24 bit 176.4 kHz: periods of 1412 frames up give 1) |
| interrupts = bytes a second / period frames | the DMA period is `period_frames` bytes |
| 0.120 s of interrupts before every stop | `aic_send_invalid_data_time_ms=120`: silence by DMA alone, on the first stream after boot. The stop comes after, when the timer is started |
| passing 3 s runs counted about 4 % more than reckoned | the same 120 ms |
| periods under 4096 bytes are refused or enlarged (0030) | `period_bytes_min` |

**Not observed:** the lock-up itself. That a timer of 0 holds the one core is [INFERRED]: the kernel
forwards an expired timer by its interval (raised to the timer's resolution, 1 ns here, in the
upstream 4.4 code, which was not checked against this kernel), so it would never get ahead of the
clock. No run since the cause was read has tried to stop the device.

### What follows

- hiby-shell's 750 rule keeps `T` at 1 or more for every stream it can open; its selftest now checks
  the driver's arithmetic too.
- **Any program that opens `hw:0,0` with small periods can stop the device**, `aplay` with its own
  choice of period included. A frontend or tool for HiBy BaseOS has to keep
  `period_frames * 1000 / rate >= frame_bytes`.
- Resampling upward does not help: at the same period it lowers `T`.
- A mended module would use `params_period_bytes` for both (and so interrupt 4 to 8 times less often
  in stereo). That means another kernel module on the device: not done, and it needs the maintainer's
  decision.

