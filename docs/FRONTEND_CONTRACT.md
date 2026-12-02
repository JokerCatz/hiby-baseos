# Frontend contract (draft v0)

> **Draft, only partly built.** `hibyctl` and `hibyctld` do not exist, so everything below that relies
> on them does not apply: **no volume limit or other safety check sits below a frontend**, and each
> frontend has to apply its own ([SAFETY_AND_RECOVERY.md](SAFETY_AND_RECOVERY.md#hearing)). `baselaunch`
> also does not implement `BASEOS_SOCK`, `chooser_key`, `copy_to_tmp`, the rescue menu (its rescue is
> ADB plus the stock player) or the handover guarantees listed at the end. See
> `base/overlay/usr/bin/baselaunch` for what it does.

A frontend is anything that draws on `/dev/fb0` and reads `/dev/input/event*`. BaseOS launches it and
recovers from it. This contract is deliberately small so existing projects can adopt it in an afternoon.

## Installation layout (on SD card)

Everything of BaseOS's and of its frontends is under `_r3proii/` on the card; the rest of the card is the
owner's. Inside it, these are BaseOS's: `config.ini`, `logs/`, the files `baselaunch`, `stock-once`,
`rescue` and `rescue-now`, and the folders `frontends/` and `tmp/`. **A frontend keeps everything of its
own in `frontends/<id>/`** - programs, assets, settings, records and caches - and its scratch files in
`tmp/<id>/`. It makes nothing else in `_r3proii/`, so that two frontends never mix their files and removing
one is removing its two folders.

```
/usr/data/mnt/sd_0/_r3proii/frontends/<id>/
    manifest.ini
    launch.sh          # entry point, executable
    ...                # binaries, assets
```

`manifest.ini`:
```ini
[frontend]
id = compas            ; [a-z0-9_-], equals directory name
name = Compás Player
version = 1.2.0
contract = 0           ; contract version this frontend targets
devices = r3proii,r1   ; supported device ids (from hibyctl info device)
```

## Selection
`/usr/data/mnt/sd_0/_r3proii/config.ini`:
```ini
[launch]
default = compas
chooser_key = KEY_VOLUMEUP   ; hold at boot to open chooser (key name to be verified → Q-009)
```

## Environment passed to `launch.sh`
| Variable | Example | Meaning |
|---|---|---|
| `BASEOS_CONTRACT` | `0` | contract version |
| `BASEOS_DEVICE` | `r3proii` | device id |
| `BASEOS_FB` | `/dev/fb0` | framebuffer |
| `BASEOS_SCREEN` | `480x720` | native resolution |
| `BASEOS_INPUT_KEYS` | `/dev/input/event0` | one key device (resolved at runtime); keys span `event0`, `event2` and `event3`, so read them all ([measurements/0002](../measurements/0002-input-mapping.md)) |
| `BASEOS_INPUT_TOUCH` | `/dev/input/event1` | touch device (resolved at runtime) |
| `BASEOS_SD` | `/usr/data/mnt/sd_0` | SD mount |
| `BASEOS_DATA` | `/usr/data/mnt/sd_0/_r3proii/frontends/<id>/data` | writable data dir for this frontend |
| `BASEOS_SOCK` | `/run/hibyctl.sock` | event socket, if hibyctld runs |
| `BASEOS_CHARGE_STATE` | `/run/baseos-charge` | one word, see "Charging" |
| `PATH` | includes `/usr/bin` | `hibyctl` available |

## Charging
While a frontend runs, baselaunch follows the charger every 5 s (2 s while a new connection is being
judged; unplugged, it reads one file), sets the indicator LED, and keeps one
word in the file `$BASEOS_CHARGE_STATE`. A frontend only reads it; if the file is missing, nothing is
known from BaseOS (`/sys/class/power_supply/mp2731-charger/status` says whether the chip is charging;
`battery/status` does not: it reads `Discharging` while charging).

| word | meaning | LED |
|---|---|---|
| `unplugged` | no cable | dim sky blue (pattern 12): the machine is on |
| `checking` | plugged in, nothing to say yet | left as it was |
| `charging` | charging, below 95 % | sky blue, slow blink (13) |
| `full` | full, or charging or resting at 95 % or more | sky blue (3) |
| `unstable` | the charger keeps dropping, or a minute on a cable without charging below 95 % | magenta (10) |

While the input is held at 500 mA the LED is **yellow-green** instead of sky blue: `charging` 15 (slow
blink), `full` 14. On an image without them, the stock green (8). With a cable, the file
`$BASEOS_CHARGE_INPUT` holds the input current allowed, in uA (`500000` or `2000000`): a frontend may show
the two apart. It is what the source may draw, not what flows. No file with no cable.

**Input current.** baselaunch keeps `mp2731-charger/input_current_limited` at `500000` until the other end
is known to give more, and then writes the driver's own `input_limit` (2000000): at once where
`fusb302-typec-source/current_max` reads above 0, or 5 s after the cable where the USB controller's state
is `powered` or `not attached` (a charger). With no cable, with a computer that says no current (a C-to-A
cable), and where the state cannot be read, it stays at 500 mA; so a charger gets 500 mA for its first
seconds. 2000000 is written back when the monitor stops. HiBy's player limits to 500 mA when a computer
configures the port ([measurements/0045](../measurements/0045-the-input-current-on-a-computer.md), where
the readings behind the rule are; it has run on the device with five kinds of connection, once each, at
99 %). The rule runs even with the indicator switched off.

**Charge limit.** `[charge] limit` in `config.ini`: `99` (the default), `80`, `70`, `60`, or `100` for
none; read when the monitor starts. At the limit baselaunch writes `0` to
`mp2731-charger/step_charging_enabled` and `1` again 3 % below; the word then is `full`. **Only while
`fusb302-typec-source/current_max` reads above 0**; with a source that does not say (a C-to-A cable,
for one) there is no limit and the battery charges to full. If the charger drops during or after a
hold, that connection gets no more holds. Charging is given back (`1`) when the cable goes, when the
current or the level cannot be read, and when the monitor stops or starts. By hand, 2026-12-01, one
run each at 98-99 %: on a computer with a C-to-C cable, 3 min stopped (no current into the battery, the
input online, the level unchanged) and a clean start; with a C-to-A cable the start left the charger
dropping. **Not tried:** this code on the device, a start after 3 % of fall, lower levels, long holds,
a suspend (nothing runs then, so a hold stays), power off.

`unstable` from dropping stays until the cable is out; a frontend should say so and suggest plugging in
again. No current or time to full is given:
this board cannot measure them (measurements/0023). Patterns 12 and 13 are added to the image by
`tools/add_led_patterns.sh` ([LED.md](LED.md)); on an image without them, 3 and 6 (orange slow blink) serve. `[led]
pattern = off` in `config.ini` keeps the LED dark; the charger is followed all the same. The LED has not
been seen through a suspend.

## Rules for frontends
1. Use `hibyctl` for hardware settings: output port, volume, gain, filter, backlight, sleep, BT, USB mode.
   Don't write `amixer`/sysfs directly (it will work, but bypasses safety and can desync state).
2. Call `hibyctl audio prepare …` before opening ALSA and `hibyctl audio release` after closing.
3. On `SIGTERM`: close ALSA, restore backlight, exit within 2 s. `SIGKILL` follows.
4. Exit codes: `0` = user chose "exit to launcher", `10` = "switch to frontend in `$BASEOS_DATA/../next`",
   `11` = reboot, `12` = power off, anything else = crash.
   To hand the *next boot only* to the stock player, create `<card>/_r3proii/stock-once`, sync, and exit
   `11`. baselaunch removes the note before starting stock, so the boot after that returns to the frontend.
5. Never stop adbd, never write `/dev/mtd*`, never flash.
6. Store settings under `$BASEOS_DATA`, not in the rootfs.
7. Do not write file data to `/tmp`: it is RAM, of 56 MB in all. Scratch files go on the card, under
   `_r3proii/tmp/<id>/` (it makes the folders itself).

## Rescue mode (baselaunch)
Entered when there is no frontend it can start, when one exits within 10 s three times in a row, when
one exits with `0`, or when `<card>/_r3proii/rescue-now` exists at boot. ADB is on, and the stock player
is started. If the card is mounted, the reason is written to `_r3proii/rescue` and the log to
`_r3proii/logs/`.

When something went wrong, a picture says what for 8 s first (in English; BaseOS speaks only about its
own part, never about what a frontend found wrong with itself):

| picture | when |
|---|---|
| `no-card` | no frontend, and no card is mounted |
| `no-frontend` | the card is mounted, but holds no frontend that can be started |
| `frontend-stopped` | three short runs in a row |

An exit with `0` and `rescue-now` were asked for, and show nothing. The pictures are
`/usr/share/baselaunch/*.rgb565.gz`, made by `tools/make_screens.py`; there is no program behind them.
A frontend that finds its own files missing or damaged shows that itself.

Not implemented: a menu to pick another frontend, USB mass storage, reboot or power off, and a key held
at boot to ask for it.

## Handover between frontends
baselaunch guarantees before starting the next frontend: previous process group dead, `hibyctl audio release`
called, backlight on, fb cleared. (Addresses the "audio needs reboot after switching" issue → Q-006.)
