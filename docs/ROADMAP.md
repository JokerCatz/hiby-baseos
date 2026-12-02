# Roadmap

> **Status as of 2026-12-01.**
> The device boots a custom image: the hiby-mods v1.5 rootfs (a community build on stock 1.4; README,
> "What an image is built from") plus `base/overlay/`, packed by
> `tools/build_image.sh` and flashed with explicit approval on 2026-09-21 (measurements/0004 is
> its first boot). Since 2026-11-28 the image also carries the mended `soc_aic.ko` (measurements/0041).
> `hiby_player.sh` execs `baselaunch`, which starts ADB, mounts the card, runs the
> frontend named in `config.ini` (since 2026-11-30 under `_r3proii/` on the card) and falls back to the stock player as rescue (0004).
> The frontend is hiby-shell: audible on both jacks (0029, 0030) and over A2DP (0031), suspends on a
> timer and wakes on the power key (0027, 0028); its own progress is in hiby-shell/docs/ROADMAP.md and HISTORY.md.
> `hibyctl` as a separate CLI/daemon was never written: the measured hardware rules live in
> `hiby-shell/src/core/hal.c` (sysfs + amixer directly). That is the current decision, not a gap.
> Sample rates and the output's limits were measured later (measurements/0036-0041, AUDIO_LIMITS.md).
> Not yet measured: the stock player's rate switching, DSD/DoP, USB mode switching, the 4.4 mm jack
> detect, hours per charge, and Bluetooth receive beyond one thing: SBC received into a file
> (measurements/0042; playback, other codecs and phones are not measured) (OPEN_QUESTIONS.md,
> TODO-HARDWARE.md). Ticks below cite the measurement or doc that proves them; an unticked item has no
> such evidence.

Each phase has exit criteria. Don't start a phase before the previous one's criteria are met,
except documentation work, which can run ahead.

## Phase 0 — Setup and baseline (起)
- [x] Back up — note current firmware version; download the matching stock `.upt` from HiBy; confirm the
      "flash stock `.upt` from SD" recovery path works (see SAFETY_AND_RECOVERY.md). — version in measurements/0001;
      stock 1.4 (20260116) and 1.4.b4 `.upt` archived in `_archive/stock/`; failsafe updater (Vol Up + Power) exercised
      before any flash of our own — measurements/0003 "Recovery path verified"
- [x] Enable ADB (About × 10). Run `tools/probe/host/hprobe.sh check`. — About × 10 does nothing on stock 1.4;
      ADB came from flashing hiby-mods v1.5 — measurements/0001, CLAUDE.md. The probe ran the 0001 snapshot.
- [x] `hprobe.sh snapshot baseline` on stock firmware, idle, nothing plugged in. — measurements/0001 (taken on
      hiby-mods v1.5, same Jan 2026 stock tree; anything that could be mod-specific is flagged there)
- [ ] Run `tools/extract_stock.sh` for the device's exact firmware version; diff against `docs/STOCK_FIRMWARE.md`, fix drift.
      Done: the image is extracted and read (STOCK_FIRMWARE.md, measurements/0006); the runtime corrections are
      recorded in measurements/0001 "Corrections to the static analysis". Not done: STOCK_FIRMWARE.md still carries
      only [STATIC]/[INFERRED] tags and links to no measurement, and the mod-vs-stock rootfs diff is open (Q-025).
- [x] Write `measurements/0001-baseline.md`. — measurements/0001

**Exit:** baseline snapshot committed (summary), Q-001 and Q-002 answered. — 0001 committed; Q-002 closed;
Q-001 partly closed (version known, rootfs diff is Q-025).

## Phase 1 — Measure the stock system (承)
Work through [MEASUREMENT_PLAN.md](MEASUREMENT_PLAN.md) sections M1–M8, stock UI driving the hardware, probe observing.
- [x] M1 output ports and jack detection — measurements/0003 (3.5 mm detect; the kernel does not route on
      insertion), 0010 (route follows the jack two seconds late; all eight `Output Port Switch` values, Q-021),
      0029 (heard on 3.5 mm and 4.4 mm). Still open: `switch/balance` with a 4.4 mm plug (Q-005), S/PDIF needs a
      cable (TODO-HARDWARE H-3).
- [x] M2 volume / gain tables vs codec registers — measurements/0006 (HDB/MDB/LDB tables, warn/lock caps, the
      inverted register), 0010 (stock never moves an ALSA volume control: Q-030), 0029 (the volume chain).
      Still open: whether gain also has an analogue/GPIO half (Q-004), how `DSDGain` is applied (Q-007).
