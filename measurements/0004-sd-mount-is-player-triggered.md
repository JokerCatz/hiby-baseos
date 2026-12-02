# 0004 — Nothing in the boot sequence mounts the SD card

- Date: 2026-09-21
- Device: R3 Pro II, BaseOS image (hiby-mods v1.5 base + baselaunch)
- Session: boot bring-up; relevant to Q-012
- Operator: maintainer (flashed and rebooted), agent: Claude Code
- Raw data: `/tmp/baselaunch.log` on the device, quoted below

## Observation

With `hiby_player` replaced by `baselaunch`, the SD card never mounted:

```
 3.77  baselaunch start, contract 0
 3.81  adb requested
65.96  sd card did not appear within 60 s
66.00  RESCUE: no valid frontend (wanted 'none')
66.05  falling back to the stock player
```

At uptime 109 s the card **was** mounted. It appeared shortly after rescue started the stock player.

| Fact | Value |
|---|---|
| `/dev/mmcblk0p1` | present from boot (node timestamp = boot time) |
| Kernel filesystems | `vfat`, `exfat` — both built in |
| Stock mount scripts | only `mount_ubifs.sh`, for `/usr/data`. **None for the SD card** |
| `sys_server` | running the whole time, socket at `/var/run/sys_server` |

## Conclusion [VERIFIED]

**The SD card is mounted by `sys_server` on request from `hiby_player`, not by the init scripts.**
Replacing the stock player removes the only thing that ever asks. The card partition is available from
the moment mdev creates the node; nothing is waiting on hardware.

This is a bigger deal than it looks for BaseOS: `hiby_player` is not only the UI, it is also the client
that drives `sys_server`. Anything else `sys_server` does on request — Wi-Fi, Bluetooth pairing, USB
modes — is likely to be equally silent once the player is gone. **Q-012 should be read as "what does
sys_server do only when asked", not "can it run without sys_server".**

## Fix

`baselaunch` mounts the card itself:

```sh
mount -t exfat -o rw,fmask=0022,dmask=0022,iocharset=utf8 /dev/mmcblk0p1 /usr/data/mnt/sd_0
```

falling back to `vfat`, after waiting up to 10 s for the block device (no node = no card inserted).
Measured on device: the mount completes in **0.07 s**, and the frontend starts 0.2 s later — against
60 s of waiting and a fall back to the stock player before.

Stock's own mount options include `delayed_meta`, which the exfat driver applies by default; that is the
reason a growing file's size reads as 0 from the host until the writer closes it.

## New question

- **Q-028** What else does `sys_server` only do when a client asks? Wi-Fi association, BT pairing and USB
  mode switching are the candidates, and each one that turns out to be request-driven is work `hibyctl`
  has to take over rather than inherit for free.
