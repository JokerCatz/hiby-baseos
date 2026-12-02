# 0010 — Output routing follows the jack, and volume never touches ALSA

> **Correction, 2026-12-01:** what this says about `Left/Right Playback Volume` being ignored does not hold:
> [0044](0044-the-dac-volume-works.md).

- Date: 2026-09-21
- Device: R3 Pro II, booted straight into the stock player with `strace` and the mixer poller running
- Operator: maintainer; plugged and unplugged 3.5 mm three times, played, changed volume up and down.
  **Headphones were plugged in but not worn**, as required before any audio test.
- Raw data: `measurements/results/0010/mixer.log`

## Output Port Switch follows the jack, two seconds behind

| Jack state | `Output Port Switch` |
|---|---|
| `headset=1` — 3.5 mm inserted | **2** |
| `headset=0` — nothing inserted | **4** |

Three insert/remove cycles, identical every time, and the order is always the same:

```
52.68  jacks -> headset=0
54.82  port  -> 4            2.1 s later
70.41  jacks -> headset=1
72.59  port  -> 2            2.2 s later
81.23  jacks -> headset=0
82.73  port  -> 4            1.5 s later
```

The kernel updates `/sys/class/switch/headset/state` immediately and **does nothing else**; the player
notices and re-routes about two seconds later. That delay is the player's, not the hardware's, and a
frontend can do better by watching the switch directly.

**Q-021 answered, 2026-09-21.** With a 4.4 mm headphone plugged in, each
value was listened to in turn from the Audio out page:

| value | what it is |
|---|---|
| 0 | not a route; opening the PCM on it reboots the device (measurements/0009) |
| 1 | **3.5 mm line out** - audible transient on switching; still respects the software volume |
| **2** | **3.5 mm headset** |
| **3** | **4.4 mm balanced** |
| 4 | **S/PDIF**, raw, over the USB-C SBU pins (A8/B8) - needs HiBy's Type-C-to-coaxial cable |
| 5, 6, 7 | **reboot the device**, tried one at a time with a jack inserted |

The names for 1 and 4 come from the hiby-modding community's `docs/r3proii/OUTPUT_MODES.md`, which
read them out of the stock binary (`FUN_00732a20`): `lineout`, `headset`, `balance`,
`analog_digital_switch_port (i2s to spdif)`. Our measured mapping agreed with it value for value,
which is the first independent confirmation this table has had. "4 = idle" was our guess and was
wrong - it is a real output, just one with nothing plugged into it.

Two things worth keeping beyond the mapping:

- **Switching the route is audible on 3.5 mm and silent on 4.4 mm.** It produces a loud transient in
  both ears even when only one channel carries samples, and it happens downstream of the software
  volume, so the volume setting has no say over it. It appears only on the first play after a change.
  `hal_audio_set_port()` writes the control every time even so. Returning early when it already read
  the right value was tried on 2026-09-21 and reverted: rewriting the same value is silent, and the
  early return was suspected - wrongly, as it turned out - of breaking playback. The real fault was
  elsewhere (measurements/0030). Stock sets the route when a jack changes and never again.
- **1 and 2 will not follow each other directly.** Every other pair is fine and going via 4 always
  works, so a refused change is retried through the idle route.

## Volume is not applied through ALSA. Confirmed twice - and both confirmations were blind

**Retracted 2026-09-21. The evidence below was gathered through a control that cannot be read.**

`Left/Right Playback Volume` (numid=1, numid=2) returns 0 to every read, whatever was last written:

    amixer cset numid=1 255  ->  cget numid=1 = 0
    amixer cset numid=1 128  ->  cget numid=1 = 0
    amixer cset numid=1 0    ->  cget numid=1 = 0

So a change log built by polling the mixer could never show these two moving, and "stock never writes
them" is a statement about our instrument, not about stock. The same goes for "the register itself
does nothing on this hardware", which was repeated in comments across the player for weeks.

What is now known: **writing these controls is what connects the analogue output.** The value does not
appear to matter much - the player is audible with 0 written - but a player that never writes them at
all is silent, however correct everything downstream of it is. That is the same behaviour as
`Output Port Switch` (measurements/0009: the driver arms the path on the write, not on the value), and
it was found the same way: by making the silent path do exactly what the audible path did, one line at
a time, until it made a sound. `hal_audio_enable(true)` is the flag that lets `hal_set_volume()` issue
the write, and the player had never called it - only the command-line test tools had, which is why
every tool could make a sound and the player could not (measurements/0030).

The original section follows, for the record.

## Volume is not applied through ALSA. Confirmed twice.

The volume was changed up and back down during playback. `Left/Right Playback Volume` **never
appears in the change log at all** — the only control that moved in the entire 150-second session was
the port switch, six times, matching the six jack events.

Combined with measurement 0009 (the control ignores writes, open or closed) and the absence of any
`write_reg_val` access in either trace, the stock player must be **scaling samples in software**.

For us that means the tables in measurement 0006 describe a control we cannot use, and
**there is no hardware attenuation anywhere in the path**. Whatever our audio layer writes to the PCM is
what the DAC converts. That is the whole hearing-safety risk, in one place, in our code.

## A behaviour worth copying

Observed: **unplugging the headphones keeps playback going; plugging them in pauses
it.** That is the opposite of most devices, and it is right for this one. There is no speaker, so
unplugging cannot leak sound into the room — but plugging in while something is already playing puts a
transducer on someone's head at whatever volume was set. Pausing on insert is the safe half of the pair,
and stock chose it deliberately.

Worth copying, and worth noting that our own frontend should pause on insert **before** it re-routes.

## Still open

- **Q-030** narrows to "where in software": the player's own mixing, or a vendor library. Answering it
  exactly matters less now — what matters is that we own the scaling and therefore the risk.
- Mapping the remaining port values is now on the critical path (**Q-021**, P1).
