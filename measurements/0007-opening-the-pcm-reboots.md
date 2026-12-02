# 0007 — Opening the PCM without the SA devices reboots the device

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image, hiby-shell running, stock player **not** running
- Session: audio bring-up, first attempt. Answers Q-011.
- Safety: both jacks confirmed empty first, and the only thing played was `/dev/zero` — digital silence,
  which produces no signal at any volume. Nothing was at risk of being heard.

## What happened

```sh
aplay -D hw:0,0 -t raw -f S16_LE -r 44100 -c 2 /dev/zero &
```

The device **rebooted within about two seconds**. Not a crash of the player, not a hang: kernel uptime
reset, `/tmp` was cleared, and `baselaunch` came back up from scratch. No `pstore`, no `/proc/last_kmsg`,
and the kernel console is a UART (`ttyS2`, 3000000 baud) we are not connected to, so there is no
post-mortem. The board has an `ingenic watchdog`, which is the likely mechanism.

## Why

The stock player keeps `/dev/sa_hgl_dma` open for its whole life — visible in its fd list in
measurement 0001 — and `/dev/sa-config` exists beside it. `sa_sound_hbc3000` is the clock and DSD helper
whose firmware is pushed over SPI at boot. Opening the PCM is evidently **not** sufficient on its own:
something in that chain has to be set up first, and without it the I2S/DMA path faults hard enough to
take the system down.

**Q-011 answered, and more sharply than the question asked.** `/dev/sa_hgl_dma` and `/dev/sa-config` are
not optional extras to investigate later. They are a precondition for touching `hw:0,0` at all, and
skipping them costs a reboot.

## Second finding: volume cannot be set while the PCM is closed

Writing `Left/Right Playback Volume` with the stream closed is accepted and silently does nothing:

```
closed: numid1=0
write 255 -> still 0
```

Tried twice, from a shell and from our own code. The codec only latches the value once the stream is up.

This kills the "arrive quiet at startup" idea, which was the plan half an hour ago. **Muting has to be
part of opening the stream**: open, write the attenuation, and only then write samples. Until the first
sample is written the register reads 0, which is full scale — so the window between open and first write
is the dangerous one, and it is the window our audio layer must close.

## Third finding: a reboot is now almost invisible

`baselaunch` brings the UI back in 4.5 s, so a reboot looks like a brief flash of the boot logo. It
went completely unnoticed by someone who was not watching the screen. Before `baselaunch` the device would
have landed in the stock player and the restart would have been obvious.

**When something inexplicable happens, check `/proc/uptime` first.** A mysterious state change that looks
like a bug may be an unnoticed restart.

## What this changes

The next step is not "try again more carefully". It is to watch the stock player do it:

1. Stop our frontend, run `/usr/bin/hiby_player` under `strace`, and capture what it does with
   `/dev/sa_hgl_dma` and `/dev/sa-config` before and during a PCM open.
2. Reproduce that sequence in a small standalone tool, with silence, jacks empty.
3. Only then let the frontend near the audio path.

Nothing in the frontend may open `hw:0,0` until step 2 works.
