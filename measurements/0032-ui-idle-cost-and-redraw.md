# 0032 — What the interface costs when nobody is touching it, and what each page and theme costs

- Date: 2026-09-23
- Device: R3 Pro II, hiby-mods v1.5 base + BaseOS overlay, SD 128 GB exFAT
- Session: UI profile (not in MEASUREMENT_PLAN.md; not part of the plan)
- Operator: none (the test device on a desk), agent: Claude Code over ADB
- Raw data: `hsh/measure.txt`, `hsh/strace.txt`, `hsh/strace2.txt` on the card (not committed)

## Setup
Nothing playing. The player page (the root) showing, midnight theme unless stated. Screen on
at backlight 60, or off via `idle_off_ms = 15000` with `dev_mode = 0`, `standby_ms = 0` for the
one run that needed it (prefs restored after). Measured from `/proc/<pid>/stat` (utime+stime,
100 Hz jiffies), `/proc/<pid>/status` (context switches, VmRSS), `/proc/interrupts`, and
`strace -c -f` for 15 s.

## Steps
1. Sample the running frontend for 60 s, screen on, then again screen off.
2. Stop baselaunch; start the frontend once per page with `HSH_TIMEPAGES=1 HSH_START=<page>`,
   read "page built in N ms" and VmRSS, for midnight and synth.
3. `HSH_DRAWBENCH=40` per theme: 40 forced full-screen redraws, mean time.
4. Change the main loop (see below), redeploy, repeat step 1 screen-on and the strace.

## Observations

### Idle, screen on, player page

| Build | CPU (jiffies / 60 s) | ctxt switches / s | poll() / s | Notes |
|---|---|---|---|---|
| Before | 427 (**7.1 %**) | 125 | - | loop slept at most 10 ms, drained 5 input fds each wake |
| poll()-driven wait | 125 (2.1 %) | 64 | 58 | wakes were LVGL's 16 ms refresh + pointer timers, drawing nothing |
| + timers parked while static | **60 (1.0 %)** | **5** | 3 | what remains: bar + engine 1 Hz ticks, six sysfs opens/s in hal_poll (openat ≈ 110 µs each) |

Screen off (MINIMAL), before any change: 2 jiffies / 60 s, 10 ctxt switches / s. The screen-off
branch was already right; the screen-on one was not.

### Page build time and resident size (first open, from a cold start)

| Page | midnight ms | synth ms | RSS midnight kB | RSS synth kB |
|---|---|---|---|---|
| player (root) | 6-8 | 7-8 | 2136 | 2716 |
| files | 79 | 82 | 2280 | 2952 |
| settings | 69 | 52 | 2196 | 2880 |
| about | 76 | 67 | 1920 | 2872 |
| hwtest | 37 | 36 | 1884 | 2940 |
| viz | 25 | 12 | 1720 | 2792 |
| queue / trackinfo / wifi / bluetooth / radio | 2-13 | 2-13 | ~1.8 MB | ~2.9 MB |

synth costs ~700 kB more resident: the wallpaper (675 kB RGB565) plus the default cover (288 kB),
both held for the life of the theme by design (hiby-shell/docs/EXTENDING.md).

### Full-screen redraw per theme (40 forced redraws, mean)

| Theme | ms / redraw | Why |
|---|---|---|
| midnight, neon | 16.8 | flat colour |
| paper | 17.2 | flat colour |
| bubble | 17.8 | picture, but rows draw no surface (frame) |
| aurora | 33.1 | `surface_opa = 84`: every card blends per pixel over the picture |
| synth | 33.1 | `surface_opa = 72` |

(The synth number is with the pre-`list_opa` binary; with `list_opa = 100` its list pages should
match bubble. Not re-measured.)

## Conclusions
- The single largest interface cost was the main loop's own wake-up rate, not any drawing: 7 % of
  the core with the screen on and nothing happening. Two changes took it to 1 %: sleep in `poll()`
  over the input fds until LVGL's next timer, and park LVGL's refresh and pointer timers while the
  screen is static (hiby-shell commits 2955ac1, eb1e4cf).
- Translucent cards cost 16 ms per full redraw on this panel, confirmed (0022 measured the same
  on aurora). That is the number behind `surface_opa` for the player and `list_opa` for lists.
- Page builds are all under 100 ms; `files`, `settings` and `about` are the three worth a look
  (index read, fourteen rows with choices, the licence text), none urgent.
- Screen-off idle was already essentially zero.

## Surprises / new questions
- The 1 Hz `hal_poll` opens six sysfs files a second (battery, charging, two jacks, ...). At
  ~110 µs an open that is small, but the jack switches could be watched instead of read (Q: does
  `/sys/class/switch/*/state` support poll() via sysfs_notify on this kernel?).
- `clock_gettime` is issued twice per call on this glibc (`clock_gettime64` then the 32-bit
  fallback), 760/s before the fix; LVGL reads the tick often. Cosmetic now.
- Hours per charge remains unmeasured; this session measured cost, not battery.
