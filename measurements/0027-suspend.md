# 0027 — suspend to RAM works, and the RTC brings it back

- Date: 2026-09-21
- Device: R3 Pro II, Linux 4.4.94
- Why: battery life is the project's first principle, and nothing else on this device moves the
  needle like not running at all. 0023 established that the *draw* cannot be measured here; whether the
  machine can be stopped and restarted is a different question, and that one is answerable.
- Agent: Claude Code.

## It works

`/sys/power/state` offers `freeze standby mem`. Writing `mem` suspends, and the machine comes back:

```
entering mem : 15:36:34          uptime before: 766
returned     : 15:37:00          uptime after : 792
[  766.507376] hbc3000_resume
[  766.700928] <<-GTP-INFO->> System resume.
[  766.701054] keyboard_resume
[  766.705712] earpods_adc_resume
[  766.706000] PM: resume of devices complete after 203.502 msecs
[  766.707207] x1600 pm end!
[  766.707217] Restarting tasks ... done.
```

**Devices resume in 203 ms.** The wake came from an RTC alarm armed one second earlier, so
`/sys/class/rtc/rtc0/wakealarm` is a working way back and the right safety net for any test of this.

Everything checked afterwards was fine:

| after the resume | |
|---|---|
| Wi-Fi | associated and took the same DHCP lease |
| audio | 3.0 s written in 2.73 s wall, device closed cleanly |
| ADB | came back on its own |

`mmc0: Error resetting SDIO communications (-1)` appears in the resume log every time and appears to be
cosmetic: the Wi-Fi SDIO function re-initialises on the next `ifconfig wlan0 up` regardless.

## Answered, 2026-09-21: the power key wakes it

`--suspendtest 30` was run and POWER pressed. The verdict the test wrote to the card:

```
alarm was 30 s
slept 7 s
WOKE EARLY - something other than the timer did it, which means the key works.
```

Seven seconds into a thirty-second alarm. **`KEY_POWER` wakes this device from suspend to RAM**, which
is the last thing standby was waiting on. Q-058 closed.

Two notes for anyone repeating it. The interrupt counters do **not** settle this on their own: the RTC
alarm fires at its appointed time whether or not something else already woke the machine, so
`rtc 1Hz and alarm: 1` is consistent with both answers. Only the elapsed time distinguishes them. And
the answer has to be written to a file - suspending drops USB, killing the shell and the test process
with it, so the first attempt printed the verdict into a terminal that no longer existed.

## What was not answerable from here (now resolved above)

**Whether the power key wakes it.** `md-gpio-keys` has a `power/wakeup` node and `KEY_POWER` is a GPIO
interrupt, so it should - but nobody at this end can press a button, and a player that suspends and
only wakes on a timer is worse than one that never suspends at all.

> **0028 answers most of this.** The stock player suspends the machine on a standby timer - `echo mem >
> /sys/power/state` is in its binary - and arms no RTC alarm, while `md-gpio-keys/power/wakeup` reads
> `enabled`. A shipped player that suspends with nothing to wake it only parses one way. The press is
> still worth doing, but it is now a confirmation rather than a gamble.

`hiby-shell --suspendtest [seconds]` is there for whoever has the device in their hand. It arms the RTC
alarm **first**, always, then suspends; press POWER while it is out and it says whether that woke it
early or whether the alarm did. Either way the machine comes back, which is what makes it safe to run:

```sh
adb shell 'cd /usr/data/mnt/sd_0/hsh && ./hiby-shell --suspendtest 30'
```

Until that says "WOKE EARLY", nothing should suspend this device automatically.

## A warning about testing this over ADB

`adbd` does not survive the suspend cleanly. The device resumed at 15:37:00 and was enumerated on the
host the whole time - `ingenic/composite-adb/<serial>`, answering USB control transfers, so plainly
alive - but `adb devices` showed nothing for several minutes before it returned by itself. A
`USBDEVFS_RESET` from the host did not hurry it along.

So: **a suspend test costs several minutes of no shell**, and looks exactly like a bricked device while
it is happening. Do not run one while something else is in flight, and do not conclude anything is
wrong until the device has had five minutes.

## One consequence for code already written

`CLOCK_MONOTONIC` does not advance across a suspend; `/proc/uptime` and the wall clock do - both moved
by the full 26 s here. Everything in this player that times anything uses `CLOCK_MONOTONIC`
(`stream.c`, `wifi.c`), which means after a resume those timers behave as if no time passed. That is
the harmless direction - a reconnect budget restarts rather than expiring while nobody was awake - but
it is worth knowing before anything is timed the other way.

## Confirmed through the player, 2026-09-21

`hiby-shell` now has a standby timer (off by default). With it set to 15 s on the device, and an RTC
alarm armed as a safety net:

