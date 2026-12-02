# Rootfs manifest (draft)

> A plan, not a list of what is in the image. `hibyctl`, `libhibyctl`, `hibyctld`, the `/etc/mdev.conf`
> line and `baseos_hotplug.sh` were not made (`baselaunch` mounts the card itself). What the overlay
> holds is in `base/overlay/`; the audio driver changes are in [kernel/soc_aic](../kernel/soc_aic/README.md).

Principle: smallest diff from stock. The Rockbox firmware proves 4 files suffice for a launcher.
Removal is optional and only for boot time / space; do it after Phase 3 works.

## Change (Phase 3, minimum)
| File | Change | Why |
|---|---|---|
| `/usr/bin/hiby_player.sh` | `exec /usr/bin/baselaunch` (no reboot on exit) | entry point |
| `/usr/bin/baselaunch` | new | launcher + rescue |
| `/usr/bin/hibyctl`, `/usr/lib/libhibyctl.so` | new | hardware API |
| `/usr/bin/hibyctld` | new (optional) | events |
| `/etc/mdev.conf` | + `mmcblk[0-9]p[0-9] 0:0 660 */usr/bin/baseos_hotplug.sh` | SD mount without depending on sys_server (as Rockbox does) |
| `/usr/bin/baseos_hotplug.sh` | new | mount/umount SD |

## Keep untouched
| Path | Reason |
|---|---|
| `/module_driver/*`, `S11module_driver_default` | all hardware drivers |
| `S10mdev`, `S20urandom`, `S21mount_ubifs`, `S30dbus`, `S40network`, `S39_recovery.recovery` | base system |
| `S80_bt_init`, `/usr/bin/bt_*`, BlueZ, BlueALSA, codec libs, `/lib/firmware/bt_bcm` | Bluetooth |
| `S43wifi_bcm_init_config`, `/usr/bin/wifi_*`, `/lib/firmware/wifi_bcm` | Wi-Fi |
| `/etc/init.d/adb/*`, `/usr/bin/adbon|adboff|adbd` | ADB |
| `/usr/bin/usb_*`, `uac_device_config.sh` | USB modes |
| `/usr/resource/ot_devices.json`, `config.json` | read by hibyctl at runtime (don't copy tables into our repo) |
| `/usr/bin/hiby_player`, `/usr/resource/litegui` | keep initially so "stock player" stays selectable |

## Candidates to remove later (after Q-012 etc.)
| Path | Saves | Condition |
|---|---|---|
| `/usr/bin/hiby_player` + `/usr/resource/{litegui,layout,str,...}` | ~30 MB | when no one needs stock UI |
| `S50sys_server` | a daemon | Q-012: SD mount by hotplug works, Wi-Fi handled elsewhere |
| `shairport`, `dmrd`, samba helpers | space | if no frontend uses them |
| `batd` start in hiby_player.sh | — | gone automatically with the new .sh |

## Size budget
Stock rootfs.squashfs ≈ 33.8 MB (ota_update.in). Check partition size limit before adding files → measure in Phase 0
(`/proc/mtd`).