- [ ] M3 sample-rate switching (PCM) — the stock player has not been traced across a rate change (Q-006,
      Q-010). Our own programs have been run at many rates (measurements/0036-0041); Q-019 is answered.
- [ ] M4 DSD (DoP) paths — not started (Q-007). The static facts are in STOCK_FIRMWARE.md and measurements/0006.
- [ ] M5 Bluetooth source / sink — source done: the stack is up at boot, `bluealsa -p a2dp-source` already
      running (measurements/0018); power on/off through `rfkill0`, firmware reload on the way back (0026, 0028);
      pair, connect, play heard on earbuds (0031). Receiving: SBC was received and written to a file
      (measurements/0042, 2026-12-01); not done: playing what arrives, other codecs, phones (Q-016). Codec selection with
      `bluealsa-cli codec` fails with EIO and drops the transport (0031, Q-015 answered negatively).
- [x] M6 power: battery, charging, sleep/wake — measurements/0001 (`battery` is the real node, Q-013), 0005
      (`mp2731-charger` is the live charger node; kernel LED triggers for charging - *2026-12-01: they do not drive
      this LED, docs/LED.md; baselaunch's charge monitor sets it*), 0023 (current draw is not
      measurable on this board), 0027 (suspend to RAM, 203 ms resume, power key wakes), 0028 (stock does the
      same at standby). Not swept: battery at ~50 % / ~100 % with the charger in and out (TODO-HARDWARE H-6).
- [ ] M7 USB modes: storage, DAC, ADB — not started (Q-017). Known so far: the gadget IDs per mode and that
      `adbon`/`adboff` are mutually exclusive with mass storage (measurements/0001, CLAUDE.md).
- [x] M8 input devices and display — measurements/0002 (every key, four event nodes, Q-009), 0003 (backlight,
      touch, the six hwtest pages), 0005 (indicator LED patterns), Q-026 closed.

**Exit:** every Q-xxx marked "blocks Phase 2" is answered; STOCK_FIRMWARE.md claims used by hibyctl are [VERIFIED].
— Not met as written: Q-004, Q-005, Q-006, Q-007, Q-008, Q-010, Q-017, Q-022 are still open, and
STOCK_FIRMWARE.md has no [VERIFIED] tag yet. Phase 2 and 3 went ahead anyway, gated on what hiby-shell
needed rather than on this list; the "hibyctl" half of the criterion is superseded (see Phase 3).

## Phase 2 — Take over, stock UI stopped (轉)
Prove each function works with `hiby_player` stopped, from the shell, before writing any daemon.
- [x] Safe stop procedure: `killall hiby_player.sh; killall hiby_player`; device stays up; ADB alive. —
      measurements/0002 and 0003 ran with the stock UI stopped and hiby-shell as the only reader; CLAUDE.md rule 5.
      On the current image the stock player is no longer started at boot at all (baselaunch).
- [x] `aplay` a 44.1k/16 WAV to each port with `amixer` settings reproduced from M1/M2. Volume ≤ 10. —
      measurements/0009 (the PCM must not be opened with `Output Port Switch` at 0; digital silence with it at 4),
      0020 (39.7 M frames, 0 errors, both jacks empty), 0029/0030 (actually heard on 3.5 mm and 4.4 mm; `hwtest`
      "Audio out" plays a tone into a chosen route at a chosen volume), 0010 (route 1 line out heard). S/PDIF
      untested (H-3). Note: `Left/Right Playback Volume` ignores writes; the player scales samples itself (0007, 0029).
- [ ] Switch port / rate without I/O error or pop — find the correct order (mute → close → switch → reopen → unmute).
      Done for ports: set the route before opening (0009); routes 1 and 2 refuse to follow each other, going via 4
      always works, route 1 has an audible switching transient (0029); `hal_audio_set_port()` encodes this.
      Rates and widths were switched 100 times with fresh opens, silence, every one clean (0040); pops at a
      rate change have not been studied (Q-006).
- [ ] DoP playback of a DSF file via a minimal packer. — not started (Q-007).
- [x] BT: pair, connect, play via `bluealsa` PCM; change codec with `bluealsa-cli`. — measurements/0031: pair,
      connect, play, heard, across chip power cycles and reboots. The firmware's `pcm.bluealsa` definition fails
      for every rate; a plain `type bluealsa` PCM of our own works. `bluealsa-cli codec … SBC` returns EIO and drops
      the transport, so the codec cannot be changed this way (Q-015).
