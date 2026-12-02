# 0018 — Bluetooth and Wi-Fi: what is already there

- Date: 2026-09-21
- Device: R3 Pro II, our BaseOS image, read-only survey
- Why: Bluetooth and Wi-Fi are wanted features (hiby-shell/docs/SCOPE.md) and
  nothing had been built for either. Before designing anything, find out what the stock rootfs already
  provides — because our image is built from it, so whatever is there is there for us too.

## Both radios are already up at boot

```
rfkill:  bluetooth soft=0 hard=0      hci0 soft=0 hard=0
         phy0 (wlan) soft=0 hard=0    brcmfmac-wifi soft=0 hard=0
net:     lo  wlan0
bt:      hci0        BD_ADDR <this unit’s BD_ADDR>
```

Firmware is loaded and the drivers are attached before anything of ours runs. `brcm_patchram_plus` has
already pushed `BCM4343A1_001.002.009.1010.1030.hcd` over `ttyS0` at 3 Mbaud with LPM enabled. **We do
not have to bring the radios up. We have to talk to them.**

## The Bluetooth audio path already exists

Three daemons are running, inherited from the stock rootfs and left alone by baselaunch:

```
brcm_patchram_plus --enable_hci --baudrate 3000000 --patchram .../BCM4343A1_*.hcd /dev/ttyS0 --enable_lpm
/usr/libexec/bluetooth/bluetoothd -E -C
/usr/bin/bluealsa -p a2dp-source --a2dp-volume
```

**BlueALSA is already running as an A2DP source.** So Bluetooth playback is not "implement A2DP", it is
"send PCM somewhere else". Present on the device: `bluealsa`, `bluealsa-aplay`, `bluealsa-cli`,
`bluetoothctl`, `hciconfig`, `hcitool`, `sdptool`, `rfcomm`, `libbluetooth.so.3`, `libasound.so.2`, and
`/etc/alsa/conf.d/20-bluealsa.conf`. Nothing is paired yet.

### The catch, and what it means for the design

**BlueALSA is a libasound plugin, and we use tinyalsa.** tinyalsa writes to `/dev/snd` directly, which
is exactly why it was chosen - it needs no libasound and no cross-compiled ALSA. A BlueALSA PCM is not a
kernel device and cannot be opened that way at all.

That leaves two shapes, and the second is the one this codebase already argues for:

| | |
|---|---|
| Link libasound | The device has it, but we link statically against a newer glibc precisely to avoid its 2.22. Undoing that for one feature is a poor trade. |
| **Write PCM to an `aplay` child** | A child, over a pipe, for something occasional and mutually exclusive with the headphone DAC - which is the case hiby-shell/docs/PROCESSES.md already describes. `audio.c` still applies the volume before anything leaves, so there is still one path to sound. |

**The tool is `aplay`, not `bluealsa-aplay`.** An earlier draft of this document named the wrong one:
`bluealsa-aplay` plays audio *arriving* at this device, which is the opposite direction. What we want is
`aplay -D bluealsa:DEV=<addr>,PROFILE=a2dp -f S16_LE -r <rate> -c <ch> -t raw`, reading our PCM on stdin.

Verified as far as it can be without a speaker: the plugin is installed
(`/usr/lib/alsa-lib/libasound_module_pcm_bluealsa.so`), configured, and `aplay -D bluealsa` reaches it -
failing with `Couldn't get BlueALSA PCM: PCM not found` precisely because nothing is connected. Every
link in the chain is confirmed except the one that needs a device to pair with.

The pipe cost that was rejected for ordinary playback is the right price here: Bluetooth is occasional,
and it is never used at the same time as the 3.5 mm output.

## Wi-Fi

`wlan0` exists, `wpa_supplicant`, `wpa_cli`, `udhcpc` and `ifconfig` are all present, and nothing is
running. So the shape is the same as Bluetooth: drive existing tools, do not implement anything.

No measurement of what the radio costs in power yet. That is the number that decides how Wi-Fi should
behave by default, and it needs a person to be present for the association step anyway.

## Measured since

The adapter is **DOWN at boot**, which is right - a radio nobody is using should not be powered on a
battery device. `bluetoothctl power on` brings it up and it advertises the profiles a player needs:

```
UUID: Audio Source              (0000110a-...)    A2DP source
UUID: A/V Remote Control Target (0000110c-...)    AVRCP
UUID: A/V Remote Control        (0000110e-...)
```

A 15 s discovery found eight nearby devices with names resolving. Driven through our own `bt.c` rather
than by hand, it powers on, scans, parses seven devices and powers off again - so the parser is known to
survive the real output, escape codes and all. The radio was left DOWN afterwards.

## What needs a person present

Pairing. A scan transmits and a pairing changes persistent state on both devices, so it waits for a
person and for a speaker or headset to pair with. Everything up to that point - enumerating adapters, reading
state, driving `bluetoothctl` - is ours to build now.
