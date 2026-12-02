# 0042 - the player can receive over Bluetooth (SBC)

- Date: 2026-12-01
- Device: R3 Pro II, the image of that day, hiby-shell stopped with SIGSTOP, both jacks empty
- Sender: an ESP32-S31 devkit running ESP-IDF v6.1's `a2dp_source` example, changed to look for the
  player by name, to send 1 kHz left and 440 Hz right at about -20 dBFS, and not to stop
- Script: [tools/bt_sink_test.sh](../tools/bt_sink_test.sh); **no audio output was opened**: what
  arrived went to a file on the card
- Agent: Claude Code

## Summary

**It works with SBC.** bluealsa 4.1.1 on the device, started with `-p a2dp-sink`, took a connection;
`bluealsa-cli open <pcm>` gave the sound as 44.1 kHz 16 bit stereo on its standard output.

| | |
|---|---|
| captured | about 192 s of sound; a first run gave 60 s |
| left / right | 1000.0 Hz / 440.0 Hz, peaks 3281 / 3278 (sent 3277) |
| places where a sine breaks | 0 in each channel |
| rate by the player's own clock, 171 s | 44093.5 frames/s, -0.01 % of nominal |
| CPU, all of the machine, player stopped | about 19 % busy; of that bluealsa 5.2 % and the copy to the card 1.2 % |
| | (the rest includes btmon recording, adbd and the card) |
| memory | bluealsa up to about 4.7 MB resident; MemAvailable stayed near 30 MB |

## What it takes

1. **Order:** the adapter up and powered first, then bluealsa. Started before, it logs `Couldn't get
   HCI version: Network is down`.
2. **A pairing agent that can answer.** The `bt-agent -c NoInputNoOutput` the player starts has
   `/dev/null` as its input, and with it the sender's pairing failed (`Authentication fail reason 5`);
   that it waits for an answer there is **inferred**. With `bluetoothctl` as the default agent, fed
   `yes`, pairing worked: it asks to confirm a passkey and then to allow the audio service. A player
   feature needs an agent of its own that answers, and **asks the user** before it does.
3. **Name and visibility:** alias, `Pairable` and `Discoverable` through `bt-adapter`.

## Codecs

The sink offers SBC, AAC, aptX, aptX HD and LDAC (`bluealsa --help`). With all on, LDAC was the first
endpoint it listed, and the example sender, which only knows SBC, gave up there; with the others off
(`-c -LDAC -c -aptX -c -aptX-HD -c -AAC -c -UAT`) it connected. That a phone chooses properly among
them is expected and **not tried**.

The unchanged example asks for mono SBC at bitpool 35 (a change its owner had made); the run above is
joint stereo, bitpool 53.

## Not shown

AAC, aptX and LDAC; a phone; playing what arrives (so nothing about the sound, the delay, or the DAC's
clock against the sender's: the rate above is against the player's system clock, not the audio clock);
reconnecting; the cost with the effects on; what the radio does beside Wi-Fi.

## State

Before and after each run: adapter down and not powered, not discoverable, alias as it was, nothing
paired, bluealsa as a source, bt-agent as at boot, the player running.
