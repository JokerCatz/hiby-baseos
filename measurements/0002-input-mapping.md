# 0002 — Input devices and key codes

- Date: 2026-09-21
- Device: R3 Pro II, hiby-mods v1.5, stock UI stopped
- Session: M8 (input), answers Q-009
- Operator: maintainer (pressed the keys), agent: Claude Code
- Raw data: `measurements/results/0002/keys.log`

## Setup

`hiby_player.sh` and `hiby_player` stopped, `hiby-shell --keylog` running as the only UI-less reader.
Each key pressed once with about a second between presses, then two taps on the panel.

## Devices

| Node | Name | Emits |
|---|---|---|
| `event0` | `md-gpio-keys` | 116 `KEY_POWER`, 165 `KEY_PREVIOUSSONG` |
| `event1` | `goodix-ts` | touch (ABS), 330 `BTN_TOUCH`, 116 `KEY_POWER` (declared, not seen) |
| `event2` | `jz adc keyboard` | 114, 115, 163, 164 — the ADC ladder |
| `event3` | `earpods_adc` | 114, 115, 163, 164, 165, 168, 208 — headset remote (not exercised) |

`event0` is `keyboard_gpio_add.ko`, configured by `/module_driver/keyboard_gpio_add.sh`:

```
gpio=PC31 code=116 tag=KEY_POWER        active_level=low  wakeup=true
gpio=PC28 code=165 tag=KEY_PREVIOUSSONG active_level=high wakeup=true
```

Both GPIOs appear in `/proc/interrupts` under those tags, 2 interrupts per press (both edges).

## Physical mapping [VERIFIED]

| Physical button | Node | Code | Kernel name |
|---|---|---|---|
| Left, upper | `event2` | 115 | `KEY_VOLUMEUP` |
| Left, lower | `event2` | 114 | `KEY_VOLUMEDOWN` |
| Right 1 (with indicator LED) | `event0` | 116 | `KEY_POWER` |
| Right 2 | `event2` | 163 | `KEY_NEXTSONG` |
| Right 3 | `event2` | 164 | `KEY_PLAYPAUSE` |
| Right 4 | `event0` | 165 | `KEY_PREVIOUSSONG` |
| Panel | `event1` | 330 | `BTN_TOUCH` |

Touch range from the driver: `X_MAX: 480, Y_MAX: 720, TRIGGER: 0x01`, `Sensor_ID: 0` (dmesg).

**The right-hand transport buttons run next, play, prev from the top.** If the physical order or the
silkscreen says prev/play/next, then the kernel's names for buttons 2 and 4 are swapped with respect to
position, and a frontend should bind by position, not by the kernel's name. To be confirmed → Q-026.

## Conclusions

- **Q-009 answered.** Table above.
- The two GPIO keys sit on a different node from the four ADC keys; a frontend must read **all** key
  devices, not just the one that happens to carry volume.

## Surprises / trap for the next person

Reading several evdev nodes with `poll()` only works if the nodes are opened **non-blocking**. With a
blocking fd the usual "drain until short read" loop blocks inside `read()` after the first burst, never
returns to `poll()`, and every other device goes silent forever. That produced a very convincing false
result here: volume and play reported fine while power, prev and touch looked dead at the input layer,
even though `/proc/interrupts` showed their GPIO interrupts firing. Fixed in hiby-shell `--keylog`;
`platform_fb.c` was already correct.

`getevent` on HiBy OS ignores its arguments (`-p`, `-h`, `-c` …) and never exits, so it cannot be used in
a script. `hiby-shell --keylog <file>` replaces it. Note also that the SD card is mounted with
`delayed_meta`, so a file's size stays 0 until the writer closes it — `ls -l` on a growing capture lies.

## New questions

- **Q-026** Do the silkscreen/physical positions of the right-hand transport buttons match the kernel key
  names (163 `NEXTSONG` above 165 `PREVIOUSSONG`)?
- **Q-027** `event3` `earpods_adc` also declares 168 `KEY_REWIND` and 208 `KEY_FASTFORWARD`. Which headset
  remote gestures produce them?
