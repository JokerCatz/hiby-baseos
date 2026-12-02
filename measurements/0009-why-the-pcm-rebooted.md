# 0009 — Why opening the PCM rebooted the device, and how to open it safely

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image
- Method: booted straight into the stock player under `strace` **and** a mixer poller, then reproduced
  the one difference by hand. Digital silence only, both jacks confirmed empty throughout.
- Raw data: `measurements/results/0009/{stock-trace.log,mixer.log}`

## The answer

**`Output Port Switch` must be set to a valid route before `hw:0,0` is opened.** At its power-on value
of **0** the PCM open takes the device down: three reboots, every one of them with the control at 0.
With it at **4**, the same command runs to completion and returns 0.

```
364.33 start port=4 jacks=00
       Playing raw data 'stdin' : Signed 16 bit Little Endian, Rate 44100 Hz, Stereo
369.67 aplay done rc=0
```

## How it was found

`strace` shows the stock player making exactly four `SNDRV_CTL_IOCTL_ELEM_WRITE` calls but not what they
write, because the argument is a pointer. Polling `amixer contents` from a second process shows the
effect instead of the call. Correlating the two by uptime:

| uptime | event |
|---|---|
| 8.4 / 8.5 / 8.8 s | three `ELEM_WRITE`s — **no observed change**, so they rewrite existing values |
| 30.6 s | PCM opened, `HW_REFINE`, closed — a capability probe |
| **30.7 s** | **fourth `ELEM_WRITE`** |
| 31.19 s | poller sees `Output Port Switch` go **0 → 4** |
| 31.8 s | PCM opened for real |

One control, one write, one second before the open. Everything else in the mixer stayed where it was.

## What port 4 is

Unknown, and it was set with nothing plugged in. `ot_devices.json` lists seven ports with priorities —
usb 7, a2dp 6, balance 5, headset 3, lineout 2, spdif 1, default 0 — and 4 is not among them, so the
priority field is not the control value. Mapping the eight values of `Output Port Switch` to physical
outputs is **Q-021** and needs the 4.4 mm cable and line-out (H-1, H-2).

What matters for now: 0 is not a route, and opening the PCM on it is fatal.

## Second finding: the ALSA volume control does nothing

`Left/Right Playback Volume` reads 0 and **ignores writes**, with the stream closed *and* with it open:

```
closed:  write 200 -> reads 0
open:    write 200 -> reads 0 ;  write 255 -> reads 0
```

The stock player never wrote it either: across a full boot, browse, play, pause and track change, the
poller recorded exactly one mixer change in the whole session, and it was the port switch.

So **volume is not applied through ALSA on this device.** The likely place is software scaling in the
player, which fits `SET_HW_SW_VOL_BOTH = 1` and the `SW` curve in measurement 0006; the other candidate
is the write-only codec sysfs, which the stock player did not touch during this session either.

This matters for safety. With no hardware attenuation in the path, **a bug in our sample scaling is
full-scale output**, and measurement 0006's tables lose their backstop. Any audio layer we write must
scale samples itself and must never be able to write unscaled ones.

## Rules that change

Safety rule 4b can be relaxed, but only into a precondition, not a free hand:

> `hw:0,0` may be opened **only after** `Output Port Switch` has been set to a non-zero route, and only
> with digital silence until the port mapping is known.

## Next, and still safe

Boot to stock with the mixer poller and **change the volume during playback**. If the ALSA control moves,
this section is wrong. If it does not, volume is software and our audio layer owns the whole risk.
