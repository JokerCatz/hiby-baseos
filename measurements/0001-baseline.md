# 0001 — Idle baseline on custom firmware

- Date: 2026-09-20
- Device: R3 Pro II, **hiby-mods v1.5** (`config.json` version `1.5`, built on stock Jan 2026 = stock `1.4`),
  SD 477 GB exFAT
- Session: Phase 0 baseline (see docs/MEASUREMENT_PLAN.md)
- Operator: maintainer, agent: Claude Code
- Raw data: `measurements/results/baseline/` (not committed)

## Setup

Idle, nothing plugged into the 3.5 mm or 4.4 mm jack, stock UI (`hiby_player`) running, USB connected
in ADB mode, no playback. Nothing was written to the device; the probe is read-only.

> The device runs **modded** firmware, not stock. The stock UI, drivers and kernel are the same
> (the mod is built on the same Jan 2026 stock tree); the mod adds ADB, themes and a database feature.
> Anything below that could plausibly be mod-specific is flagged.

## Why the firmware was changed first — stock 1.4 has no reachable ADB [VERIFIED]

Stock `1.4` would not expose ADB. Enabling "developer mode" (About × 10) produced the on-screen
confirmation, but no ADB interface ever appeared on the host across storage, DAC and unplugged states.
Reading the stock rootfs explained it: `/usr/bin/adbon` = `usb_dev_mass_storage.sh stop` +
`/etc/init.d/adb/S440adb start`, and `S440adb start` bails out early if `/usr/data/disableadb` exists or if
`/sys/kernel/config/usb_gadget` is already mounted. After flashing hiby-mods v1.5, ADB came up immediately.

This contradicts every community guide, including hiby_os_crack's `guides/ACCESSING_ADB.md`, which says
the About tap is sufficient "on unmodified firmware". On this firmware it is not, and the failure is
silent: the on-screen toast appears exactly as documented while nothing happens on the USB bus. The cost
of believing the guide is an hour of tapping a settings screen and replugging cables.
The check that settles it in one command is `lsusb | grep 18d1:d002`, not anything on the device.

## Observations

### System

| Item | Value |
|---|---|
| Kernel | `4.4.94+ #15 PREEMPT Fri Jan 16 09:42:31 CST 2026 mips` |
| Machine | `ingenic,x1600_halley6_module_base`, XBurst |
| RAM | `MemTotal 56872 kB`; with the stock UI running, ~1.7 MB free / ~14 MB available |
| MTD | `mtd0 uboot 512K`, `mtd1 kernel 5M`, `mtd2 rootfs 45M`, `mtd3 kernel2 5M`, `mtd4 rootfs2 24M`, `mtd5 ota 512K` |
| Data partition | `/dev/ubi1_0` → `/usr/data` (ubifs, rw,sync); `/data` is a symlink to `usr/data` |
| SD | `/dev/mmcblk0p1` → `/usr/data/mnt/sd_0` (exfat) |

`mtd1`/`mtd2` and `mtd3`/`mtd4` are an **A/B pair** — there is a second kernel+rootfs bank. [VERIFIED]

### Audio — ALSA

There is **no `/proc/asound`** on this kernel (sound procfs not built in). `/dev/snd` and `amixer` work.
This invalidates any probe/tool that reads `/proc/asound/*` for card enumeration or `hw_params`. [VERIFIED]

```
card 0: hibysoundcard [hiby-sound-card]
  device 0: x1600-i2s-pcm cs43198-hifi-0     <- the DAC
  device 1: x1600-i2s-pcm snd-soc-dummy-dai-1
/dev/snd: controlC0  pcmC0D0p  pcmC0D1p  pcmC0D1c
```

Full control list with ranges (`amixer -c 0 contents`), idle values:

| numid | Control | Type | Range | Idle |
|---|---|---|---|---|
| 1 | `Left Playback Volume` | INTEGER | 0–255 | 0 |
| 2 | `Right Playback Volume` | INTEGER | 0–255 | 0 |
| 3 | `Mute Output` | BOOLEAN | — | off |
| 4 | `Digital Filter` | INTEGER | 0–4 | 0 |
| 5 | `Soft Mute` | BOOLEAN | — | off |
| 6 | `NOS_EN` | BOOLEAN | — | off |
| 7 | `DRE_EN` | BOOLEAN | — | off |
| 8 | `Balance Lineout En` | BOOLEAN | — | off |
| 9 | `Output Port Switch` | INTEGER | **0–7** | 0 |
| 10 | `DOP_EN` | BOOLEAN | — | off |

`NOS_EN` (non-oversampling) and `DRE_EN` (CS43198 dynamic range enhancement) were not in the static
analysis. `DOP_EN` was believed to be player-internal; it is an ALSA control. [VERIFIED]

### Audio — codec and jacks

| Item | Value |
|---|---|
| Codec sysfs | `/sys/devices/platform/md_i2c_gpio.3/i2c-3/3-0030` (bit-banged I²C bus 3, addr 0x30, driver `cs43198`) |
| `reg_val`, `write_reg_val`, `write_lr_flag` | mode `--w-------` — **write-only** |
| Jack switches | `/sys/class/switch/headset` (state 0) and `/sys/class/switch/balance` (state 0), nothing plugged |
| SA devices | `/dev/sa-config` (10:49), `/dev/sa_hgl_dma` (10:48) present; `/dev/uac_sa` absent in ADB mode |

