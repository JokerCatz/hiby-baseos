# 0005 — The indicator LED in the power button

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image, hiby-shell running
- Operator: maintainer (named every colour by eye), agent: Claude Code
- Method: `hiby-shell` Hardware test → Indicator LED, one pattern at a time

> **Correction, 2026-12-01.** "The kernel decides when it is on" below was inferred from `brightness`
> changing, not from looking at the LED, and does not hold: in the third-party rewrite of the driver the
> brightness function does nothing and `led_pattern` alone lights the LED, which fits the device (pattern
> 3 showing with `brightness` 0). So the suggested charging trigger never blinked anything. Blinking is
> part of a pattern's registers (loaded by `/module_driver/leds_sgm31324_add.sh`); two patterns written
> straight to the chip, a dim and a blinking sky blue, were seen as predicted. Also `battery/status`,
> which the `battery-*` triggers follow, reads `Discharging` while charging.

## The hardware

One RGBW package under the power button. `/sys/class/leds/sgm31324-leds`:

| Attribute | Meaning |
|---|---|
| `led_pattern` | **which of 12 preprogrammed patterns** — this is the colour |
| `brightness` | 0–255, and what a kernel trigger drives |
| `trigger` | standard LED-class triggers, plus `breathing` (with `breaths_per_min`, `invert`) |

RGB is an SGM31324 on i2c bus 0, address 0x30, loaded with 11 register patterns at boot by
`/module_driver/leds_sgm31324_add.sh`. The white die is a separate GPIO, `PF11`, which the driver owns
as pattern 11 — `echo 171 > /sys/class/gpio/export` fails because the driver holds it, so
**white and a colour cannot be lit at the same time** through the stock interface.

## Pattern table [VERIFIED]

| Pattern | Appearance |
|---|---|
| 0 | off |
| 1 | sky blue |
| 2 | orange |
| 3 | cyan-green |
| 4 | orange, redder than 2 |
| 5 | off |
| 6 | **orange, slow blink** — 4–5 s period |
| 7 | **orange, fast blink** — 2 s period |
| 8 | green |
| 9 | blue |
| 10 | magenta (reads as blue + orange) |
| 11 | white (the GPIO die) |

Patterns 6 and 7 blink **inside the LED chip**. No CPU, no timer, no wakeups — the SoC can be asleep.
That is a meaningfully different cost from the `breathing` trigger, which is a kernel timer.

## How colour and trigger combine [VERIFIED]

A trigger writes `brightness`; it never touches `led_pattern`. Verified by setting pattern 9 and binding
`breathing`: `brightness` went to 237 while `led_pattern` stayed 9.

So: **user space picks the colour once, the kernel decides when it is on.** The consequence is that there
is exactly **one colour at a time, globally**. "Blue for Bluetooth and orange for charging, at the same
time" is not something a trigger can do; it needs user space to arbitrate, which costs wakeups.

Given the project's performance-and-battery-first rule, the LED should carry **one** meaning, chosen once.

## Triggers that are actually wired here

`rfkill0` (bluetooth), `rfkill1`/`rfkill2`/`rfkill3` (wlan, brcmfmac, hci0), `mmc0`, `mmc1`,
`mp2731-charger-online`, `fusb302-typec-source-online`, `battery-charging`, `battery-full`,
`battery-charging-or-full`, `battery-charging-blink-full-solid`, `nand-disk`, `breathing`,
plus `usb-online`, `ac-online` and the `axp_battery-*` family.

**`usb-online` and `ac-online` are dead here:** `/sys/class/power_supply/{usb,ac}/online` both read 0
with USB connected. The live charger node is **`mp2731-charger`** (`online=1`, `status=Full`), matching
the `axp_battery` decoy in measurement 0001 — this board has several power_supply nodes and only some
are real. Use `mp2731-charger-online`, or the `battery-*` family which reads the real `battery` node.

## Suggested default, for when the LED is wired up

Charging is the one state a music player most needs to show while its screen is off:

```sh
echo 2 > /sys/class/leds/sgm31324-leds/led_pattern     # orange
echo battery-charging-blink-full-solid > /sys/class/leds/sgm31324-leds/trigger
```

Blinking while charging, solid when full, entirely in kernel. Nothing for a frontend to poll.

## New question

- **Q-029** The driver takes patterns as raw register writes (`echo regs=... > sgm31324`) and was given
  `alloc=16` with 12 used. Can slots 12–15 be filled at runtime to get arbitrary colours, and is the
  SGM31324 register layout worth reverse engineering? Low priority: 12 colours already exceed what a
  one-meaning indicator needs.
