# 0020 — it actually makes a sound, and keeps doing it

- Date: 2026-09-21
- Device: R3 Pro II, **both jacks empty** (`/sys/class/switch/{headset,balance}/state` = 0), volume 8/100
- Why: everything until now could say "playing" without a single frame leaving the building. The
  position moves either way. This is the difference between the program's opinion of itself and what
  the hardware accepted.

## Safety, enforced rather than remembered

hiby-baseos/CLAUDE.md rule 2 says to ask for headphones to be unplugged before an audio test. The test modes
(`--audioverify`, `--sinktest`, `--soak`) **read the two jack switches and refuse if either is
non-zero**. That is stronger than asking: it cannot be forgotten, and it is checked at the moment of
the test rather than at the start of a session. Volume is clamped to 15; the stock warn levels are 34
headset and 28 balance.

## Ten seconds, to see whether anything comes out

```
  t= 2s  frames=55296   writes=27   errors=0
  t=10s  frames=407552  writes=199  errors=0
total 409600 frames, 200 writes, 0 errors -> 9.3 s of audio at 44100 Hz
```

9.3 s of audio in 10 s of wall clock: the missing 0.7 s is the open plus the 372 ms still sitting in
the device buffer. The DAC is consuming at exactly its own rate, which means the blocking-write pacing
in `audio_pcm.c` is doing its job and nothing is being pushed or starved.

## Fifteen minutes, to see whether it drifts

```
  15s  rss 1812 kB  frames 662k      err 0
 450s  rss  940 kB  frames 19.9M     err 0
 900s  rss  944 kB  frames 39.7M     err 0
rss 1688 -> 944 kB (-744) over 900 s, 7 track changes
audio: 39701988 frames, 19390 writes, 0 errors
```

**Zero write errors in 19390 writes.** 39701988 frames over 900 s is 44113 frames per second against a
nominal 44100 - a drift of 0.03 %, which is the measurement interval, not the clock.

Resident memory *fell* by 744 kB while playing and then sat within 4 kB for twelve minutes. Seven track
changes, each opening a file, reading tags, resolving the next path from the index and looking for cover
art, and not one of them left anything behind.

## The Bluetooth route, carrying real audio

The Bluetooth output is an `aplay` child taking PCM on stdin, because BlueALSA is a libasound plugin
and tinyalsa cannot load plugins (measurements/0018). Pointing that same path at `hw:0,0` tests
everything except the radio - the fork, the pipe, the pacing and the teardown - with sound coming out
of the real DAC:

```
jacks empty, routing through aplay -D hw:0,0 at volume 8
  t= 8s  frames=372736 (+43008)  errors=0  route=hw:0,0
total 374784 frames, 0 errors
```

Same ~44100 frames per second through a pipe as through tinyalsa directly. A full pipe is what paces
the writer, exactly as a full ALSA buffer is. So the Bluetooth path is proven end to end apart from the
link itself.

## What is still not tested

The Bluetooth link. That needs a speaker to pair with, and pairing changes persistent state on that
speaker, so it waits for a person and for a sink they may pair.
