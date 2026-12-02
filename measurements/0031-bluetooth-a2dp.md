# 0031 - A2DP works; the system's own ALSA definition for it does not

2026-09-21, with a pair of iQOO TWS 1 earbuds. Answers Q-056.

## What works

Power on, scan, pair, connect and play, across a chip power cycle and across reboots. BlueZ
reconnects the earbuds by itself at boot. The daemon's view of a healthy link:

    Transport: A2DP-source     Mode: sink
    Format: S16_LE             Channels: 2        Sampling: 48000 Hz
    Available codecs: SBC AAC  Selected codec: AAC
    Volume: L: 127 R: 127

`bluealsa-cli` is on the device and is the quickest way to see all of that: `list-pcms`, then
`info <path>`. `Running: true` while audio is flowing is the A2DP equivalent of counting delivered
DMA periods on the built-in DAC (measurements/0030) - a number that a silent path cannot fake.

## What does not work: `pcm.bluealsa`

The firmware ships `/etc/alsa/conf.d/20-bluealsa.conf`, and the PCM it defines fails for every rate,
including the one the sink had just negotiated:

    aplay -D bluealsa:DEV=XX:XX:XX:XX:XX:XX,PROFILE=a2dp tone48000.wav
    aplay: set_params:1405: Unable to install hw params:

44100, 16000 and 48000 all fail the same way, with or without `SRV`, with explicit period and buffer
sizes, and with the bare name `bluealsa`. There is no error message beyond the parameter dump.

The plugin underneath it is fine. Declared directly, with no extra parameters:

    pcm.btraw { type bluealsa  device "XX:XX:XX:XX:XX:XX"  profile "a2dp"  service "org.bluealsa" }

it reports exactly what the sink offers -

    FORMAT: S16_LE   CHANNELS: 2   RATE: 48000
    PERIOD_SIZE: [480 262144]   PERIODS: [2 1024]

- and plays, audibly. Wrapping *that* in our own `plug` also works, and resamples: a 44.1 kHz file
plays through a 48 kHz sink.

The difference is the parameters the vendor's definition passes to the slave: `codec`, `volume` and
`softvol`. This plugin build does not take them. (`bluealsa-cli codec <path> SBC` also fails, with
`Input/output error`, and drops the transport until the device reconnects - so codec selection is
broken in the same area.)

The player therefore carries `package/asound.conf` and points the aplay it forks at it with
`ALSA_CONFIG_PATH`. Nothing else on the device is affected, and the file includes the system
configuration anyway.

## What it costs

Playing a 44.1 kHz FLAC to the earbuds, measured with `top`:

| | CPU |
|---|---|
| `hiby-shell` - decode, volume, UI | 15 % |
| `bluealsa` - AAC encode | 12 % |
| `aplay` - 44.1 -> 48 kHz resample | **1 %** |
| total | ~28 %, 70 % idle |

The resampling is almost free. The cost of Bluetooth on this device is the AAC encoder, and SBC would
presumably be cheaper - but the codec cannot currently be changed (above). `MemAvailable` stayed at
about 30 MB.

## Two traps worth keeping

- **A dead aplay still has a writable pipe.** `audio_bt_open()` forked aplay and called that an open.
  When the sink refused the rate, aplay exited immediately, and with SIGPIPE ignored every write after
  that succeeded into a pipe nobody was reading. The player reported that it was playing; a whole
  album went into it. It now waits 150 ms and checks the child is alive.
- **Losing Bluetooth must not mean losing the music.** When the sink would not open, the player went
  silent on *both* outputs - the wired one because the route had moved away from it. A Bluetooth sink
  that will not open is a reason to stop using Bluetooth for that track, not a reason to play nothing.

## The remote, and the two volumes

BlueZ creates a second input node when a headset connects - `iQOO TWS 1 (AVRCP)`, `/dev/input/event4`
here - and the earbuds' gestures arrive on it as ordinary key codes: one tap KEY_PLAYPAUSE, two taps
KEY_NEXTSONG. Anything that scans `/dev/input` once at startup will never see it. The player now
watches the directory with inotify and opens what appears, which is one file descriptor and no polling.

Volume is not on that node. The earbuds' volume buttons set the A2DP volume over AVRCP, BlueALSA
applies it inside the stream, and nothing reaches the player at all - so the headset's buttons and the
player's own volume are two independent attenuations that both work and neither knows about the other.
That is not a fault, but it needs saying on screen, because a number that does not move when the
headset gets louder looks like a broken control.

Pause is expensive on this path. Closing an A2DP output stops an aplay that waits for its buffer to
drain, and reopening spawns a process and restarts the stream: about a second each way, which is
plainly audible as lag on a tap-to-pause. The player now holds a Bluetooth output for eight seconds
after playback stops. Held, not kept - a paused A2DP stream is still sending silence over the air.

## Open

- **Q-058** Codec selection fails (`bluealsa-cli codec ... SBC` -> EIO) and takes the transport with
  it. SBC would probably cost less CPU than AAC; worth another look if battery life while streaming
  matters.
- **Q-059** Only one output at a time, and Bluetooth wins whenever a device is connected, even with a
  jack inserted. That is a defensible default and not a choice the owner can currently make.
- **Q-060** Two volumes. The headset's AVRCP volume and the player's software scale are independent.
  The honest fix is for the player's volume keys to drive the sink's volume while Bluetooth is the
  output, so there is one control - but `bluealsa-cli volume` is a fork per change and key autorepeat
  would fork ten times a second, so it needs coalescing before it is worth doing.
- **Q-061** Pairing state can go bad: the earbuds appeared under their address, refused to connect
  several times, and came back correctly after a reboot. Not reproduced deliberately. `Trusted` was
  not being set at the time, which is now fixed and may have been the whole of it.