- [ ] Sleep and wake with BT and audio recovering. — Done: suspend and resume, audio and Wi-Fi survive, ADB comes
      back, the power key wakes it (measurements/0027); the same sequence stock uses (0028); shipped as a standby
      timer in hiby-shell (hiby-shell/docs/HISTORY.md 0.4). Not done: Bluetooth across a suspend has not been
      measured — stock's `bt_suspend` powers the chip down first, so a connection is not expected to survive.
- [ ] USB: storage ↔ ADB switching without losing ADB permanently. — not started (Q-017).
- ~~Write findings as shell recipes in `docs/recipes/` — these become hibyctl's spec.~~ — superseded: no separate
      `hibyctl` is being written (Phase 3), so `docs/recipes/` holds only its README. The verified sequences are in
      the measurement files (0009, 0010, 0026, 0029, 0030, 0031) and in `hiby-shell/src/core/hal.c`.

**Exit:** ~~every hibyctl command in HIBYCTL.md has a working shell recipe.~~ — superseded with hibyctl. What
replaced it: every hardware write hiby-shell makes traces to a measurement, and the two that were wrong
(route 0, the ignored volume control) are the ones the reboots and the silence found (0007, 0009, 0029).

## Phase 3 — Build BaseOS (合)
- [x] Cross toolchain (mipsel, glibc 2.22-compatible). Reuse open_hiby_player / Compás build setup. — Bootlin
      `mips32el--glibc--stable-2026.08-1` in `_toolchain/`, static link so the device's glibc version does not
      matter; MIPS build passes selftest under qemu and runs on the device (hiby-shell/docs/DEVELOPING.md,
      hiby-shell/docs/HISTORY.md 0.1). open_hiby_player's device-matched toolchain is only needed for dynamic linking.
- ~~`hibyctl` CLI (C, static-ish, no deps beyond libasound) implementing the recipes.~~ — superseded for now by
      `hiby-shell/src/core/hal.c`, which talks to sysfs and `amixer` directly and carries the measured rules
      (routes 1–4 only, route set before open, software volume, jack-gated tests). Revisit if a second frontend needs
      the same knowledge; HIBYCTL.md stays as the draft of that API.
- ~~`libhibyctl` + `hibyctld` socket (events: jack, battery, BT, USB, power key).~~ — superseded for the same
      reason; the frontend reads jack, battery and key nodes itself, and the kernel LED triggers cover the "show
      charging while the screen is off" case without a daemon (measurements/0005).
      *Correction, 2026-12-01: the kernel triggers do not drive this LED (docs/LED.md). baselaunch's charge
      monitor shows charging, still without a daemon of its own.*
- [x] `baselaunch` replacing `/usr/bin/hiby_player.sh` per FRONTEND_CONTRACT.md, with rescue mode. —
      `base/overlay/usr/bin/{hiby_player.sh,baselaunch}`: ADB first, mounts the card itself (0004), frontend from
      `_r3proii/config.ini` (`baseos/config.ini` at the time), no reboot on exit, rescue = ADB up, panel on, stock player (0004), boot to frontend
      in 4.5 s and ADB plus frontend back six seconds after a reboot (0017), `[launch] default = stock` + strace
      hooks for tracing the stock player (0008). Rescue is the
      stock-player fallback plus a `_r3proii/rescue` marker, not the on-screen chooser the contract describes.
- [x] Rootfs overlay in `base/overlay/`, repack with hiby_os_crack scripts. First flash only with explicit approval. —
      `tools/build_image.sh` (hiby-mods packing recipe under fakeroot, md5 verified against the manifest),
      `base/overlay/`; flashed with explicit approval on 2026-09-21, after the failsafe updater had been
      tested on this unit (measurements/0003, 0004).
- ~~Port one frontend to the contract (candidate: open_hiby_player — smallest).~~ — superseded by hiby-shell, written
      for this device and installed under `frontends/hiby-shell/` per the contract (hiby-shell/docs/HISTORY.md).

**Exit:** device boots BaseOS; switches between two frontends; rescue mode reachable; stock `.upt` restore tested.
— Boots BaseOS: 0004, 0017. Switches: between hiby-shell and the stock player via `[launch] default` (0008); no
second third-party frontend exists. Rescue reachable: 0004 (no valid frontend, fell back to the stock player);
the crash-loop and `rescue-now` paths exist in the script but have not been exercised in a measurement. Restore: the
failsafe updater reflashed a `.upt` on this unit (0003); the stock 1.4 image itself has not been flashed back.

## Phase 4 — Open it up
- [ ] Publish repo, docs, measurement data. Announce in hiby-modding discussions. — the GitHub repo is still private.
- [ ] Propose the contract to Compás / open_hiby_player / Rockbox maintainers.
- [ ] Port to R1 and R3 II 2025 (differences: screen size, DAC, buttons).
