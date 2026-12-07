# Notice for the BaseOS firmware image

This notice ships with the image `r3proii-baseos-2026-12-07.upt`. Read it before you flash.

## 1. In short

- **This image contains HiBy's proprietary software.** It is HiBy's firmware 1.4 for the R3 Pro II,
  changed. That software remains HiBy's. It is not covered by this repository's licence, and we have no
  right to license it.
- It is provided for **personal use, research and education**, **at your own risk**, with **no warranty**
  of any kind. Flashing a modified image can brick the device ([docs/SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md)).
- This project is **not affiliated with, made, endorsed or supported by HiBy.** Names and trademarks
  belong to their owners.
- If **HiBy or another rights holder objects** to this image being offered, open an issue on
  <https://github.com/JokerCatz/hiby-baseos> (or contact the maintainer there). The image will be taken
  down.
- The image has been run on **one R3 Pro II only**. Other units, other players of the same SoC family,
  and other hardware revisions are untried.

## 2. The file, and how to check it

| | |
|---|---|
| Name | `r3proii-baseos-2026-12-07.upt` |
| Size | 41631744 bytes |
| SHA-256 | `f9509953e85de23c3048757678fb08c9364d4fbc3c3a14aa882dd3af3fb60d69` |
| Built by | `kernel/soc_aic/make_baseos.sh` (which runs `tools/build_image.sh`), then `kernel/sound_card/make_image.sh`, then `kernel/touch/make_image.sh`, from the file in layer 2 below |

Check it before use: `sha256sum r3proii-baseos-2026-12-07.upt` must print the value above. A `.upt` is an
ISO 9660 file (`7z x` opens it) holding `ota_v0/xImage.*` (the kernel), `ota_v0/rootfs.squashfs.*` (the
root file system, in chunks) and their md5 files. `tools/extract_stock.sh` unpacks one for inspection.

Checked on 2026-12-07 by unpacking this file and the previous release's image (`r3proii-baseos-2026-12-01.upt`): the kernel is the same in both (MD5 `0d8c3e34aa43990d41c89a5ad53adbb3` of the joined `xImage` chunks), and the root file systems differ in five files only: `etc/init.d/S22audio`, `module_driver/leds_sgm31324_add.sh`, `module_driver/x1600_hiby_r3proii_sound_card.ko`, `module_driver/gt9xx_touch.ko` and `usr/bin/baselaunch`. Checked on 2026-12-03 by unpacking the earlier file: the kernel inside is byte-identical to the one in HiBy's
1.4 image and in hiby-mods v1.5.

## 3. What the image is made of

