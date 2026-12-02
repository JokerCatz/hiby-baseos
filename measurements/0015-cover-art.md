# 0015 — cover art: 150 ms once, then 0.8 ms for ever

> **Correction (0034):** the CPU does have a hardware FPU; the "no FPU" reading here is wrong.

- Date: 2026-09-21
- Device: R3 Pro II, the 477 GB exFAT card
- Why: embedded thumbnails should be shown properly, with a default picture where there is none.
  Whether that is affordable on a 1100 BogoMIPS MIPS with no FPU is a measurement,
  not an opinion.

## What is actually in the files

Sampled from the real card rather than assumed:

| File | Tag | Image | Size |
|---|---|---|---|
| sample 1 (MP3) | ID3v2.3 APIC | JPEG **1146x716** | 115 KB |
| sample 2 (MP3) | ID3v2.3 APIC | JPEG **1334x834** | 63 KB |
| sample 3 (MP3) | ID3v2.3 APIC | JPEG **640x640** | 85 KB |
| sample 4 (FLAC) | — | none | — |

**Some files carry 16:9 video thumbnails, not square covers** (samples 1 and 2). Any layout that assumes
a square is wrong for them. All are baseline JPEG, which is what TJpgDec
supports.

## Decoding costs 113–172 ms, and must happen once

| | decode | from cache |
|---|---|---|
| 1334x834 → 333x208 | 143.6 ms | **0.74 ms** |
| 1146x716 → 382x238 | 171.7 ms | **0.79 ms** |
| 640x640 → 320x320 | 112.8 ms | **0.86 ms** |

A 150 ms stall on every track change would be felt. A 0.8 ms read is not. So the decoded RGB565 is
written to the card (`baseos/library/art/<key>.a565`) and never decoded again; a track with no art
caches a zero-byte file, so "nothing here" also costs one open instead of another walk through its tags.

Decoding the whole library up front was rejected on the same numbers: 18470 tracks × 150 ms is over
**46 minutes**. It is done lazily, when a track is first shown, and the library warms itself as it is
used.

## Two decoder facts that cost a wrong picture first

**TJpgDec emits BGR565, not RGB565.** It writes B, G, R into the work buffer and then packs as though
the first byte were red. Measured against a reference decode of the same files, swapping the two
five-bit fields cuts mean error from 39 to 29 and nothing else moves.

**Its own 1/4 and 1/8 descaling is visibly blocky.** It rebuilds each block from a handful of
coefficients. Mean error against a reference, same output size:

| Reduction used | MAE |
|---|---|
| decoder at 1/4 | 22–29 |
| decoder at 1/2 | 7.6 |
| decoder at 1/1 or 1/2, then box-averaged down by us | **5.0–7.4** (18 in one case) |

So we decode one step *larger* than the target and average down in integer arithmetic — adds and shifts,
no FPU. The transient buffer is bounded at about 1.2 MB and freed immediately. Side by side at display
size the result is now indistinguishable from a reference decode.

The first reading of the blocky output was "our decoder integration is corrupt". It was not: decoding
the same JPEG standalone, straight from a plain file with no offsets involved, scored *identically*
(22.28 and 29.27). That comparison is what separated "our bug" from "the decoder's limit", and it is
worth doing before rewriting anything.

## One album, one decode: where the key is kept

An album shares its cover. Twelve tracks of one album carry the same 1096x996 picture, and decoding it per
track costs 370-400 ms each. So the cached pixels are keyed by the **picture's own bytes** (its length
and first 256 bytes), not by the track. Measured, same album, cold cache:

```
track 1   382.4 ms   decode
track 2     1.3 ms   same picture, already decoded
track 3     1.3 ms
track 4     1.4 ms
track 5     1.2 ms
```

The first attempt kept "which picture does this track use" in a four-byte file per track. That works and
is wrong here: **exFAT's cluster on this card is 128 KB**, so each four-byte file costs 128 KB. Five
tracks took 1.1 MB; the whole library would have been 2.4 GB of card to store 74 KB of keys.

The key went into the folder index instead (`fidx_track_t.art_key`, format version 2). It costs four
bytes per track in a file that is already open when a folder is being browsed, and it survives a refresh
the way `add_at` does — as long as the file's modification time has not moved, because a file whose bytes
changed may have a different cover. After that a track never opens its music file again: **0.9 ms**,
whether it has a picture or not.

```
after the index knows        0.9 ms per track
after a folder was re-indexed 0.9 ms   (the key carried over, not a fresh 382 ms decode)
```

The rule this is an instance of: on a filesystem with a 128 KB cluster, **a small fact per track must go
into a file that already exists**. Count files before counting bytes.
