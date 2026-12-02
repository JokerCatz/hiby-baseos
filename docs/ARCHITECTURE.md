# Architecture

> **This is the original design, only partly built.** `baselaunch` and the replaced `hiby_player.sh`
> exist. `hibyctl`, `libhibyctl`, `hibyctld`, `hiby-audiod`, the on-screen chooser and the mdev hotplug
> line do not. **BaseOS enforces no volume limit** (principle 5 is not met; see
> [SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md#hearing)). One kernel module, `soc_aic.ko`, is
> replaced by a mended one ([kernel/soc_aic](../kernel/soc_aic/README.md)), an exception to principle 1.

## Principles
1. **Never touch the kernel.** Stock kernel + stock `.ko` modules = the best hardware support available.
2. **Change the rootfs as little as possible.** Proven by the Rockbox firmware: 4 changed files are enough.
3. **Hardware knowledge lives in one place** (`hibyctl`), backed by measurements.
4. **Frontends are replaceable and untrusted.** A crashing frontend must never brick or lock out the device.
5. **Safety in the backend.** Volume limits are enforced below the frontend.

## Layers

```
 SD card                               rootfs (squashfs, read-only)
 ─────────                             ─────────────────────────────
 /_r3proii/frontends/<name>/           /usr/bin/hiby_player.sh  → exec baselaunch
   manifest.ini                        /usr/bin/baselaunch      (new)
   launch.sh + binary                  /usr/bin/hibyctl         (new)
 /_r3proii/config.ini                  /usr/bin/hibyctld        (new, optional)
 /_r3proii/logs/                       /usr/lib/libhibyctl.so   (new)
                                       /etc/mdev.conf           (+ SD hotplug line)
                                       everything else: stock
```

### baselaunch (PID owner of the UI session)
- Started by `S92_03_start_music_player` via the replaced `hiby_player.sh`.
- Ensures ADB is up (`/etc/init.d/adb/S440adb start`), waits for SD (≤ 5 s).
- Reads `/usr/data/mnt/sd_0/_r3proii/config.ini` → default frontend; a held key at boot opens the chooser.
- Runs the frontend; on crash loops (3 exits < 10 s) → **rescue mode**: a picture saying what went
  wrong, then the stock player, ADB on ([FRONTEND_CONTRACT.md](FRONTEND_CONTRACT.md)). A menu there
  (choose frontend / USB storage / reboot) is an idea that is not built.
- Can still exec stock `/usr/bin/hiby_player` as a frontend (kept in rootfs initially).

### hibyctl (the hardware API)
- One CLI binary: `hibyctl <domain> <verb> [args]`, machine-readable output (`key=value` or `--json`).
- Same logic as a C library for frontends that want to link directly.
- Encodes measured recipes: port switching order, volume tables per gain, safety caps, DoP rules, BT flows,
  sleep sequence, USB mode switching.
- Stateless where possible; state that must persist (volume per port, gain, last BT device) in
  `/usr/data/baseos/state.ini`.

### hibyctld (optional event daemon)
- Unix socket `/run/hibyctl.sock`; line-based JSON.
- Emits events frontends otherwise poll for: jack plug/unplug, battery %, charging, USB cable, BT connect/disconnect,
  power key short/long, headphone button.
- Owns "policy" that must work even if the frontend is dumb: volume cap, auto-route on jack change (optional),
  mute on unplug.

### Audio data path
BaseOS does **not** force an audio server. Frontends open ALSA themselves (`hw:0,0`, `bluealsa`, …) and call
`hibyctl audio prepare --rate R --format F --port P` before opening, `hibyctl audio release` after closing.
An optional `hiby-audiod` (later) can serve frontends that want "play this file" only.

## Why not an audio server from day one
Many frontends (Rockbox, Compás) already have their own decoding and output pipeline. Forcing a server would make
them harder to port. Coordination (who owns the PCM, mute/unmute ordering) is done through `hibyctl audio`.
