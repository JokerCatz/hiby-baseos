# 0008 — How the stock player opens the audio path, and what we still cannot do

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image. Traced by booting straight into the stock player.
- Method: `baselaunch` gained `[launch] default = stock` + `strace = 1`, so the stock player starts at
  ~4.5 s of uptime with the DMA buffer still available. An MP3 was played.
- Raw data: `measurements/results/0008/stock-trace.log`

## CORRECTION: /dev/sa_hgl_dma is graphics, not audio

The section below was written believing this device was the audio path's missing precondition. Reading
the driver afterwards shows it is not. `sa_hgl_dma.ko` is SmartAction's **user DMA** engine:

```
sahd_mmap   -> io_remap_pfn_range        (maps the buffer to user space)
sahd_write  -> dmaengine_prep_interleaved_dma   (2D block movement)
description = "Smartaction user dma driver"
```

Interleaved DMA over a 6 MiB mmap'd buffer is blitting, not sample delivery, and `[SAUD]` is
"SmartAction User Dma". It also explains something we saw and mis-filed: when the stock player's own
open failed with ENOMEM, it **ran but drew nothing** - the screen was seen frozen on our
last frame and the UI unresponsive. That was its compositor losing its DMA, not audio failing.

`/dev/sa-config` is out too: `sa_config_module.ko` uses only `strlen`, `strcat`, `copy_to_user` and
`printk`, and its strings are `r3proii` and `no support other cmd`. Its two ioctls, **0xFFFF00F0** and
**0xFFFF00F1**, return a model string. It is a "what device am I" query.

**So both of the devices we suspected are ruled out, and why opening `hw:0,0` reboots the machine is
still unknown.** `baselaunch` keeps the claim behind `[launch] claim_dma = 1`, off by default, because
holding 6 MiB of a 56 MiB machine for a wrong reason is worse than not holding it.

The measurement below stands on its own and is worth keeping.

## The DMA buffer allocation is still a real constraint

`/dev/sa_hgl_dma` allocates **6 MiB of physically contiguous memory at open()**
(`sahd_hgl_mem_size=6291456`). There is no `rmem=` on this kernel's command line, so `rmem_manager`
logs `no remem set, use kmalloc` and the allocation competes with everything else on a 56 MiB machine.

| When | Result |
|---|---|
| 4.4 s uptime, 16.6 MB free | **succeeds** |
| 273 s uptime, 2.3 MB free | fails, ENOMEM — kernel dumps an allocation failure |
| 6 min uptime, 9.6 MB free | fails — 9.6 MB free is not 6 MB **contiguous** |

That is why the stock player opens it during boot and never lets go, and why it failed when we started it
by hand at 273 s. `baselaunch` now claims it at **4.4 s** and holds it on fd 9, which survives the exec
into the card's copy and is inherited by every frontend.

There are **no ioctls on that fd at all** in the trace. Opening it is the whole ritual.

## The PCM sequence is ordinary ALSA

Pressing play produced, on `/dev/snd/pcmC0D0p`:

```
open(O_RDWR)
SNDRV_PCM_IOCTL_INFO
SNDRV_PCM_IOCTL_HW_PARAMS     122 ms      <- the slow one
SNDRV_PCM_IOCTL_SW_PARAMS
SNDRV_PCM_IOCTL_SYNC_PTR
SNDRV_PCM_IOCTL_HW_REFINE
SNDRV_PCM_IOCTL_PREPARE       233 ms      <- the other slow one
SNDRV_PCM_IOCTL_WRITEI_FRAMES ...         ~10 ms apart
```

An earlier open/`HW_REFINE`/close pair is just a capability probe. Nothing proprietary happens between
the open and the first write, and `/dev/sa-config` is not touched at play time. The two slow ioctls are
where the clock chip is configured — a plausible origin for `WriteDelay`/`CloseDelay` = 30 (Q-010).

So a frontend can use plain ALSA. No private protocol to reimplement.

## The reboot is not about the DMA buffer [VERIFIED the hard way]

With `baselaunch` holding the buffer, `aplay -D hw:0,0` on digital silence **still rebooted the device**.
Twice. Combined with the correction above - the buffer is for graphics - the buffer was never the answer.

What is left, from the trace: the stock player performs exactly **four** `SNDRV_CTL_IOCTL_ELEM_WRITE`
calls, three during startup and **one 1.0 s before the real PCM open**. strace cannot show which control
or what value, because the argument is a pointer to a struct.

That is the next thing to find out, and it can be found without opening anything: poll
`amixer -c 0 contents` while the stock player starts and plays, and diff. Read-only, no risk.

**Safety rule 4b stands and was not strict enough.** "Until the SA setup sequence is known" was read as
"until part of it is known". Opening `hw:0,0` remains forbidden until a test reproduces the full startup
sequence and survives.

## What to do next, without touching the PCM again

1. **Read the drivers.** `sa_config_module.ko` and `sa_hgl_dma.ko` are on the device and in the extracted
   rootfs, and the Bootlin toolchain has `mipsel-linux-objdump`. The ioctl numbers and what they expect
   are in there. This costs nothing and risks nothing.
2. **Trace again with `mmap` included**, and with `-v -s 256` so the ioctl arguments are visible.
3. Only then reproduce the sequence in a standalone tool, on digital silence with the jacks empty.

## Side findings

- The stock player pans the framebuffer with `ioctl(fb, FBIOPAN_DISPLAY)` on every UI update —
  independent confirmation of measurements/0003.
- A DLNA thread polls `open("/tmp/dlna_reset")` **every ~100 ms, forever**, whether or not DLNA is in use.
  On a battery-powered player that is a wakeup ten times a second for nothing. Worth remembering as an
  example of what not to do.
- `baselaunch` booting straight into the stock player, optionally traced, is now permanent
  infrastructure: `[launch] default = stock`, `strace = 1`, `strace_seconds = N`. It restores the normal
  frontend by itself afterwards, so a comparison run costs one reboot and no cleanup.
