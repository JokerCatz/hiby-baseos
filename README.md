# HiBy BaseOS

A minimal, frontend-less base system for **HiBy OS** digital audio players (Ingenic X1600E generation),
starting with the **HiBy R3 Pro II**.

It boots the machine, keeps the stock kernel and drivers, takes the stock UI out of the way, and hands
the machine to whatever frontend is on the card (docs/FRONTEND_CONTRACT.md). It deliberately ships no
interface of its own: what to show is the frontend's business. The reference frontend is
[hiby-shell](https://github.com/JokerCatz/hiby-shell), a separate repository.
Paths into `hiby-shell` in these documents expect the two repositories to be checked out side by side.

## Warning: read before installing

- **Your hearing.** The DAC's own volume register works and is what the reference frontend uses on the
  3.5 mm and 4.4 mm jacks ([measurements/0044](measurements/0044-the-dac-volume-works.md)); it cannot be
  read back, and the samples reach it at full scale, so a software fault can be full output. The stock
  firmware warns above **34** (3.5 mm) and **28** (4.4 mm) and locks at **55** and **43**. BaseOS itself
  enforces no volume limit, and hiby-shell lets the volume go to 100 on both jacks: above the warning level
  it shows a notice, **without asking for confirmation**. Start low, with nothing in or on your ears.
- **Flashing can brick the device. No warranty.** You flash a modified firmware image at your own
  risk. Read [docs/SAFETY_AND_RECOVERY.md](docs/SAFETY_AND_RECOVERY.md) first, and keep a stock
  `.upt` at hand. The recovery path there has been tried on one R3 Pro II.
- **ADB is on by default.** The image starts it at every boot unless `/usr/data/disableadb` exists.
  BaseOS sets up no authentication for it: treat anyone with a USB cable to the device as having
  control of it.
- **The card runs code at boot, as root.** `baselaunch` runs the chosen frontend's `launch.sh` from
  the card, and a `_r3proii/baselaunch` on the card replaces `baselaunch` itself; no step switches to
  another user. Whoever can write to the card can run anything on the device.
- **Audio settings can stop the whole device.** The stock audio driver does so with small periods
  (see "The audio driver" below). In hiby-shell, the `HSH_PERIOD` variable can bring that about.
- **Not affiliated with HiBy.** This is an independent project, not made, endorsed or supported by
  HiBy. Names and trademarks belong to their owners.
- **The image contains HiBy's firmware.** The release image `r3proii-baseos-DATE.upt` is HiBy's firmware 1.4
  (via the community build hiby-mods v1.5), changed. It stays HiBy's: it is not covered by this
  repository's licence, and it is offered for personal use, research and education, at your own risk, with
  no warranty, and **taken down if HiBy or another rights holder objects**. What it holds, whose it is, the
  free-software parts and where their source is, and what is not resolved: [docs/IMAGE_NOTICE.md](docs/IMAGE_NOTICE.md).
  Please do not pass on other firmware files (the stock `.upt`, extracted files, and `kernel/soc_aic/helper/`'s `expect.h`, which holds words of HiBy's module): this repository does not.

The other half of this repository is `measurements/`: what this hardware really does, measured on the
device and written down. That part is useful whatever frontend you write, and to the R1, the R3 II and
the Tempotec V1, which are the same SoC.

> Status: **running on one R3 Pro II** since 2026-09-21 - a custom image (hiby-mods v1.5 + `base/overlay/`) with
> `baselaunch` starting the frontend from the card; since 2026-11-28 the image also carries the mended audio
> driver. The numbered measurement files are in `measurements/`. `hibyctl` as a separate tool was not written; the
> hardware rules live in hiby-shell's `hal.c`. The other players named above have not been tried. See
> docs/ROADMAP.md.
> 中文說明：[README.zh-TW.md](README.zh-TW.md)
>
> **The release carries the image**, with [docs/IMAGE_NOTICE.md](docs/IMAGE_NOTICE.md) and its SHA-256. It is
> HiBy's firmware, changed; read that notice first. You can also build it yourself from the community file
> ("What an image is built from", below). The player that runs on it has its own release, with a TF-card
> package: [hiby-shell](https://github.com/JokerCatz/hiby-shell/releases).

## Idea

The drawing is the plan. What exists today is the bottom three rows: `hibyctl` and the audio service
have not been written, and one kernel module (`soc_aic.ko`) is replaced by a mended one.

Inspired by [BaseOS for Anbernic RG XX](https://github.com/pvaibhav/BaseOS): keep the stock kernel and drivers
(perfect hardware support), strip the stock UI (`hiby_player`), and give every community frontend the same
fully wired-up hardware backend.

```
┌───────────────────────────────────────────────┐
│ Frontends (any): Compás, open_hiby_player,    │  ← build whatever you like
│ Rockbox, your own LVGL UI, a Lua theme …       │
├───────────────── frontend contract ───────────┤
│ hibyctl (CLI + C lib + socket)   [not written] │
│ baselaunch (frontend selector + fallback)     │  ← this project
│ optional: audio service          [not written] │
├───────────────────────────────────────────────┤
│ Stock userland kept: busybox, BlueZ, BlueALSA, │
│ sys_server, drivers' init scripts, adb         │
├───────────────────────────────────────────────┤
│ Stock kernel 4.4.94 + module_driver/*.ko      │  ← stock, but soc_aic.ko
└───────────────────────────────────────────────┘
```

## Why a base instead of another player

Several players already exist (see [docs/PRIOR_ART.md](docs/PRIOR_ART.md)). Each one re-implements the same
hard, hardware-specific parts: output routing, jack detection, volume/gain tables, DSD, Bluetooth, sleep,
USB modes, ADB. BaseOS does those once, documents them with measurements, and lets frontends focus on UX.

## Repository layout

| Path | What |
|---|---|
| [CLAUDE.md](CLAUDE.md) | Rules and workflow for AI agents (and humans) working in this repo |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Phases, exit criteria |
| [docs/STOCK_FIRMWARE.md](docs/STOCK_FIRMWARE.md) | What the stock firmware does, from static analysis |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Layers and responsibilities |
| [docs/ROOTFS_MANIFEST.md](docs/ROOTFS_MANIFEST.md) | Keep / remove / replace, file by file |
| [docs/FRONTEND_CONTRACT.md](docs/FRONTEND_CONTRACT.md) | How a frontend is installed, launched and recovered |
| [docs/LED.md](docs/LED.md) | The indicator LED: the stock patterns, the two added, what BaseOS shows |
| [docs/HIBYCTL.md](docs/HIBYCTL.md) | Backend CLI / socket API (draft) |
| [docs/MEASUREMENT_PLAN.md](docs/MEASUREMENT_PLAN.md) | What must be verified on real hardware, and how |
| [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md) | Numbered unknowns (Q-xxx) |
| [docs/SAFETY_AND_RECOVERY.md](docs/SAFETY_AND_RECOVERY.md) | Hearing safety, brick safety |
| [docs/PRIOR_ART.md](docs/PRIOR_ART.md) | Related projects and what to reuse |
| [tools/probe/](tools/probe/) | Read-only on-device inventory / tracing tool |
| [tools/extract_stock.sh](tools/extract_stock.sh) | Unpack a stock `.upt` for local analysis |
| [measurements/](measurements/) | Raw and summarized hardware measurements |
| [base/overlay/](base/overlay/) | Files placed into the rootfs: `usr/bin/baselaunch` and `usr/bin/hiby_player.sh` |
| [tools/build_image.sh](tools/build_image.sh) | Build a `.upt` from a stock one plus the overlay and two indicator LED patterns (without the audio fix) |
| [kernel/soc_aic/](kernel/soc_aic/) | The mended audio driver and the whole-image build (GPL-2.0, `kernel/soc_aic/COPYING`) |

## Confidence tags used in docs

- **[VERIFIED]** — measured on a real device; link to the measurement.
- **[STATIC]** — read from the stock firmware image, not yet observed at runtime.
- **[INFERRED]** — reasoning from names/strings; treat as a hypothesis.

## License

**LGPL-2.1-or-later** (`LICENSE`), chosen 2026-11-28, except `kernel/soc_aic/`, which is **GPL-2.0**
([COPYING](kernel/soc_aic/COPYING)). Code from GPL projects (open_hiby_player,
Compás Player, Rockbox) must not be copied in under it.

This repository's git history must **not** contain HiBy's proprietary binaries or copied firmware files.
The built image is offered only as a release file, never committed (CLAUDE.md, rule 8).
Use `tools/extract_stock.sh` to unpack firmware locally; `stock/` is git-ignored.

## What an image is built from

**[hiby-mods v1.5](https://github.com/hiby-modding/hiby-mods/releases/tag/v1.5)**, the release file
`r3proii-v1.5-hmod.upt` (SHA-256 `631af685977877f65288e371d49f3b2839681ee4ca4713234f498519e2ab33f2`), a
community build on HiBy's stock 1.4. This repository's changes go on top of it:

```sh
kernel/soc_aic/make_baseos.sh r3proii-v1.5-hmod.upt <mended soc_aic.ko> out.upt
```

The firmware is not kept here. Checked on 2026-12-01: this command on that file gave a system that
differs from the one on the test device only by that day's changes, with the same kernel. Against stock
1.4 the base changes the stock player, its interface files and a few scripts; the kernel, the driver
modules and the ADB files baselaunch uses are the same. An image built straight from stock 1.4 passes
the build's checks but **has never been run on a device**. Thanks to the hiby-mods project, also for
the packing recipe `tools/build_image.sh` follows.

## The audio driver

The stock audio driver can stop the whole device when a program opens the output with small periods.
BaseOS carries a mended one: build an image with `kernel/soc_aic/make_baseos.sh` (see
[kernel/soc_aic](kernel/soc_aic/README.md)); `tools/build_image.sh` alone leaves the fix out. Why, and
the output's limits (24 bit, 384 kHz): [docs/AUDIO_LIMITS.md](docs/AUDIO_LIMITS.md).