Loaded modules match the static analysis: `x1600_hiby_r3proii_sound_card`, `codec_cs43198_dual`,
`sa_sound_hbc3000`, `sa_sound_switch`, `sa_earpods_adc`, `sa_hgl_dma`, `sau`, `soc_aic`, `soc_adc`,
`gt9xx_touch`, `keyboard_adc`, `mp2731`, `fusb302b_add`, `leds_sgm31324_add`, `lcd_st7701_sbtc033001`, `cywdhd`.

### Display and input

| Item | Value |
|---|---|
| Framebuffer | `/dev/fb0`, driver `jzfb`, **480×720, 16 bpp (RGB565)**, `stride 960` (no padding) |
| Buffering | `virtual_size 480,1440` → double buffered; `rotate 0`; mode `U:480x720p-62` |
| Backlight | `/sys/class/backlight/backlight_pwm0/brightness`, `max_brightness` **101** |
| LEDs | `/sys/class/leds/sgm31324-leds` |
| Input | `event0` `md-gpio-keys` · `event1` `goodix-ts` (touch, ABS) · `event2` `jz adc keyboard` · `event3` `earpods_adc` |

`fbset -i` prints nothing on this device; use `/sys/class/graphics/fb0/*`.
`getevent -p` **never exits** here — it must be run with a watchdog (the probe now does).

### Power

| Item | Value |
|---|---|
| `power_supply` nodes | `battery`, `axp_battery`, `ac`, `usb`, `mp2731-charger`, `fusb302-typec-source` |
| Real battery | **`battery`** — `capacity=100`, `status=Discharging`, `health=Good` |
| Decoy | **`axp_battery`** reports `capacity=0`, `voltage_now=0`, `capacity_level=Low` — a stale driver node. Do not read it. |
| Sleep states | `/sys/power/state` = `freeze standby mem` |
| USB-C | fusb302b, PD 2.0, `power_role=sink`, `data_role=device`, `port_type=dual source [sink]` |

### USB / Bluetooth

| Item | Value |
|---|---|
| UDC | `13500000.otg_new`, state `configured` |
| Gadget (ADB mode) | configfs `usb_gadget/adb_demo` with `functions/ffs.adb`; host sees `18d1:d002` `ingenic`/`composite-adb`, interface `ff/42/01` |
| `android_usb` | absent — gadgets are pure configfs |
| BT controller | `hci0`, UART, BD_ADDR `<this unit’s BD_ADDR>`, currently **DOWN** |
| BT daemons | `bluetoothd -E -C`, `bt-agent -c NoInputNoOutput`, `bluealsa -p a2dp-source --a2dp-volume` |
| rfkill | `bluetooth`, `phy0`, `brcmfmac-wifi`, `hci0` — all state 1 |
| Init flag | `/tmp/bt_init_ok` present |

### Host-side USB gadget IDs observed

| Device USB mode | VID:PID | Interfaces |
|---|---|---|
| Mass storage | `32bb:0101` | `08/06/50` |
| USB DAC | `32bb:0004` | `01/01/20` + `01/02/20` (UAC2), strings `HiBy` / `R3PROII` |
| ADB | `18d1:d002` | `ff/42/01`, strings `ingenic` / `composite-adb` |

## Conclusions

- **Q-001 partly answered.** Device runs hiby-mods v1.5 on the Jan 2026 stock tree, so a byte-for-byte match
  against the stock v1.4 analysis is not expected. Key binary md5 on the device:
  `hiby_player 6d219a1445e7705fe0e8d22d96033439`, `sys_server 4cf50b04eb2d3e513a9dce1b562f9b3b`,
  `bluealsa c03a6d2c6405f5fab4d98325b709cc62`, `hiby_player.sh bb80d0f80bf45f6213244ab2e4ff7123`.
  Still open: diff the mod rootfs against the stock rootfs to list exactly what changed.
- **Q-002 answered.** Card/control list above. Note there is no `/proc/asound`.
- **Q-003 answered (negatively).** The codec sysfs attributes are **write-only**, so there is no register
  readback through sysfs. Register verification must go through `i2cdump`/`i2cget` on bus 3, addr 0x30.
- **Q-013 answered.** Use `/sys/class/power_supply/battery`; ignore `axp_battery`.
- Init order confirmed on the running system, plus mod additions `S91_db_sync`, `T90adb`,
  `/etc/init.d/adb/{S310adb,S440adb}`.

## Corrections to the static analysis

- `/sys/devices/platform/hm100/{filter_path,osr_bypass}` **does not exist** on this device. The digital
  filter is the ALSA control `Digital Filter` (0–4), and oversampling is `NOS_EN`. Drop the hm100 claim.
- `/proc/asound` does not exist; tools must not depend on it.
- Codec `reg_val` is not readable — the doc described it as the verification channel.
- The ADB gadget is `18d1:d002`, not a `32bb:*` PID.

## Surprises / new questions

- **Q-021** What do the 8 values of `Output Port Switch` (0–7) map to? Only 5 physical outputs are known.
- **Q-022** What are `NOS_EN` and `DRE_EN` wired to in the codec, and does the stock UI expose them?
- **Q-023** PCM device 1 (`snd-soc-dummy-dai-1`, playback + capture) — S/PDIF? BT? loopback for USB DAC?
- **Q-024** `axp_battery` is a second, non-functional battery driver. Is it simply dead code in this build?
- **Q-025** Exactly which files does hiby-mods v1.5 change relative to stock? (Answerable offline —
  both images are in `_archive/`.)