| Layer | What | Whose, under what terms | How we know |
|---|---|---|---|
| 1 | HiBy OS **1.4** for the R3 Pro II: the 4.4.94 kernel (`xImage`), the root file system, the stock player and all of HiBy's binaries, libraries, firmware blobs, pictures and texts | HiBy's. Proprietary parts remain HiBy's and are not covered by our licence. The free-software parts inside keep their own licences (section 4) | checked: its stock `.upt` (SHA-256 `6ef350aa4a513201b8376768ed8c7593cf16ae84ae3f458c8a5338adf0420dbf`) compared with layer 2 |
| 2 | **hiby-mods v1.5**, file `r3proii-v1.5-hmod.upt` (SHA-256 `631af685977877f65288e371d49f3b2839681ee4ca4713234f498519e2ab33f2`), <https://github.com/hiby-modding/hiby-mods/releases/tag/v1.5> | The community project hiby-mods. Its [NOTICE.md](https://github.com/hiby-modding/hiby-mods/blob/main/NOTICE.md) says (read 2026-12-03, summarised): the firmware binaries originate from HiBy's proprietary firmware and remain HiBy's; the MIT licence covers only the project's own tooling (scripts, configuration, documentation, theme assets); modified firmware is for personal use, research and education, at the user's own risk; rights holders may open an issue or contact the maintainers | checked: file-by-file comparison of the two root file systems |
| 3 | **Our overlay**, `base/overlay/`: `usr/bin/baselaunch`, `usr/bin/hiby_player.sh` (replaces HiBy's), and three screen pictures under `usr/share/baselaunch/` | ours, **LGPL-2.1-or-later** ([LICENSE](../LICENSE)) | checked: `diff` of the root file systems |
| 4 | **Our boot loader script** `etc/init.d/S22audio` (new file) and `kernel/soc_aic/loader/` | ours, **GPL-2.0** (kernel/soc_aic/COPYING) | checked |
| 5 | **Our edits to two of HiBy's scripts**: `module_driver/driver_default_init_script.sh` (two `sh` lines removed, loaded by S22audio instead) and `module_driver/leds_sgm31324_add.sh` (four indicator LED patterns added, by `tools/add_led_patterns.sh`) | HiBy's files, changed by us | checked |
| 6 | **Our mended `soc_aic.ko`** (SHA-256 `345243e33d1ec67d98a57c0fc544b0baa99dbab4e1370913c5b491cb61074967`), built from [edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) (GPL-2.0, commit 6cd42db) with our patches `kernel/soc_aic/0001` to `0004` | the module and our patches: **GPL-2.0**. Its `license=` string is `GPL` | checked: the file's strings; commit and patches from `kernel/soc_aic/README.md` |
| 7 | **The sound card module** `module_driver/x1600_hiby_r3proii_sound_card.ko` (MD5 `4b8a17ccaea9ec25a68a661c0c8f6a24`) in place of HiBy's (MD5 `d9e5ae67f50661c8111abcc5f94fbd6d`): the module from [edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) (commit 6cd42db), built unchanged, by `kernel/sound_card/`. It mutes the outputs and powers the DAC down before a suspend, so that playing after a resume does not hang the device | **GPL-2.0** (`kernel/sound_card/COPYING`) | checked: MD5 of the file in the image; behaviour compared with HiBy's module on made-up input (`kernel/sound_card/README.md`) |
| 8 | **One instruction of HiBy's touch driver**, `module_driver/gt9xx_touch.ko` (HiBy's MD5 `1af724abfa92a502c5b726bc9c48ef22`, ours `ed9c932bde81f53b2a4f2a82fb9311ad`): the branch that skips a touch point when fewer than two jiffies have passed since the last one is replaced by a nop (four bytes), by `kernel/touch/make_image.sh`. The panel then reports its own rate and up to five fingers (`docs/TOUCH.md`). Nothing of HiBy's is kept in this repository | HiBy's file, changed by us; the script is ours, **LGPL-2.1-or-later** | checked: the script refuses an image in which anything else differs |

What hiby-mods v1.5 changes against stock 1.4 (checked: a comparison of the two root file systems; the
kernel and all of `module_driver/` are the same): the boot logos in `etc/`, `usr/bin/adbon` (a backup
`adbon.bak` is left), `usr/bin/bt_init`, `usr/bin/wifi_on.sh`, the stock player `usr/bin/hiby_player`
(backup `hiby_player.bak`), a new `etc/init.d/S91_db_sync`, and many files under `usr/resource/`
(layouts, dialogs, icons, strings in all languages, fonts, `config.json`, `set_functions.json`). This
image replaces `hiby_player.sh`, so the stock player is not started at boot; it is still in the image.

The image has **no license texts and no source offer of its own**: no COPYING, LICENSE or NOTICE file
was found in the root file system (checked: `find` by name). Sections 4 and 5 supply them.

## 4. Free-software components with source obligations

"Checked" below means: the version was read from the file in the unpacked image (a version string, a
file name, or `--version` text). The licence column is the upstream project's licence, from our
knowledge of the project; **it was not read from the image**, which carries no licence texts. "Not
determined": the version could not be read from the files, and we do not guess it. The image's
`/etc/os-release` says Buildroot 2020.02.1 (checked), so the userland was built by HiBy with Buildroot;
that is the only hint to versions we have not read.

### Kernel and modules

