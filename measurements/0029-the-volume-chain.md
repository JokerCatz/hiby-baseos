# 0029 — seven reasons a player that measured perfect made no sound

> **Correction, 2026-12-01:** what this says about `Left/Right Playback Volume` being ignored does not hold:
> [0044](0044-the-dac-volume-works.md).

- Date: 2026-09-21
- Device: R3 Pro II, 3.5 mm and 4.4 mm headphones
- Why: with a headphone plugged into a player that had passed every audio test ever written for it,
  pressing play produced no sound.
- Agent: Claude Code. Every fault below was found by a person listening and reporting what was
  heard; none of them were visible from the host.

## How a silent player passes its tests

Everything measurable was correct, and it stayed correct through hours of looking:

| checked | result |
|---|---|
| PCM opens | yes |
| frames accepted | 88200 in exactly 2000 ms - the hardware was consuming them at 44100 Hz |
| write errors | none |
| device opened | `hw:0,0`, the same string the stock player contains |
| format | S16_LE, which `--pcminfo` confirms the DAC advertises |
| mixer state | **identical** to stock's while stock was audible |
| hardware mute lines, DAC power | unasserted, powered |
| I2S clock and data | toggling |

**Measurement 0020 - "39.7M frames, zero errors, fifteen minutes" - is a true statement about frames
accepted by a PCM, and says nothing whatever about sound.** Every audio test until now ran with the
jacks empty, because `hwtest` refuses to enable output otherwise. The one thing never tested was the
only thing that mattered.

## The seven

1. **`audio_set_volume()` was never called.** `audio_write()` scales every sample by what it computes;
   the volume keys, the settings slider and the saved preference all called `hal_set_volume()`, which
   writes a codec register this hardware ignores. The scale stayed 0. Everything written to the PCM
   was silence.

2. **Routes 1 and 2 refuse to follow each other.** The write is accepted, the control keeps its old
   value, and only the readback disagrees. Asking for the 3.5 mm route from a control sitting at 1
   silently did nothing. Every other pair is fine and going via 4 always works.

3. **The test tone produced audio at exactly real time.** `audio_write()` blocks when the device buffer
   is full, that blocking delayed the timer doing the writing, and the producer ran slightly slower
   than the consumer. The device played its 372 ms and starved - a short burst, then silence.

4. **The ceiling was the warn level, not the lock level.** docs/SAFETY_AND_RECOVERY.md said at the time to
   enforce *lock* and ask above *warn* (its policy now is in its "Hearing" section).
   Clamping at warn is stricter, and made the maximum -40 dB.

5. **The volume curve was invented and wrong by 38 dB.** This is the root cause. `scale_for()` mapped
   0..100 onto -60..0 dB. The device ships its own curve in `ot_devices.json`, in hundredths of a dB,
   and it spans about **-15 dB to 0** across the same range:

   | volume | vendor | ours |
   |---|---|---|
   | 1 | -12.0 dB | -59.4 dB |
   | 34 (headset warn) | **-1.98 dB** | -40.0 dB |
   | 55 (lock) | -1.35 dB | -27.0 dB |

   The warn level is where it is *because* the vendor's curve is nearly at full output by then. Our
   loudest possible setting was quieter than stock's quietest.

6. **Rewriting the route clicked.** The engine sets the route on every open; when it already holds the
   value asked for, writing it again produces a transient. It now returns early, which is what stock
   does - it sets the route when a jack changes and never again.

7. **Stopping a stream left the converter holding its last sample.** The next time an amplifier was
   connected, that level arrived as a step. Forty-six milliseconds of zeros before the close fixes it.

## The method that found it

Hours went into checking our own layers, and every one of them was correct. What broke it open was
**booting the stock player on the same hardware and watching what it did** - `baselaunch` has
`[launch] default = stock` and a mixer logger for exactly this. Stock played, audibly, and its log
said:

```
28.44  numid=9  Output Port Switch  0 -> 2
```

One control, once. Nothing else, for the whole session. So stock was doing what we were doing, and the
only remaining difference was the amplitude of the samples - which pointed straight at the curve.

**When every layer measures correct and the result is still wrong, stop measuring your own layers and
find something that works.** The difference between it and you is the answer, and it is usually one
thing.

## Clicks, and the one that cannot be muted

Switching `Output Port Switch` is audible on 3.5 mm and silent on 4.4 mm. It is downstream of the
software volume, so no volume setting contains it, and it cannot be muted: neither `Mute Output` nor
`Soft Mute` touches the two hardware mute lines (`PO_BAL_MUTE`, `LO_PO_MUTE`), and those are owned by a
driver and refuse `/sys/class/gpio/export`.

Mapped by ear, one transition at a time:

- **Entering route 4 clicks. Leaving it does not.**
- 1 to 2 clicks because it cannot be done directly and the retry goes via 4.

Since route 4 means "nothing is plugged in", the fix is to stop selecting it while something is: with
the jacks empty the route stays where it is. Inserting, removing and swapping headphones are then all
silent, confirmed by exchanging the two jacks repeatedly.

## Still open

**Volume 34 is about right and 55 is barely louder** - the vendor's software curve is saturated near
the top, spanning 15 dB in total. Stock has a second path to the codec's own volume (`ot_devices.json`
carries a hardware table and `SET_HW_SW_VOL_BOTH: 1`), but the ALSA controls for it accept writes and
ignore them, and stock never writes them either. **Q-064**: where does the coarse volume actually
happen on this device?

## Conclusions

- The player makes a sound, on both jacks, with the channels the right way round and no clicks in
  ordinary use.
- Q-021 answered along the way: route 3 is the 4.4 mm balanced output (measurements/0010).
- A test that runs with the jacks empty is not an audio test. `hwtest` now has an Audio out page that
  plays a tone at a chosen volume into a chosen route, because the only instrument that could have
  caught any of this is a person with a headphone on.