```
[  739.823401] PM: early resume of devices complete after 0.668 msecs
[  740.007030] PM: resume of devices complete after 183.610 msecs
[  740.008259] x1600 pm end!
```

One suspend, one resume, 183 ms. Note the markers: this kernel prints `x1600 pm end!` and
`PM: resume of devices complete`, and **not** `PM: suspend entry` - grepping for the latter returns
zero on a boot that certainly suspended, which is a good way to conclude the wrong thing.

The wake was the alarm, not a key. That half is still outstanding.

## The display does not survive it unless it is switched off first

This is the reason a working suspend is not the same as a
usable one. **Suspending with the panel running leaves it dead**, and nothing repairs it afterwards.

What it looks like: the framebuffer still holds a correctly drawn, current frame - pulled off the
device and viewed as a PNG, not guessed - `fb0/state` reads 0, the backlight lights, and the panel
shows nothing.

Everything below was tried on the device, in this order. **Every one returned success and left the
screen black:**

| attempted repair, after the resume | result |
|---|---|
| `FBIOBLANK` POWERDOWN then UNBLANK | rc=0, black |
| filling **both** framebuffers by hand, then `FBIOPAN_DISPLAY` + `FBIOPUT_VSCREENINFO` | rc=0, black |
| restarting the player, so /dev/fb0 is opened, mapped and initialised afresh | drew a new frame, black |
| `rmmod lcd_st7701_sbtc033001` to re-run the panel's init | **kernel panic and reboot** |

By the time any of those run, the driver believes the panel is already on, so an unblank has nothing to
do. The panel is an ST7701 on bit-banged SPI (`lcd_spi_sck` PA00, `lcd_spi_mosi` PA01, `lcd_spi_cs`
PB04, `lcd_rst` PB05, rails `bldo1`/`bldo2`) whose initialisation is sent **once, at probe**.

**The fix is order.** Power the panel down *before* the suspend and unblank it after:

```c
int fb = open("/dev/fb0", O_RDWR);
ioctl(fb, FBIOBLANK, FB_BLANK_POWERDOWN);
/* ... echo mem > /sys/power/state ... */
ioctl(fb, FBIOBLANK, FB_BLANK_UNBLANK);
```

That is what the stock player does - its error strings carry both `FB_BLANK_POWERDOWN` and
`FB_BLANK_UNBLANK` against `/dev/fb0`, which is a pair, not a repair.

**It must be the ioctl.** `/sys/class/graphics/fb0/blank` accepts writes and ignores them: write 4 and
`state` still reads 0. Any code that goes through that attribute does nothing at all, silently.

Verified by hand three times, including a sixty-second sleep: one press on POWER, the screen
comes back, and the interface responds.

## And the press that wakes it may never reach the program

Two plausible ways to come back, and only one of them works.

Turning the screen on at resume means the waking press then arrives with the screen already on, where
the power key means "turn the screen off" - the backlight flashes and goes dark. Leaving the screen off
so that press can turn it on is tidier and fails completely: **the press is consumed as a wake event
and is never delivered**, so nothing happens and the device looks dead.

So: turn the screen on at resume, and ignore keys for about a second and a half afterwards. One press
then wakes it whichever way the hardware behaves.

## Testing this needs a button, not a timer

Waiting out a standby timer to test a suspend is a poor way to test a suspend, and it has a trap: after
a resume **`adbd` takes minutes to come back, which is longer than the next standby timeout** - so the
device suspends again before the shell returns and is unreachable indefinitely. That happened three
times in one session, and twice it took a physical power press to recover.

What solved it: a **Sleep now** button on the Hardware test page, one second of
delay so the touch finishes and a finger can reach POWER. During development the standby timer stays at
never and the button does the testing.

## One self-inflicted confusion, recorded so it is not repeated

Keeping the panel dark during development by writing `0` to the backlight **behind the player's back**
desynchronises `hal`'s idea of the screen from the hardware: it still believes the screen is on. The
power key then reads as "turn the screen off" on a screen that is already dark, and the first press
appears to do nothing. Symptoms that were blamed on the resume path came from this.

To keep the screen dark, set the player's own idle timeout and let it turn the screen off. Do not write
the backlight directly.

## Conclusions

- Suspend to RAM works, resumes in ~200 ms of device time, and Wi-Fi and audio survive it.
- The RTC alarm is a reliable way back and should be armed before any experiment.
- The power key as a wake source is **unverified** and blocks using this for real.

## Surprises / new questions

- **Q-058** Does the power key wake it? Run `--suspendtest`. Everything else waits on this.
- **Q-059** What does a suspended device draw? Unmeasurable here, like everything else in that family
  (0023), so the case for suspend rests on "not running" rather than on a number.
- **Q-060** `adbd` not surviving suspend would matter to development if suspend became automatic.
