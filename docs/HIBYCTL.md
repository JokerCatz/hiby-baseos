# hibyctl — backend API (draft v0)

> **Not built.** There is no `hibyctl` program, library or daemon. Everything below, including the
> volume cap, `--force` and the exit codes, is a draft of an API that does not exist, and nothing
> enforces it. The hardware rules that were measured live in hiby-shell's `src/core/hal.c`. For the
> volume limits that really apply, see [SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md#hearing).

CLI first; the C library and socket expose the same operations. Output is `key=value` lines;
`--json` for JSON. Exit code 0 = ok, 2 = bad args, 3 = refused (safety), 4 = hardware error.

Every command's implementation must come from a **[VERIFIED]** recipe in `docs/recipes/`.
Column "Backed by" says which stock mechanism it is expected to use; confirm in Phase 1/2.

## info
| Command | Output | Backed by |
|---|---|---|
| `info device` | `device=r3proii fw=1.4 kernel=4.4.94` | `/usr/resource/config.json`, uname |
| `info caps` | ports, rates per port, dsd mode, codecs | `ot_devices.json` + measurement |

## audio
| Command | Notes | Backed by |
|---|---|---|
| `audio ports` | list ports + `present=0/1` | `/sys/class/switch/*/state` (Q-005) |
| `audio port get` / `set <headset\|balance\|lineout\|spdif\|bt\|auto>` | allows routes 1–4 only (1 lineout, 2 headset, 3 balance, 4 S/PDIF); 0 wedges the driver, 5–7 restart the device — see Q-021 | `Output Port Switch`, `Balance Lineout En` |
| `audio volume get` / `set <0-100>` | per-port; capped at lock level; `--force` needed above warn level | gain table → `Left/Right Playback Volume` |
| `audio gain get` / `set <low\|mid\|high>` | switches volume table | LDB/MDB/HDB (Q-004) |
| `audio dsdgain set <0..-12>` | | `DSDGain` (Q-007) |
| `audio filter list` / `set <n>` | | `Digital Filter`, `hm100/filter_path` (Q-008) |
| `audio mute <on\|off>` | | `Soft Mute` / `Mute Output` |
| `audio prepare --rate R --format F [--dsd dop]` | before a frontend opens the PCM; mutes, sets clocks if needed | Q-006 |
| `audio release` | after close; unmute policy | Q-006 |
| `audio device` | prints ALSA device string for current port (`hw:0,0`, `hw:0,1`, `bluealsa:…`) | |

## power
| Command | Backed by |
|---|---|
| `power battery` → `percent= voltage_mv= charging= health=` | `/sys/class/power_supply/*` (Q-013) |
| `power charge-limit get/set <mA>` | `mp2731-charger`, `usb/constant_charge_current_max` |
| `power backlight get/set <0-255>` / `power screen <on\|off>` | `backlight_pwm0/{brightness,bl_power}` |
| `power sleep` | `bt_suspend` → `echo mem > /sys/power/state` → `bt_resume` (Q-014) |
| `power off` / `power reboot` | `poweroff` / `reboot` |

## bt
| Command | Backed by |
|---|---|
| `bt power <on\|off>` | `bt-adapter --set Powered`, `bt_enable/bt_disable` |
| `bt scan [seconds]` → devices | `bluetoothctl` / `bt-adapter -d` |
| `bt pair|connect|disconnect|remove <mac>` | `bt-device` |
| `bt list` (paired, connected) | `bt-device -l` |
| `bt codec get/set <sbc\|aac\|aptx\|aptx-hd\|ldac\|uat>` | `bluealsa-cli codec …` (Q-015) |
| `bt sink <on\|off>` (receiver mode) | extra `bluealsa -p a2dp-sink` (Q-016) |

## usb
| Command | Backed by |
|---|---|
| `usb state` → `cable= mode= host=` | udc state, `power_supply/usb/online`, typec |
| `usb mode <adb\|storage\|dac\|none>` | `adbon`/`adboff`, `usb_dev_mass_storage.sh`, `uac_device_config.sh` (Q-017) |

## input
| Command | Notes |
|---|---|
| `input devices` | resolves key / touch / headset-button event nodes by name |

## Events (hibyctld socket, one JSON object per line)
```json
{"ev":"jack","port":"balance","present":true}
{"ev":"battery","percent":81,"charging":true}
{"ev":"usb","cable":true}
{"ev":"bt","state":"connected","mac":"AA:BB:…","codec":"ldac"}
{"ev":"key","code":"KEY_POWER","action":"short"}
```
