# The indicator LED under the power button

How BaseOS drives it, what the stock firmware sets up, and what BaseOS adds. Facts from the device
unless marked: **[SOURCE]** read in the third-party rewrite of the driver
([edlf/hiby-custom-kernel](https://github.com/edlf/hiby-custom-kernel),
`boards/r3proii/modules/leds_sgm31324_add`, GPL-2.0), which is not the module the device loads;
**[INFERRED]** worked out from the values. The first look at the LED is
[measurements/0005](../measurements/0005-indicator-led.md).

## Hardware and the one control that works

An RGB LED on an SGMICRO SGM31324 (I2C bus 0, address 0x30) and a white die on pin PF11, in
`/sys/class/leds/sgm31324-leds`.

- **`led_pattern`** picks what the LED shows: 0 dark, N the Nth pattern. Writing it is all it takes.
- **`brightness` and `trigger` change nothing you can see.** [SOURCE]: the driver's brightness function
  is empty. On the device, pattern 3 shows while `brightness` reads 0. So the kernel's triggers,
  `breathing` and the charging ones included, do not drive this LED.
- A pattern is the chip's registers 0-9. Brightness, colour and blinking are all part of the pattern.
- [SOURCE]: a suspend or shutdown turns the LED off, and a resume brings the pattern back. Not seen
  through a suspend on the device.

## How the patterns get there

`/module_driver/leds_sgm31324_add.sh` (HiBy's; not kept here) loads the module and writes words into
`/sys/module/leds_sgm31324_add/parameters/sgm31324`: the bus and pins, `alloc=16` (room for 16),
one `regs=<20 hex digits>` per pattern, numbered from 1 in order, and `register`. Reading the parameter
lists what is loaded. [SOURCE]: nothing can be added after `register`, so a new pattern is a line in
this script, that is, a new image. No driver change is needed.

## Patterns

Colours as the maintainer sees them. The LED's colours are off: "orange" is as red as it gets, and the
colour of pattern 3 is called sky blue in this project's talk (0005 named it cyan-green, and gave the
name sky blue to pattern 1).

### Stock (1-11), loaded by the stock script and left as they are

| n | registers 0-9 | appearance |
|---|---|---|
| 1 | `00 00 00 00 54 00 01 01 07 06` | pale blue ("sky blue" in 0005) |
| 2 | `00 00 00 00 45 00 38 0b 00 00` | orange |
| 3 | `00 00 00 00 54 00 00 06 06 00` | sky blue (cyan-green) |
| 4 | `00 00 00 00 45 00 40 04 00 00` | orange, redder |
| 5 | `00 00 00 00 00 00 00 00 00 06` | dark |
| 6 | `00 1e 7d 00 42 bb 2f 00 00 06` | orange, slow blink (4-5 s) |
| 7 | `00 0e 7d 00 42 66 3f 00 00 06` | orange, fast blink (2 s) |
| 8 | `00 00 00 00 44 00 00 05 00 06` | green |
| 9 | `00 00 00 00 54 00 00 00 0d 06` | blue |
| 10 | `00 00 00 00 51 00 1c 00 05 06` | magenta |
| 11 | `00 00 00 00 00 00 00 00 00 06` | white: the driver lights PF11 instead (`wled_pattern_id=11`) |

The stock player uses patterns by number, which is why BaseOS changes none of them.

### Added by BaseOS (12 to 15)

[tools/add_led_patterns.sh](../tools/add_led_patterns.sh) puts two lines before `register` while an
image is built ([tools/build_image.sh](../tools/build_image.sh)). It stops the build if the script does
not hold exactly the 11 stock patterns and room for 16.

| n | registers 0-9 | appearance | made from |
|---|---|---|---|
| 12 | `00 00 00 00 54 00 00 00 00 00` | sky blue, dim | 3 with both currents at 0, the least |
| 13 | `00 1e 7d 00 68 bb 00 06 06 06` | sky blue, slow blink | 3's colour with 6's timing |

| 14 | `00 00 00 00 45 00 06 0d 00 06` | yellow-green | red and green, steady: a 500 mA input |
| 15 | `00 1e 7d 00 4a bb 06 0d 00 06` | yellow-green, slow blink | 14 with 13's timing |

12, 13 and 14 were seen by writing the registers straight to the chip, 2026-12-01. Of dimmer steps of 3, with
both currents 6 (as stock), 3, 1 and 0, the last two were right for "on, nothing happening".
16 is free.

### Reading a pattern [INFERRED]

This fits every stock colour above and both added ones.

| register | what |
|---|---|
| 0 | 0 in every pattern |
| 1, 2, 5 | blink period, on time and ramp; 0 when steady |
| 4 | which colour channels light: two bits each, from bit 0 red, green, blue: `00` off, `01` steady, `10` blinking. Bit 6 is set in every lit pattern |
| 6, 7, 8 | red, green, blue current: larger is brighter, 0 is the least and still lit |
| 9 | 0x00 or 0x06; its meaning is not worked out |

Any mix of the three currents makes a colour; blinking and fading are the chip's own and cost no CPU.
There is no free animation beyond what these timers do.

## What BaseOS shows

baselaunch writes `led_pattern` only. At boot: 3. While a frontend runs it follows charging
([FRONTEND_CONTRACT.md](FRONTEND_CONTRACT.md), "Charging"):

| state | pattern | without 12 and 13 in the image |
|---|---|---|
| unplugged | 12 | 3 |
| charging below 95 % | 13 | 6 |
| full, or 95 % and more | 3 | 3 |
| charging unstable | 10 | 10 |

While the input is held at 500 mA, charging is 15 and full is 14 (8 without them).

Before the stock player starts, it is put back to 3. `[led] pattern = off` in `config.ini` keeps it
dark.

### The cost of following

Measured on the device, 2026-12-01, 300 looks each, the shell's user and system time less an empty
loop's: about 5.6 ms of CPU a look with a cable in and 0.5 ms without one. At one look in 5 s that is
about 0.1 % of the CPU plugged in and 0.01 % on the battery. What a look costs in current cannot be
measured on this board ([measurements/0023](../measurements/0023-wifi.md)). In a suspend to RAM the
shell is stopped with everything else, and the looks stop with it.

## Trying a new pattern without an image

`i2cset -f -y 0 0x30 <register> 0x<value>` for registers 0-9 writes the LED chip past its driver; the
LED shows it at once. To put the driver's pattern back, write 0 and then the old number to
`led_pattern`. **The charger (0x4b) and the power management chip (0x34) sit on the same bus:** a
wrong address writes to one of them. It needs the maintainer's yes (CLAUDE.md, rule 3); put the
address in a script rather than typing it each time. `baselaunch`'s charge monitor changes the pattern
when the state changes.
