# Stock firmware — R3 Pro II (static analysis)

Source images: stock `r3proii(v1.4).upt` and `r3proii(v1.4b4).upt` from
[hiby_os_crack](https://github.com/hiby-modding/hiby_os_crack/tree/main/r3proii/firmware/original).
Unless marked otherwise, everything here is **[STATIC]**: read from the image, not yet observed at runtime.
Reproduce with `tools/extract_stock.sh`.

## 1. Platform

| Item | Value |
|---|---|
| SoC | Ingenic X1600E, XBurst1, MIPS32r2 LE |
| Kernel | Linux 4.4.94 (u-boot `xImage`) |
| libc | glibc 2.22 (`/lib/libc-2.22.so`, `ld.so.1`) |
| Init | BusyBox init, `/etc/inittab` → `/etc/init.d/rcS` runs `S??*` in order |
| Root fs | squashfs (read-only), `/usr/data` = UBIFS `userdata` (rw) |
| Update package | `.upt` = ISO9660 with `ota_v0/{xImage.*,rootfs.squashfs.*}` chunks + md5 |
| Screen | 480×720 (`/usr/resource/config.json` → `"hor":480,"ver":720`); panel driver `lcd_st7701_sbtc033001.ko` |

## 2. Boot sequence

| Script | Does | Keep in BaseOS? |
|---|---|---|
| `S10mdev` | mdev daemon (hotplug) | keep |
| `S11jpeg_display_shell` | boot logo from `/etc/logo*.jpeg` (theme read from `/dev/mtd5` offset 0x20000), backlight 60 | keep (replace logo optional) |
| `S11module_driver_default` | `/module_driver/driver_default_init_script.sh` → insmod all drivers (§3) | keep, untouched |
| `S20urandom` | seed | keep |
| `S21mount_ubifs` | mount `userdata` → `/usr/data` | keep |
| `S30dbus` | system dbus | keep |
| `S39_recovery.recovery` | runs recovery if `/data/recovery_all` exists, then reboots | keep, never trigger |
| `S40network` | loopback etc. | keep |
| `S43wifi_bcm_init_config` | Wi-Fi config | keep |
| `S50sys_server` | `/usr/bin/sys_server` daemon (§6) | keep (initially) |
| `S80_bt_init` | `/usr/bin/bt_init` (§5) | keep |
| `S92_03_start_music_player` | runs `/usr/bin/hiby_player.sh` | **replace target** |
| `T90adb` | not run by rcS (only `S??*` are). ADB is started by the UI via `/usr/bin/adbon` | BaseOS must start ADB itself |

`/usr/bin/hiby_player.sh`: kills old player, starts `batd` if present, runs `/usr/bin/hiby_player`,
then **`reboot` when it exits**.

The community Rockbox firmware (bahusoid, 1.4b4-based) changes only these files vs stock — proof that
`hiby_player.sh` is a clean, sufficient entry point:
- `usr/bin/hiby_player.sh` → runs `/usr/bin/bootloader.rb` (menu), no reboot.
- `usr/bin/bootloader.rb` added (frontend selector; copies `/data/mnt/sd_0/.rockbox/rockbox.r3proii` to `/tmp` and execs it; can exec `/usr/bin/hiby_player`; calls `/etc/init.d/T90adb`, `bt_suspend`, `wifi_down`).
- `usr/bin/rb_hotplug.sh` added + one line in `etc/mdev.conf`: mount `mmcblk*p*` on hotplug to `/data/mnt/sd_0`.

## 3. Kernel drivers (`/module_driver`, loaded in this order)

`utils, rmem_manager, soc_utils, soc_i2c, i2c_gpio_add, axp2101 (PMIC), cw2015 (fuel gauge), gpio_aw95016_add
(GPIO expander), keyboard_gpio_add, soc_gpio, soc_pwm, pwm_backlight, soc_fb, lcd_st7701_sbtc033001, soc_aic (I2S),
soc_msc (SD), soc_adc, sa_sound_switch (jack detect), sa_sound_hbc3000 (clock/DSD helper, firmware over SPI),
codec_cs43198_dual, cywdhd (Wi-Fi), fusb302b (USB-C), gt9xx_touch, keyboard_adc, leds_sgm31324_add, mp2731 (charger),
sa_config, sa_earpods_adc, sa_hgl_dma, sau, soc_efuse, x1600_hiby_r3proii_sound_card`

Notable parameters:
- `codec_cs43198_dual.ko cs43198_i2c_bus_num=3` (all GPIO params −1 → handled elsewhere).
- `sa_sound_switch.ko`: headset detect by ADC ch1 (0–2000), balance (4.4 mm) detect by GPIO `PC24`; line-out/balance-LO detect disabled.
- `sa_hgl_dma.ko sahd_hgl_mem_size=6291456`.

## 4. Audio

### 4.1 ALSA
- Controls found in modules: `Output Port Switch`, `Balance Lineout En` (sound card);
  `Left Playback Volume`, `Right Playback Volume`, `Digital Filter`, `Soft Mute`, `Mute Output` (codec).
- Codec sysfs attributes: `reg_val`, `write_reg_val`, `write_lr_flag` (register access; path TBD → Q-003).
- `Output Port Switch` values (from hiby_os_crack OUTPUT_MODES.md, partly runtime-tested by that project):
  1 = lineout (3.5 mm), 2 = headset (3.5 mm), 3 = balance (4.4 mm), 4 = digital (S/PDIF on USB-C SBU pins),
  0 and 5 = **device reboots when playing**. Never use 0 or 5.
  - Correction, 2026-12-01: measured on the device since (Q-021; [measurements/0009](../measurements/0009-why-the-pcm-rebooted.md),
    [0010](../measurements/0010-port-routing-and-volume.md)): 0 is not a route, and opening the PCM on it
    reboots the device; **5, 6 and 7 restart the device** too. Never use 0, 5, 6 or 7.
- PCM devices referenced by the player: `pcmC0D0p` analog, `pcmC0D1p` digital, `pcmC3D0p`, `pcmC4D0p` (USB/other).

### 4.2 Device and port table (`/usr/resource/ot_devices.json`)
| Device | ALSA | Rates | Notes |
|---|---|---|---|
| analog | card 0 dev 0 | 32k, 44.1k, 48k, 88.2k, 96k, 176.4k, 192k, 352.8k, 384k, 705.6k, 768k | `DSDMode 1`; `AnalogDsdD2p/Dop/Native` all = `dop` → **DSD always sent as DoP** [STATIC] |
| digital (S/PDIF) | card 0 dev 1 | 44.1k–192k | |
| usb (host audio out) | card 3 | — | |
| a2dp | BlueALSA | 44.1k–192k | `A2DP_FIXED_GAIN 1` |

Auto-routing priority (high → low): usb 7, a2dp 6, balance 5, headset 3, lineout 2, spdif 1; default port = spdif.
Write/close delay 30 (ms?) on every device → Q-010.
Flags: `/usr/resource/dac_out_more_than_384k_fail` = `1`, `bt_more_than_192k_fail` = `1`. (What the first means is not known: **[VERIFIED]** `hw:0,0` ran silence at 705.6 and 768 kHz from our own program, [measurements/0037](../measurements/0037-high-rate-hang.md); not listened to.)

Correction, 2026-12-01: those two rates have been listened to since, with the mended audio driver, and **nothing is heard above 384 kHz** ([measurements/0040](../measurements/0040-trial-loader-and-mended-module.md), [AUDIO_LIMITS.md](AUDIO_LIMITS.md)); that this is what the first flag marks is inferred.

### 4.3 Volume and gain
`ot_devices.json` → `VOLUMES.HW.Gains`: three tables, 101 entries each (index = UI volume 0–100), value written to the
codec Playback Volume. Index 0 = 255 (mute).

| Gain table | index 100 value | Interpretation [INFERRED] |
|---|---|---|
| `HDB` (high) | 0 | 0 dB (CS43198 volume: 0.5 dB per step) |
| `MDB` (mid) | 12 | −6 dB |
| `LDB` (low) | 24 | −12 dB |

So **"gain" is implemented as a different volume table**, not a separate analog switch [INFERRED → Q-004].
`DSDGain`: 0, −2, −4 … −12 (dB). A software table `SW.HDB` (−1500 … 0, likely centi-dB) also exists; `SET_HW_SW_VOL_BOTH 1`.

### 4.4 Volume safety (`/usr/resource/config.json`)
| Port | default | warn | lock |
|---|---|---|---|
| headset (3.5 mm) | 20 | 34 | 55 |
| balance (4.4 mm) | 15 | 28 | 43 |
These are the stock firmware's limits. BaseOS itself does not enforce them; see
[SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md#hearing).

### 4.5 Other audio paths
- `/sys/devices/platform/hm100/{filter_path,osr_bypass}` — written by player (`echo %s > …`) → digital filter / oversampling [INFERRED].
- `/sys/devices/platform/jz-i2c.1/i2c-1/1-0048/set_spdif_input` ← `co` / `op` (coax / optical?) [INFERRED].
- `/dev/sa-config` (ioctl), `/dev/sa_hgl_dma` — proprietary; purpose unknown → Q-011.
- USB DAC mode: `/usr/bin/uac_device_config.sh` + `/dev/uac_sa`; `/sys/class/android_usb/f_uac_sa/{dsd_native_enable,dynamic_feedback}`.

## 5. Bluetooth (independent of hiby_player)
`/usr/bin/bt_init` (run at boot):
1. dbus, `rfkill0` on.
2. BT MAC: persisted in `/usr/data/bt_macaddr.txt` (random `4C:BC:98:B0:xx:xx` on first boot).
3. Firmware: `brcm_patchram_plus … /lib/firmware/bt_bcm/BCM4343A1_*.hcd /dev/ttyS0` (3 Mbaud, LPM).
4. `bluetoothd -E -C`, `bt-agent -c NoInputNoOutput`, `bluealsa -p a2dp-source --a2dp-volume`.
5. Creates `/usr/data/alsa.conf` with `pcm.bt_alsa_sink` (type bluealsa, codec ldac, `LDAC_ABR`, `UAT_600`).
6. Sets adapter alias from `/usr/resource/bt_name`, adds `HIBYLINK_SP` SDP record, then **powers adapter off**.
7. Touches `/tmp/bt_init_ok`.

Versions: BlueZ 5.54, BlueALSA 4.1.1 (HiBy-modified). Codecs in bluealsa: SBC, AAC (fdk-aac), aptX, aptX HD, LDAC, UAT,
FastStream, mSBC. Receiver mode (a2dp-sink) is **not** started by default.
Player/sys_server call `bt_enable`, `bt_disable`, `bt_suspend`, `bt_resume`, `bt-device -c/-d/-r/-l`,
`bluealsa-cli codec|volume /org/bluealsa/hci0/dev_XX/a2dpsrc/sink`.

## 6. `sys_server` (keep for now)
Daemon with socket `/var/run/sys_server` (client socket `/var/run/sys_client`). Handles: SD/USB-disk mounting
(`/data/mnt/sd_0`, `/data/mnt/udisk_*`), formatting, Wi-Fi (wpa_supplicant, udhcpc, `wifi_on.sh`/`wifi_off.sh`),
Bluetooth pairing helpers (writes `/data/bt_*.txt`), Samba mounts, DLNA, AirPlay (`shairport_on.sh`).
Protocol unknown → Q-012. BaseOS can keep it running and not talk to it, or replace its mount role with mdev hotplug
(as the Rockbox firmware does).

## 7. What `hiby_player` itself does (must be taken over)
From strings of `/usr/bin/hiby_player`:
| Function | Stock mechanism |
|---|---|
| ADB on/off | `/usr/bin/adbon`, `/usr/bin/adboff` (configfs gadget via `/etc/init.d/adb/S440adb`) |
| USB mass storage | `/usr/bin/usb_storage_init.sh`, `/usr/bin/usb_dev_mass_storage.sh start|stop /dev/mmcblk0p1` |
| USB DAC | `/usr/bin/uac_device_config.sh -v VID -p PID -m … -n … start|stop` |
| USB state | `/sys/class/udc/13500000.otg_new/state`, `/sys/class/power_supply/usb/online`, `/sys/class/typec/port0/port_type` |
| Charging | `/sys/class/power_supply/mp2731-charger/input_current_limited`, `usb/constant_charge_current_max`, `usb/charge_control_limit_max` |
| Battery | `/sys/class/power_supply/*` (cw2015 gauge) |
| Backlight | `/sys/class/backlight/backlight_pwm0/brightness` (`bl_power` used by Rockbox) |
| Jack state | `/sys/class/switch/headset/state`, `/sys/class/switch/%s/state` |
| LEDs | `/sys/class/leds/sgm31324-leds/led_pattern`, `/sys/class/leds/red/trigger` |
| Sleep | `bt_suspend` → `echo mem > /sys/power/state` → `bt_resume` |
| Touch gestures | `/sys/devices/i2c-1/1-0014/gesture_sw` (double-tap wake?) |
| Input | `/dev/input/event*`, `/dev/uinput`, `/dev/hidg0` |
| Power | `poweroff`, `reboot`, `/sys/class/axppower/axppoweron_type` |
| Recovery | `bootmode.sh Recovery`, `/data/recovery_all` — **dangerous** |
| Library DB | SQLite (`MEDIA_TABLE` etc.) — frontend concern, not BaseOS |
