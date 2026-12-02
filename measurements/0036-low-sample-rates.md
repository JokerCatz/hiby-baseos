# 0036 - the codec will not run below 32 kHz

2026-11-27. `head -c <4 s of zeros> /dev/zero | aplay -D hw:0,0 -t raw -f S16_LE -c 2 -r <rate>`,
timed with `/proc/uptime`, nothing in the jacks, output route 2. Silence only; no mixer writes.

| asked | 4 s of silence took | kernel log (`hbc3000_set_samplerate`) |
|---|---|---|
| 8000 | 0.92 s | `samplerate=8000 failed` |
| 11025 | 11.16 s | (last line above it: 8000 failed) |
| 16000 | 31.31 s, then `Input/output error` | `samplerate=16000 failed` |
| 22050 | 21.25 s, `Input/output error` | (last line: 16000 failed) |
| 24000 | 3.29 s | set to **32000** |
| 32000, 44100, 48000, 88200, 96000 | 4.29 s | set as asked |
| 176400, 192000 | 4.32 s | set as asked |

Below 32 kHz the stream runs on a wrong or left-over clock, or stalls. ALSA reports success at open.
This also explains a selftest write that did not return for 22 s with 8 kHz test files.

**In hiby-shell** (`core/resample.c`) such rates are now brought up to 44.1 or 48 kHz before the
codec. Timed through the player on the device: 3 s of silence at 8000, 16000, 22050 and 24000 Hz
each took 2.92-2.95 s, as 44100 does (the selftest repeats this). How it sounds has not been
listened to. Bluetooth and USB dongle outputs are not changed and were not measured.
