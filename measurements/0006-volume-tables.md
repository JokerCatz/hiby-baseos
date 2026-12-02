# 0006 — Volume tables, gain and the safety caps

- Date: 2026-09-21
- Source: stock rootfs `/usr/resource/ot_devices.json` and `/usr/resource/config.json` (Jan 2026 build)
- Method: read from the extracted image. **[STATIC]** — no sound was produced and nothing was written.
- Why now: `hal_set_volume` refuses to touch the codec until these numbers exist. This is that blocker.

## The trap, first

`Left/Right Playback Volume` (numid 1 and 2, range 0–255) is **attenuation, not loudness**:

| UI volume | register |
|---|---|
| 0 | **255** = silent |
| 100 | **0** = full scale |

Anyone who assumes "0 is quiet, 255 is loud" and writes 255 gets silence — harmless. Anyone who writes
**0 meaning "zero volume" gets full scale into whatever is plugged in.** On a 4.4 mm balanced output
rated around 480 mW that is a hearing injury, not a bug report. Any code that sets this control must go
through a table lookup, never a raw number, and must clamp before it writes.

## Safety caps [VERIFIED from config.json]

`vol_warn_enable = 1`

| Port | warn (UI) | lock (UI) |
|---|---|---|
| headset (3.5 mm) | 34 | 55 |
| balance (4.4 mm) | 28 | 43 |

In register terms, per gain table:

| Cap | UI | HDB | MDB | LDB | SW trim |
|---|---|---|---|---|---|
| 3.5 mm warn | 34 | 76 | 88 | 100 | −1.98 dB |
| 3.5 mm lock | 55 | 45 | 57 | 69 | −1.35 dB |
| 4.4 mm warn | 28 | 88 | 100 | 112 | −2.20 dB |
| 4.4 mm lock | 43 | 58 | 70 | 82 | −1.71 dB |

Remember the inversion: a **lower** register number is **louder**, so a cap is a *floor* on the register
value, not a ceiling.

## Volume tables

`VOLUMES[0]` is `HW` — the codec register, three gain curves of 101 entries each (UI 0–100):

| Gain | UI 0 | UI 50 | UI 100 |
|---|---|---|---|
| `HDB` (high) | 255 | 50 | **0** |
| `MDB` (mid) | 255 | 62 | 12 |
| `LDB` (low) | 255 | 74 | 24 |

All three start at silence and differ only in how far down they let the attenuation go: high gain reaches
full scale, low gain stops 24 steps short. **Gain on this device is a choice of curve**, which is most of
Q-004 — what remains is confirming no analog or GPIO stage moves as well.

HDB sampled: UI 0→255, 5→142, 10→124, 20→104, 30→84, 40→64, 50→50, 60→40, 70→30, 80→20, 90→10, 100→0.
Roughly linear above UI 20, steep below it.

`VOLUMES[1]` is `SW` — one curve in hundredths of a dB, −15.00 dB at UI 0 rising to 0.00 dB at UI 100.
It is non-zero across UI 0–99 and zero at 100, so it is a fine trim that matters most where the hardware
steps are coarse. `SET_HW_SW_VOL_BOTH = 1`, so stock applies both.

`DSDGain`: 7 steps, `[0, -2, -4, -6, -8, -10, -12]` dB — **Q-007**, a 0 to −12 dB attenuation in 2 dB steps.

## Outputs

`LO_VOLUME_INDEX = 100` — line out runs at UI index 100, i.e. fixed full scale, volume control bypassed.
That is the other half of **Q-018**.

`A2DP_FIXED_GAIN = 1` — Bluetooth output uses a fixed gain; volume is the sink's problem.

| `DEVICES[n]` | Name | Card / device | Sample rates |
|---|---|---|---|
| 0 | `analog` | card 0 | 32k, 44.1k, 48k, 88.2k, 96k, 176.4k, 192k, 352.8k, 384k, 705.6k, **768k** |
| 1 | `digital` | card 0, **device 1** | 44.1k–192k |
| 2 | `usb` | card 3 | — |
| 3 | `a2dp` | — | 44.1k–192k |

**Q-023 answered:** PCM device 1, the one that showed up as `snd-soc-dummy-dai-1` in measurement 0001, is
the **digital (S/PDIF) output**. Card 3 only exists in USB DAC mode.

DSD on analog: `AnalogDsdD2p`, `AnalogDsdDop` and `AnalogDsdNative` are **all `dop`**. Whatever the UI
offers, the analog path is DoP; there is no native DSD here. `DSDMode = 1`.

`WriteDelay = 30` and `CloseDelay = 30` on every device — uniform, units still unknown (**Q-010**).

## What this unblocks

`hibyctl audio volume` and `hal_set_volume` can now be written safely (the plan as of this date;
`hibyctl` was never built, and the limits that apply now are in docs/SAFETY_AND_RECOVERY.md):

1. Take a UI number 0–100.
2. Clamp it to the lock level for the **current port** — and require an explicit override above warn.
3. Look up the register value in the table for the **current gain**, and write that.
4. Never expose the raw 0–255 control to a frontend.

Still [STATIC]: none of this has been heard. Before any of it drives a real output, the first audio
session has to happen with headphones off the head (H-4), starting at UI volume ≤ 10.
