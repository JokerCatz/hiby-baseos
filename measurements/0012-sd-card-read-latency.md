# 0012 — What a random read off the SD card costs

- Date: 2026-09-21
- Device: R3 Pro II, 477 GB exFAT card, `delayed_meta`, measured with `hiby-shell --cardbench`
- Why: the music library index is going to live on the card and be read a record at a time
  (hiby-shell/docs/LIBRARY.md). The whole design rests on this number, so it was measured rather than
  assumed. Reads only — nothing was written, because the card holds a music collection that must not be altered.

## Numbers

| Read | Cold | Warm (page cache) |
|---|---|---|
| random 512 B | 0.272 ms | **0.003 ms** |
| random 4 KB | 0.463 ms | **0.008 ms** |
| random 32 KB | 1.720 ms | 0.075 ms |
| sequential | 41.1 MB/s | 272.8 MB/s |

200 reads per size, pseudo-random 512-byte-aligned offsets in a 16 MB file.

## What it means for the design

- **A screen of ten list rows costs 4.6 ms cold and 0.08 ms warm.** Scrolling is not going to be limited
  by the card.
- **A binary search over thirty thousand records is about fifteen reads**: 7 ms cold, nothing warm.
- **The page cache is doing exactly the job the design assigns it.** Warm reads are 58x faster than
  cold, which is the whole argument for keeping the index on the card and letting the kernel decide what
  stays in RAM.
- Sequential reads are fast enough that rebuilding or rewriting the index is not a concern: 41 MB/s cold
  means a 1 MB index is written or read in well under a second.

## Caveats

- This card, this filesystem, this fragmentation. A full or heavily fragmented card will be worse.
- `delayed_meta` is in the mount options, so metadata behaviour differs from the data reads measured
  here — a growing file's size is not visible until it is closed (measurements/0002).
- The numbers are with the frontend otherwise idle. Under playback the card is also serving the decoder,
  which at FLAC's 1.4 % of a core is not much, but it is not nothing.