| Component | Version | Licence | Checked | Source |
|---|---|---|---|---|
| Linux kernel (`xImage`, gzip-compressed inside the u-boot wrapper) | 4.4.94+, `#15 PREEMPT`, built 2026-01-16 with Ingenic gcc 5.2.0 (read from the decompressed image) | GPL-2.0 | checked | **Not located** for this exact build. Vendor kernel from Ingenic's X1600 SDK as modified by HiBy. [edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel) (GPL-2.0) is a build kit for the same kernel version that applies patches to Ingenic's SDK kernel (4.4.94, `ingenic-linux-kernel4.4.94-x1600-v6.0-20240606`); its README (read 2026-12-03) says the SDK is not redistributable and must be obtained separately. We have not verified that its output equals HiBy's kernel. |
| `soc_aic.ko`, mended | vermagic 4.4.94+ | GPL-2.0 | checked | `kernel/soc_aic/` in this repository; the base source is `modules/soc_aic` of edlf/hiby-custom-kernel at commit 6cd42db |
| 30 other modules in `/module_driver/` (32 in all; layers 6 and 7 are ours, layer 8 is HiBy's with one instruction changed) | vermagic 4.4.94+ | all carry `license=GPL` or `GPL v2`, except `cywdhd.ko`: `GPL and additional rights` | checked (the `license=` strings) | edlf/hiby-custom-kernel has public sources for 20 of them, by directory name: `axp2101, cw2015, i2c_gpio_add, keyboard_gpio_add, pwm_backlight, rmem_manager, sa_config_module, sa_earpods_adc, sa_hgl_dma, sa_sound_switch, soc_adc, soc_aic, soc_efuse, soc_fb, soc_gpio, soc_i2c, soc_msc, soc_pwm, soc_utils, utils` (README read 2026-12-03). That these equal HiBy's binaries is **not verified**. Not found in that list: `codec_cs43198_dual, cywdhd, fusb302b_add, gpio_aw95016_add, gt9xx_touch, keyboard_adc, lcd_st7701_sbtc033001, leds_sgm31324_add, mp2731, sa_sound_hbc3000, sau, x1600_hiby_r3proii_sound_card` (its `boards/` directories were not searched) |

### Userland

| Component | Version | Licence | Checked | Source |
|---|---|---|---|---|
| glibc (`libc`, `ld.so`, `libm`, `libpthread` and others, in `/lib` and `/lib32`) | 2.22 (Ingenic r3.2.1-gcc520 2017.12-15) | LGPL-2.1+ | checked | <https://ftp.gnu.org/gnu/glibc/> (glibc-2.22); Ingenic's toolchain patches: not located |
| libgcc_s, libstdc++, libatomic | libstdc++ soname 6.0.21 (GLIBCXX 3.4.21); built by gcc 5.2.0 | GPL-3.0+ with GCC Runtime Library Exception | checked (soname, compiler string) | <https://gcc.gnu.org/> (gcc 5.2.0 era); Ingenic's patches: not located |
| BusyBox (`/bin/busybox`, applets as links) | 1.31.1, built 2025-12-01 | GPL-2.0 | checked | <https://busybox.net/downloads/> (busybox-1.31.1). HiBy's build configuration not located |
| BlueZ: `bluetoothd`, `obexd`, `bluetoothctl`, `hciconfig`, `hcitool`, `sdptool`, `btmon`, `rfcomm` and others; `libbluetooth.so.3.19.2` | 5.54 | GPL-2.0+ (tools, daemons); LGPL-2.1+ (library, SBC codec) | checked (`bluetoothd`, `hcitool`, `sdptool`, `obexd` print 5.54) | <https://www.kernel.org/pub/linux/bluetooth/> (bluez-5.54) |
| libsbc | soname 1.3.0 | LGPL-2.1+ | checked (file name) | <https://www.kernel.org/pub/linux/bluetooth/> (sbc); version: not determined beyond the soname |
| bluez-alsa (`bluealsa`, `bluealsa-aplay`, `bluealsa-cli`, `bluealsa-rfcomm`, ALSA plug-ins) | v4.1.1 (`bluealsa` binary dated 2025-11-26) | MIT (not GPL) | checked | <https://github.com/arkq/bluez-alsa> (v4.1.1). Whether HiBy patched it: not determined |
| wpa_supplicant, wpa_cli, libwpa_client | wpa_cli prints v2.9 (copyright 2004-2019); `wpa_supplicant` itself not separately versioned (same package assumed) | BSD-3-Clause (hostap offers GPL-2.0 as an alternative) | checked (wpa_cli only) | <https://w1.fi/releases/> (wpa_supplicant-2.9) |
| alsa-lib (`libasound.so.2.0.0`, `libatopology`) | 1.2.1.2 | LGPL-2.1+ | checked | <https://www.alsa-project.org/files/pub/lib/> |
| alsa-utils (`amixer`, `aplay`, `arecord`, `alsamixer`, `alsactl`) | 1.2.1 | GPL-2.0+ | checked | <https://www.alsa-project.org/files/pub/utils/> |
| D-Bus (`dbus-daemon`, `dbus-send`, `libdbus-1.so.3.19.11`) | not determined (soname only) | AFL-2.1 or GPL-2.0+ | not checked | <https://dbus.freedesktop.org/releases/dbus/> |
| GLib / GIO (`libglib-2.0.so.0.6200.4` and siblings, `gio`, `gdbus`, `gsettings`) | soname 0.6200.4; version not determined | LGPL-2.1+ | partly (soname) | <https://download.gnome.org/sources/glib/> |
| ntfs-3g, libntfs-3g, libfuse | ntfs-3g 2015.3.14 (path string in the binary); libfuse soname 2.9.9 | ntfs-3g GPL-2.0+, libntfs-3g LGPL-2.1+; libfuse LGPL-2.1 | checked (strings; libfuse by file name) | <https://github.com/tuxera/ntfs-3g>; <https://github.com/libfuse/libfuse> |
| ntpd, ntpdate | 4.2.8p14, built 2025-12-01 | NTP licence (permissive, not GPL) | checked | <https://www.ntp.org/downloads/> |
| strace | not determined | LGPL-2.1+ | not checked | <https://strace.io/> |
| mtd-utils (`flash_erase`, `nandwrite`, `ubi*`, ...) | not determined (a string "2.1.1" appears; not tied to the package version) | GPL-2.0+ | not checked | <https://git.infradead.org/mtd-utils.git> |
| i2c-tools (`i2cdetect` and others), memtester | memtester 4.3.0 (checked); i2c-tools not determined | memtester GPL-2.0; i2c-tools GPL-2.0+ | memtester checked | <https://pyropus.ca/software/memtester/>; <https://i2c.wiki.kernel.org/> |
| tree | 1.8.0 | GPL-2.0+ | checked | <https://mama.indstate.edu/users/ice/tree/> |
| hexedit, bc/dc, lsof, rfkill, pcregrep/pcretest, xmlwf, telnet, shred and other small tools | not determined | GPL or similar | not checked | upstream projects of the same names |
| libreadline.so.8, libhistory.so.8 | soname 8.0 | GPL-3.0+ | checked (file name) | <https://ftp.gnu.org/gnu/readline/> |
| libncurses, libform, libmenu, libpanel | soname 6.1 | MIT-style (X11) | checked (file name) | <https://invisible-island.net/ncurses/> |
| libmp3.so (HiBy's name) | wraps mpg123 (symbols `mpg123_*` present); version not determined | mpg123 is LGPL-2.1 | partly | <https://www.mpg123.de/>. Whether HiBy's build is a patched or static copy: not determined |
| libnl-3 (`libnl-*-3.so.200.26.0`), libsndfile 1.0.28, libvorbis 1.3.4, libopus, libical 1.0.1, libqrencode, libopenaptx, libsmartcols (util-linux) | libnl, libical, libsmartcols: soname only; libsndfile and libvorbis from strings; others not determined | LGPL-2.1 or later (libvorbis, libopus: BSD) | partly | upstream projects of the same names |

### Present, not GPL, and with terms that need their own check

These are not GPL-style, but a recipient should know they are there: `libfdk-aac.so.2.0.1` and `libaac.so`
(Fraunhofer FDK AAC: its own licence, with patent notes; `libaac.so` contains `FDK*` symbols), `libldacBT_enc/abr`
and `libldacdec` (LDAC, Apache-2.0 upstream), OpenSSL 1.1.1f (checked), libcurl, libexpat, zlib 1.2.11
(checked), libevent, libpcre, libjpeg 9, `libupnp` (used by `dmrd`), `shairport`, `thttpd`, `adbd` (built from
android-tools 4.2.2+git20130218, read from its path string; Apache-2.0 upstream), and Broadcom's
`bsa_server`, `brcm_patchram_plus` and the Wi-Fi and Bluetooth firmware under `/lib/firmware/` (`*.hcd`,
`cyw43438-*.bin`, `fw_bcm43438a1.bin`, nvram files), which are Broadcom/Cypress blobs. We have not read
any of their licence terms.

HiBy's own binaries (`hiby_player`, `sys_server`, `dmrd`, `cgic_deamon`, `libhardware2.so`,
`libutils2.so`, `libwma.so`, `libdsd2pcm.so`, the resources) are proprietary. We did not take apart
`hiby_player` (5.6 MB) or the other HiBy binaries to see whether they hold statically linked GPL code;
a string scan found `samba` and `libvorbis.so` in it, and nothing else of note.

dropbear, sshd and any telnet or ftp server: none found in the image (checked: file names and
BusyBox's string table). `adbd` is present and **starts at every boot without authentication** (README).

## 5. Offer of corresponding source

For the parts of section 4 that we did not write, and that are under the GPL or LGPL, we offer the
corresponding source, as far as we have it, **for at least three years after this image was published**
(and as long as we offer the image). Ask by opening an issue on <https://github.com/JokerCatz/hiby-baseos>.
For most components, the upstream release named in the table is that source; we hold no changes to
them (checked only for the files in section 3, layers 3 to 8: everything else is as HiBy built it). The
source for our own parts (layers 3 to 8) is in this repository, at the commit the release names, and
nothing else is needed to rebuild them from the base file.

We cannot give you what we do not have. See the next section.

## 6. What is not resolved

1. **The kernel's corresponding source.** We do not have the source of HiBy's exact kernel build. The
   public build kit is the nearest thing; we have not shown that it reproduces this binary. HiBy, or
   Ingenic's SDK, are the parties who hold it. Anyone who needs it should ask HiBy as well.
2. **Eleven module binaries** have no public source that we found (section 4), and `cywdhd.ko`
   (the Wi-Fi driver) is licensed `GPL and additional rights`, whose exact terms we have not read.
3. **Patches HiBy or Buildroot applied** to glibc, BusyBox, BlueZ, bluez-alsa, wpa_supplicant and other
   packages are unknown to us. Version strings are the stock upstream's; whether the code is stock was
   not checked.
4. **Versions not determined**: D-Bus, GLib (full), strace, mtd-utils, i2c-tools, hexedit, bc, lsof,
   mpg123, libnl, libical, libqrencode, libsmartcols, and the small tools in the last rows.
5. **No license texts or notices in the image.** HiBy's build ships none. The licences are named above and
   are in the upstream sources.
6. **Terms of the non-GPL third-party blobs** (FDK AAC, Broadcom firmware, LDAC, HiBy's own) are
   unread, and we cannot say they allow redistribution. This is why section 1 has a take-down route.
7. **Static GPL code inside HiBy's binaries**: not examined.
8. **The scan was quick**: names, strings and a file-by-file comparison. It is not an audit.

## 7. How to flash it

1. Read [docs/SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md) first, all of it, including the warning on
   volume (the image has no volume limit of its own).
2. **Keep HiBy's stock 1.4 `.upt` at hand**, and know how to give it to a device that does not start
   (a spare SD card with it as `r3proii.upt` in the card's root, or a card reader). Stock images:
   <https://github.com/hiby-modding/hiby_os_crack/tree/main/r3proii/firmware/original> or HiBy's own
   download page. The recovery path (power off, hold Volume Up + Power until the HIBY logo; the updater
   flashes `r3proii.upt` from the card's root) has been tried on one R3 Pro II.
3. Check the SHA-256 (section 2), then copy the image to the card's root as `r3proii.upt`, and start the
   update the way HiBy's firmware update does (Settings, or the key combination above).
4. On the first boot, a card with a frontend (such as [hiby-shell](https://github.com/JokerCatz/hiby-shell))
   is needed: BaseOS has no interface of its own, and without one it shows a "no frontend" picture. The card runs code at boot, as
   root; ADB is on and has no authentication. See the README's warning list.

**No warranty.** The image and this notice are provided as they are, without warranty of any kind. You
flash at your own risk. You may brick the device; it may void your warranty; a software fault may drive
the output to full scale.
