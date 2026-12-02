# Measurement plan

> Written when a `hibyctl` backend was planned; it was not built (see [HIBYCTL.md](HIBYCTL.md)).

Goal: turn every [STATIC]/[INFERRED] claim used by hibyctl into [VERIFIED], and answer OPEN_QUESTIONS.
Phase 1 = stock UI drives, probe observes (read-only). Phase 2 = we drive from the shell.

## Tools
`tools/probe/host/hprobe.sh` (host) pushes and runs `tools/probe/device/probe.sh` (device):

| Mode | Use |
|---|---|
| `check` | ADB up, arch mips, HiBy OS present |
| `snapshot <label>` | full static state → `measurements/results/<label>/` |
| `diff <a> <b>` | what changed between two states |
| `watch <s> [ms]` | timestamped changes of amixer, hw_params, codec regs, switches, while you operate the UI |
| `trace <s>` | `strace` of hiby_player (open/ioctl/write/exec) |
| `input <s>` | raw key/touch events |

## Test media (put on SD card under `/test/`)
Generate on the host with sox/ffmpeg. **Use −30 dBFS sine or silence**, never full scale:
- `sine1k_44k16.wav`, `_48k24`, `_96k24`, `_192k24`, `_384k32`, `_768k32`
- `silence_44k16.wav` (for pop detection with a recorder)
- DSD: `sine1k_dsd64.dsf`, `_dsd128`, `_dsd256`
- A short FLAC album with mixed rates (for gapless / rate-switch tests)

## Safety before any audio test
Headphones **off** the head (or unplugged, or a recorder/dummy load). Volume ≤ 10 unless measuring the volume curve,
which is read from registers, not by ear.

## Sessions

### M1 — Output ports & jack detection (Q-002, Q-005)
1. `snapshot m1_none` (nothing plugged).
2. Plug 3.5 mm → `snapshot m1_35`. Unplug. Plug 4.4 mm → `snapshot m1_44`.
3. In the stock UI set Line Out on 3.5 mm → `snapshot m1_lineout`. USB-C coax if a cable exists → `snapshot m1_spdif`.
4. `watch 30` while plugging/unplugging each jack.
5. `diff m1_none m1_35`, `diff m1_35 m1_44`, …
Record: switch node names/values, `Output Port Switch`, `Balance Lineout En` per state.

### M2 — Volume and gain (Q-003, Q-004, Q-018)
1. During playback (sine −30 dBFS, headphones off): `watch 90 100`, step volume 0→20 one step at a time, then 20→0.
2. Repeat at each gain setting (low/mid/high) at volume 10.
3. Change gain at a fixed volume.
Record: table of UI volume → Playback Volume value per gain. Compare with ot_devices.json tables.

### M3 — Sample-rate switching (Q-006, Q-010, Q-019)
1. Playlist: 44.1k → 48k → 96k → 192k → 384k → 44.1k.
2. `watch 60 50` and, in a second run, `trace 60`.
3. Optional: record line-out with an audio interface to see pops/clicks at transitions.
Record: hw_params sequence, what happens between close and open, timing gaps.

### M4 — DSD (Q-007)
1. Play DSD64/128/256 with the stock setting on each DSD mode option.
2. `snapshot` during each + `watch` while changing DSD gain.
Record: PCM format/rate in hw_params (DoP expects S32_LE at 176.4k/352.8k/705.6k), codec regs.

### M5 — Bluetooth (Q-015, Q-016)
1. `snapshot m5_off`; enable BT in UI → `snapshot m5_on`; pair a headset → `snapshot m5_conn`.
2. `trace 60` while connecting and while switching codec in the UI.
3. If available, receiver mode → `snapshot m5_sink` + trace.
Record: exact commands the stock player/sys_server run (from execve in trace), bluealsa PCM paths.

### M6 — Power (Q-013, Q-014)
1. `snapshot` at ~100 %, ~50 %, charging, not charging.
2. `trace 60` while screen-off → sleep → wake by power key (with a person at the device).
Record: power_supply fields, sleep sequence, wake sources.

### M7 — USB modes (Q-017)
1. `trace 60` while switching USB mode in the stock UI (storage ↔ DAC). **ADB will drop** in storage mode —
   run trace with a fixed duration, reconnect, then `pull`.
Record: script calls and gadget sysfs writes.

### M8 — Input & display (Q-009)
1. `input 40`: press every key once, short and long; touch; tap; swipe; headset remote if present.
2. `snapshot` includes `fbset -i` → record stride, bpp, virtual size (double buffering?).

## Recording
Copy [../measurements/TEMPLATE.md](../measurements/TEMPLATE.md) to `measurements/NNNN-<topic>.md`, fill it in,
update docs and OPEN_QUESTIONS in the same commit.
