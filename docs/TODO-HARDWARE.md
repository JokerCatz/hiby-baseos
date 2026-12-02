# Hardware TODO — things blocked on physical access

Written 2026-09-21. Everything here needs a person at the device and a specific cable, jack or condition;
nothing can be closed over ADB alone.

| # | Needs | Blocks | Note |
|---|---|---|---|
| H-1 | **A 4.4 mm balanced cable** | Q-005 (jack detection), Q-021 (`Output Port Switch` 0–7), M1 | None at the time of writing. 3.5 mm side measured 2026-09-21. Later: a 4.4 mm headphone was used to hear the routes (0010, 0029), which answered Q-021; jack detection with it is still unmeasured. |
| H-2 | Line-out mode set in a UI | Q-005, Q-018 | Needs a frontend that can set it, or the stock UI. |
| H-3 | USB-C S/PDIF cable | Q-021, M1 | Only if such a cable exists for this unit. |
| H-4 | Headphones **off the head** or a dummy load + recorder | M2, M3, M4, Q-004, Q-006, Q-007, Q-018, Q-019 | All audio tests. Volume caps not measured yet, so the frontend does not write codec volume at all. |
| H-5 | A Bluetooth sink to pair with | M5, Q-015, Q-016, Q-020 | LDAC/aptX/UAT codec checks. |
| H-6 | Charger plugged and unplugged, battery at ~50 % and ~100 % | Q-013 (units), M6 | Only `battery` node is real; `axp_battery` is dead. |
| H-7 | Headset with a remote | Q-027 | `event3` also declares KEY_REWIND / KEY_FASTFORWARD. |
| H-8 | Watching the screen during suspend/resume | Q-014 | Power key wake, BT and audio recovery. |

## Software follow-ups noticed during the bring-up

| # | What | Why |
|---|---|---|
| S-1 | hwtest results live in memory only, so restarting the app clears them | A test run that spans a rebuild loses its marks. Persist to the report file and reload on start. |
| S-2 | `hal_set_volume` / `hal_set_gain` are UI-only on device | Deliberate: no codec writes until the per-port caps are measured (H-4). |
| S-3 | ~~No `baselaunch` yet~~ | Done 2026-09-21: the custom image boots `baselaunch`, which starts ADB and the frontend from the card (measurements/0004). |
