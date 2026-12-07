# Open questions

Answer by measurement, then record `**Answer:** <text> — measurements/NNNN-<topic>.md` and set status to `closed`.
"Blocks" = earliest phase that cannot finish without the answer.

| ID | Question | How to answer | Blocks | Status |
|---|---|---|---|---|
| Q-001 | Exact firmware version on the test device; does the rootfs match v1.4 analysis? | `snapshot baseline` → misc.txt md5sums vs `tools/extract_stock.sh` output | P1 | **partly closed** — hiby-mods v1.5 on the Jan 2026 stock tree; md5s in measurements/0001-baseline.md. Remaining: rootfs diff (Q-025) |
| Q-002 | Runtime ALSA card/device list and full `amixer contents` (all controls, ranges, enums) | `snapshot baseline` → alsa.txt | P1 | **closed** — measurements/0001-baseline.md. No `/proc/asound` on this kernel |
| Q-003 | Codec sysfs path; format of `reg_val` (all regs? one reg? both DACs?); meaning of `write_lr_flag` | audio_hw.txt; read-only `cat` | P1 | **closed (negative)** — `/sys/devices/platform/md_i2c_gpio.3/i2c-3/3-0030`, attributes are write-only. Use `i2cdump`/`i2cget` bus 3 addr 0x30 instead |
| Q-004 | Is gain purely the volume table (HDB/MDB/LDB), or is there also an analog/GPIO gain switch? | `watch` while changing gain at fixed volume; compare Playback Volume + codec regs + GPIO expander | P2 | open — the three curves are extracted (measurements/0006); only the analog/GPIO half is left |
| Q-005 | Names and values of `/sys/class/switch/*` for none / 3.5 mm / 4.4 mm / line-out; event latency | snapshots per plug state + `watch` during plug | P2 | open — nodes are `switch/headset` and `switch/balance`; **3.5 mm measured 2026-09-21, 4.4 mm jack detect not yet measured (it waited for a 4.4 mm cable)** |
| Q-006 | Correct order to switch port or sample rate without I/O error or pop; what stock does between close/open (30 ms delays?) | `trace` + `watch` during track change 44.1k→96k and port change | P2 | open |
| Q-007 | How `DSDGain` is applied (codec reg? software?) | `watch` while changing DSD gain during DSF playback | P2 | open — values known: 7 steps 0..−12 dB in 2 dB (measurements/0006); how they are applied still unmeasured |
| Q-008 | `Digital Filter` (INTEGER 0–4) values ↔ UI filter names; role of `NOS_EN` | `watch` while cycling filters | P2 | open — `hm100` does not exist on this device; see Q-022 |
| Q-009 | Input event nodes and key codes (power, vol±, prev/play/next, lock?), touch device, headset button | `hiby-shell --keylog` while pressing every key | P2 | **closed** — measurements/0002-input-mapping.md |
| Q-010 | Units of `WriteDelay`/`CloseDelay` = 30 in ot_devices.json | infer from trace timestamps | P2 | open |
| Q-011 | Purpose of `/dev/sa-config` and `/dev/sa_hgl_dma`; does normal playback need them? | `trace` for ioctls on these fds during playback | P2 | **answered: yes, required** — opening `hw:0,0` without them reboots the device (measurements/0007). The sequence itself is still unknown |
| Q-012 | What does `sys_server` do **only when a client asks**? (the SD card is mounted on the stock player's request, not at boot) | measurements/0004; repeat per subsystem | P3 | open — reframed, see measurements/0004-sd-mount-is-player-triggered.md |
| Q-013 | Battery sysfs node names, units, charge status strings | power.txt at 3 charge states | P2 | **closed** — use `/sys/class/power_supply/battery`; `axp_battery` is a dead node (Q-024) |
| Q-014 | Suspend: does power key wake? Do BT/Wi-Fi/audio survive? What does stock do around `echo mem`? | `trace` stock sleep; manual test with a person at the device | P2 | **partly answered** — the power key wakes it, Wi-Fi and audio survive (measurements/0027), stock's sequence is in 0028; Bluetooth across a suspend not measured |
| Q-015 | Can codec be switched with `bluealsa-cli codec`? Does UAT work with stock bluealsa + a non-HiBy sink? | Phase 2 BT test | P2 | open |
| Q-016 | Receiver mode: `bluealsa -p a2dp-sink` alongside source? stock "BT receive" flow | trace stock receiver mode | P3 | open in part: SBC from another board was received and written to a file (measurements/0042, 2026-12-01). Not done: alongside the source, playing what arrives, other codecs, phones, the stock flow |
| Q-017 | USB mode switching sequence (storage ↔ ADB ↔ DAC) without losing ADB | trace stock USB mode menu | P2 | open |
| Q-018 | When is the SW volume table used (`SET_HW_SW_VOL_BOTH`)? Line-out fixed level? | `watch` on line-out port + volume change | P2 | **mostly closed** — SW is a −15..0 dB fine trim applied together with HW; line out is fixed at UI index 100 (measurements/0006) |
| Q-019 | Max sample rate actually accepted by `hw:0,0` (768k listed; `dac_out_more_than_384k_fail`=1) | Phase 2 `aplay` tests, low volume | P2 | **answered** ([AUDIO_LIMITS.md](AUDIO_LIMITS.md)): the driver takes the standard rates to 768 kHz, but **nothing is heard above 384 kHz** (the CS43198 is rated to 384; that this is what the stock flag marks is inferred). Ceiling taken: 24 bit, 384 kHz. With the stock `soc_aic.ko`, periods small for the rate stop the device (0038) |
| Q-020 | CPU headroom: LDAC 990 kbps encode + FLAC 24/192 decode on X1600E | `top` during BT playback | P3 | open |
| Q-021 | What do the 8 values of `Output Port Switch` (0–7) map to? | `watch` while switching every output in the stock UI | **P1** | **answered** — **1 line out, 2 3.5 mm headset, 3 4.4 mm balanced, 4 S/PDIF over the USB-C SBU pins**; 0 is not a route and wedges the driver until the watchdog resets (0009); **5, 6 and 7 restart the device** (tried on the device 2026-09-21; the table confirms 5). Source: the stock player's own `FUN_00732a20()`, read out in hiby-modding/hiby_os_crack `docs/r3proii/OUTPUT_MODES.md`, agreeing with 2 and 4 as measured in 0010. `hal_audio_set_port()` now allows 1–4 only |
| Q-022 | What are `NOS_EN` and `DRE_EN` wired to in the codec; does the stock UI expose them? | `watch` while cycling filter/DSD options; codec datasheet | P2 | open |
| Q-023 | PCM device 1 (`snd-soc-dummy-dai-1`, playback + capture) — S/PDIF? BT? USB-DAC loopback? | `trace` during S/PDIF and USB DAC use | P2 | **closed** — `DEVICES[1]` is `digital`, card 0 device 1, 44.1k–192k (measurements/0006) |
| Q-024 | Is `axp_battery` simply dead code in this build? | grep the rootfs; check the driver's init | P3 | open |
| Q-025 | Exactly which files does hiby-mods v1.5 change relative to stock Jan 2026? | offline rootfs diff, both images are archived | P1 | open |
| Q-026 | Do the physical positions/silkscreen of the right-hand transport buttons match the kernel names (163 above 165)? | look at the device | P2 | **closed** — decided 2026-09-21: trust the kernel names, bind by code. Rechecked by the maintainer 2026-12-06 after a brief swap (hiby-shell 93b46d0, reverted): the kernel names are right |
| Q-027 | Which headset-remote gestures produce 168 `KEY_REWIND` / 208 `KEY_FASTFORWARD` on `event3`? | keylog with a remote plugged in | P3 | open |
| Q-028 | Which other sys_server services are request-driven rather than automatic (Wi-Fi, BT pairing, USB modes)? | replace the player, then test each subsystem | P3 | open |
| Q-029 | Can SGM31324 pattern slots 12–15 be filled at runtime for arbitrary LED colours? | `echo regs=... > /sys/module/leds_sgm31324_add/parameters/sgm31324` | P4 | open — low priority, 12 colours already exceed a one-meaning indicator |
| Q-030 | Where does the stock player apply volume? | boot to stock with the mixer poller and change volume during playback | P1 | **answered: not through ALSA** — the control never moved while volume was changed, and no codec sysfs is touched. It scales in software, so our audio layer carries the whole hearing-safety risk (measurements/0010) |

## IDs used in the records after Q-030

These were raised inside measurement records and never entered in the table above. Q-031 to Q-049 appear
in none. The status is what a record states; "no status" means none does. **Q-058 to Q-061 are each used
twice with different meanings**: cite them with the record's number. Nothing is renumbered.

| ID (record) | Question, in short | Status in the records |
|---|---|---|
| Q-050 (0023) | `bt_reg_on` high from boot with Bluetooth unused | answered (0026) |
| Q-051 (0023) | `wlan_reg_on` once read high after the interface was taken down | not reproduced; recorded, not explained (0023) |
| Q-052 (0023) | adding a new Wi-Fi network with no on-screen keyboard | no status; until there is one, edit `wpa_supplicant.conf` (0023) |
| Q-053 (0024) | an AAC module for AAC-only stations | answered (0025) |
| Q-054 (0024) | reconnecting a station after Wi-Fi drops and returns | no status |
| Q-055 (0025) | a station that changes sample rate mid-stream | no status; written down, nothing built (0025) |
| Q-056 (0026) | A2DP after a chip power cycle | answered (0026, 0031) |
| Q-057 (0026) | the chip stays off if the player exits with Bluetooth off | no status; called correct behaviour (0026) |
| **Q-058** (0027) | does the power key wake it from suspend? | closed (0027, 0028) |
| **Q-058** (0031) | codec selection fails and takes the transport with it | open (0031); related to Q-015 |
| **Q-059** (0027) | what a suspended device draws | no status; called unmeasurable here (0027) |
| **Q-059** (0031) | one output at a time, Bluetooth wins | open (0031) |
| **Q-060** (0027) | `adbd` not surviving suspend | no status |
| **Q-060** (0031) | two volumes, headset and player (the meaning `hiby-shell/src/core/shell.c` cites) | open (0031) |
| **Q-061** (0028) | copy stock's standby timer | no status |
| **Q-061** (0031) | pairing state can go bad | open (0031); not reproduced, possibly fixed by setting `Trusted` |
| Q-062 (0028) | `bt_suspend` kills `dbus-daemon`: follow it? | no status |
| Q-063 (0028) | the stock player does not run under BaseOS for more than a minute | no status |
| Q-064 (0029) | where the coarse volume happens | open (0029) |
