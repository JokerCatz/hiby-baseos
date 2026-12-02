# 0025 — AAC stations, and the bug that only AAC could find

> **Correction (0034):** the CPU does have a hardware FPU; the "no FPU" reading here is wrong.

- Date: 2026-09-21
- Device: R3 Pro II
- Why: measurement 0024 left AAC stations unplayable (Q-053). A large share of internet radio is
  HE-AAC, so this is most of what "internet radio" means outside SomaFM.
- Agent: Claude Code.

## It is a module, so it costs nothing to anyone who does not want it

`hsh-mod-aac` is **962,396 bytes on the card and 0 bytes in the image**. libfaad2 2.11.2, built
`FIXED_POINT`, wrapped in the module protocol that already existed for chip music.

Fixed point is not a preference on this CPU. `/proc/cpuinfo` says `FPU V0.0` - there is no floating
point unit - so the float build would be software emulation for every sample of every frame.

| | |
|---|---|
| decode correctness vs ffmpeg | **correlation 0.9996** (2048-frame offset, which is the SBR delay) |
| module CPU, device | **~9.4 % of one core** (356 ticks over 38 s) |
| player CPU alongside it | 0.5 % - it only moves bytes and writes to the DAC |
| module RSS | 1156 kB |
| player RSS | 1620 kB, steady |
| 40 s station on the device | ratio 1.006, 434 writes, **0 errors**, 0 reconnects |

So an AAC station costs about twice an MP3 one (0024: 4.9 %) and is still nowhere near a problem.

## HE-AAC decides its own sample rate, after the fact

The other modules know their format from the file header. This one cannot: HE-AAC carries a half-rate
base layer and reconstructs the top octave from it, so a station whose ADTS header says 22050 Hz
produces 44100 Hz audio. The module therefore decodes a frame **before** emitting the `HSHM` header,
because the header has to describe what comes out.

## The bug: EINTR, and why only AAC found it

Every AAC station "hung up" about a second after connecting. The module looked guilty - it was the new
thing - and it was not: fed from `curl` it decoded the same station for 64 seconds without complaint.

The trace said `connection ended after 41577 bytes (Interrupted system call)`.

`recv()` returned `EINTR`, and the reader thread was treating any non-positive return as the connection
ending. Playing through a **module means a child process**, a child process means `SIGCHLD`, and
`SIGCHLD` interrupts a blocking `recv`. MP3 decodes in-process, forks nothing, and therefore never
raised a signal - which is why sixty seconds of MP3 and every file on the card had been clean.

It presented as a broken decoder and was a broken socket loop. Every `recv`, `send` and `read` in
`stream.c` now retries on `EINTR`.

Two things worth keeping from this:

- **A bug that only appears with a child process is a signals bug until proven otherwise.**
- The one-line trace on reconnect earned its place. Without it this was "AAC does not work".

## Resync has to be measured in bytes, not attempts

The module's first version gave up after 64 consecutive bad frames, which sounds generous. It is not:
recovering from a discontinuity means stepping through a frame's worth of bytes looking for the ADTS
sync word, a frame is several hundred bytes, so 64 attempts was a fraction of one frame. Any real
interruption killed the module. The budget is now 256 KB of skipped bytes, and the decoder is
reinitialised at the sync word it finds, because its carried-over state describes a stream that no
longer exists.

## Conclusions

- AAC stations work, at about twice the CPU of MP3 and none of the ROM.
- Installing the module also makes `.aac` files on the card appear in the library - the same
  extension-claiming path as every other module.
- Q-053 answered.

## Surprises / new questions

- **Q-055** A station that genuinely changes sample rate mid-stream ends playback, because the DAC was
  opened for what the first frame said. Reopening the output mid-station is possible - the engine
  already does it for Bluetooth - but nothing has been seen doing this, so it is written down rather
  than built.
