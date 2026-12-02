# Prior art (as of 2026-09)

| Project | What | Reuse for | License |
|---|---|---|---|
| [pvaibhav/BaseOS](https://github.com/pvaibhav/BaseOS) | Frontend-less base OS for Anbernic RG XX (stock kernel, BusyBox userland, NextUI frontend) | The concept; boot-time approach | see repo |
| [hiby-modding/hiby_os_crack](https://github.com/hiby-modding/hiby_os_crack) | `.upt` unpack/repack, rootfs docs, OUTPUT_MODES.md, QEMU, X1600E datasheets, Halley6 (same SoC) manuals | Build/repack pipeline; SoC docs | see repo |
| [hiby-modding/open_hiby_player](https://github.com/hiby-modding/open_hiby_player) | C + LVGL replacement player, SDL2 host simulator, cross-compile Makefile | Toolchain, LVGL fbdev/evdev setup, power.c (backlight, sleep) | GPL-3.0 |
| [Starnished66/compas-player](https://github.com/Starnished66/compas-player) | Most complete open player (R1, R3 Pro II, R3 II 2025): many codecs, gapless, EQ, BT, USB DAC, AirPlay, DLNA, charge limiter, suspend | Hardware layer to factor out into hibyctl; first frontend to port to the contract | GPL-3.0 |
| [bahusoid/rockbox](https://github.com/bahusoid/rockbox) (x1600 releases) | Rockbox hosted port + bootloader menu for R1/R3 Pro II | `pcm-alsa.c`, `alsa-controls.c`; bootloader hook pattern (`hiby_player.sh`) | GPL-2.0+ |
| [WillNHT/rockbox-hiby-r1](https://github.com/WillNHT/rockbox-hiby-r1) | R1 Rockbox fork; bootloader can load Open HiBy Player | Bootloader chooser ideas | GPL-2.0+ |
| [bidhata/hiby-r1-rockbox-bt](https://github.com/bidhata/hiby-r1-rockbox-bt) | Rockbox BT via BlueALSA, `bluetoothctl` instead of sys_server | BT recipes | GPL |
| [hiby-modding/hiby-mods](https://github.com/hiby-modding/hiby-r3proii-custom-firmware) | Patched stock firmware (themes, ADB toggle) | Firmware packaging reference | see repo |

## Positioning
BaseOS is **not** a player. It is the shared layer under all of these. Success = Compás / open_hiby_player /
Rockbox run on BaseOS through the contract and delete their own copies of the hardware code.
