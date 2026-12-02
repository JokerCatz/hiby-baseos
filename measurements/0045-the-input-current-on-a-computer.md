# 0045 — the charger drops on a computer through a C-to-A cable; limiting the input mends it

- Date: 2026-12-01
- Device: R3 Pro II, battery 97-99 %, HiBy's `mp2731.ko`; BaseOS image of that day
- Operator: maintainer (cables, eyes); agent: Claude Code. Every write was approved first.
- Raw data: `measurements/results/charge-flap-2026-12-01/`, `.../charge-stock-2026-12-01/` (git-ignored)

## The fault

On a computer through a C-to-A cable the charger's input drops again and again (about 10 interrupts in
10 s, bursts every 9.7 s; no charge). The same with another C-to-A cable. Not seen: a computer through a
C-to-C cable (probably another port of it too; which USB version either port is was not recorded), a
wall charger through C-to-A or C-to-C (the maintainer's account and the survey below). Also seen at 22 % on
11-30. **[VERIFIED]**

## What was tried

| write (`mp2731-charger/`) | when | result |
|---|---|---|
| `sdp_current_max` 500000, then 0 | while dropping steadily, twice | no interrupt in 70 s; dropping again after |
| `sdp_current_max` 500000 | 14 s after the cable, by a monitor, twice | did not help; faster dropping |
| `input_current_limited` 500000, then 2000000 | **as the cable went in**, once | 2 interrupts at the plug, then none in 90 s, about 250 mA into the battery; dropping again within 10 s of the 2000000 |
| `step_charging_enabled` 0, 180 s, then 1 | C-to-C, once | stopped (no current into the battery, input online, level held), started cleanly |
| the same | C-to-A with `sdp_current_max` 500000, once | stopped; the start left it dropping until a replug |

On 11-30 `input_current_limited` 500000 written during the dropping had not helped (22 %, 90 s).

## HiBy's player (strace, `stock-once`)

With the cable in from boot it wrote `usb/charge_control_limit_max` and `usb/constant_charge_current_max`
towards 2000 and, every 10 s or so, `input_current_limited` 2000000: **it dropped too.** After a replug it
logged `usb configured`, then within a millisecond or so wrote the gadget's MaxPower 500, both `usb/` limits
500 and `input_current_limited` 500000: no dropping after. It wrote neither `sdp_current_max` nor
`step_charging_enabled`. (It unmounts and remounts the card for USB storage.) **[VERIFIED]**, one run.

## What tells the sources apart

Read once a second through a series of cables (`fusb302-typec-source/current_max`, the USB controller's
`udc` state, the gadget's state):

| connected | current_max | udc state | gadget |
|---|---|---|---|
| computer, C-to-A | 0 | configured | CONFIGURED |
| computer, C-to-C (earlier) | 3000000 | configured | |
| nothing | 0 | not attached | DISCONNECTED |
| wall charger, C-to-A | 0 | powered | DISCONNECTED |
| wall charger, USB-PD, C-to-C | 1666000 | powered | DISCONNECTED |

The states follow the cable by about 0.3 s: a read in that gap still shows the old one. The kernel's
`x1600_phy_get_power` line said `UNKNOWN` for this computer here and `Standard Downstream Port` at other
plugs, so it was not used.

## What follows

500 mA until the port says a current, or shows itself to be a charger
([FRONTEND_CONTRACT.md](../docs/FRONTEND_CONTRACT.md), "Charging"). **[INFERRED]**: that the driver, told
nothing, asks a computer's port for more than it can give. **Not tried:** that rule as written in
baselaunch, a charger started at 500 mA and then given 2 A, the limit written while already dropping, a
boot with the cable in under the rule, a low battery, other computers.

## The rule in baselaunch on the device, the same day (installed as the card's launcher)

| connected | seen |
|---|---|
| boot with a C-to-A cable in a computer | 1 charger interrupt in the whole boot, 500000, about 200 mA, no magenta |
| the same, replugged | 2 interrupts at the plug, none after; 500000 |
| wall charger, C-to-A | 500000, then 2000000 9 s after the plug; no interrupt in the 38 s after |
| wall charger, USB-PD, C-to-C | 2000000 3 s after; none after; the charge limit held at 99 % |
| computer, C-to-C | 2000000 1 s after; none after in 86 s; held at 99 % |

With no cable the value went back to 500000 within 1-4 s. One run each, at 99 % (**[VERIFIED]** for these
readings; the maintainer saw no magenta). Not tried: a low battery, other computers and chargers, a suspend.

With the rule in the image (flashed the same day): C-to-C computer, 2000000, 99 % hold, sky blue; C-to-A
computer, 500000, no interrupt in 30 s, the new yellow-green steady (pattern 14) seen by the maintainer. The
yellow-green blink (15) has been seen only written to the chip by hand, not shown by baselaunch.
