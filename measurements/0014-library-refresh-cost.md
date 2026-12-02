# 0014 — what a library refresh costs, and the one-second blind spot

- Date: 2026-09-21
- Device: R3 Pro II, the 477 GB exFAT card (1407 folders, 18470 tracks), binary `hiby-shell --scan` / `--node`
- Why: 0013 established that incremental refresh is *possible*. This one asks what it actually costs, and
  found a correctness bug in the idea while measuring it.

## A full no-op refresh costs 16.7 s

Walking the whole tree when nothing has changed:

```
stat: 1408 in 5.05 s (3.59 ms each)   index open: 1407 in 11.27 s (8.01 ms each)
refreshed 0 folders in 16.73 s, 18470 tracks below '/'
```

Nothing is re-read; the whole 16.7 s is *asking*. 0012 measured warm random 4 KB reads at 0.008 ms, so
this is not bandwidth — **exFAT path lookup is linear in directory entries**, and the cost is the number
of filesystem operations, not their size. 1408 stats + 1407 opens ≈ 2815 operations ≈ 16.7 s.

The lesson generalises past the library: on this card, plan around operation *count*. Anything that
touches a thousand paths costs seconds no matter how little it reads.

## So browsing must not walk the tree

Opening one folder with a one-folder check (`lib_folder_open_checked`: one stat, one index open, re-read
that folder alone if it moved) measured across nine folders of the real card:

| | cold | warm |
|---|---|---|
| unchanged folder | 12.6 ms | 0.11 ms |
| changed folder, re-read + written | 5.4–7.6 ms | — |

Cold worst case 12.6 ms, warm 0.11 ms. That is a browse budget. The full walk stays behind an explicit
refresh, where seventeen seconds is a thing the owner asked for, not something a list does on the way in.

Parents are kept honest without a walk: when one folder is re-read and its total changes, the difference
is pushed up the path as two 4-byte `pwrite`s per level into fields at fixed offsets. Verified against a
full rescan — add a file, counts go 6 → 7 at every level; remove it, back to 6.

## The trap: directory mtime has one-second resolution

Granularity is exactly 1 s, and it tracks every change:

```
add gran1 at 1789941631 -> dir mtime 1789941631
add gran2 at 1789941632 -> dir mtime 1789941632
...
rm        at 1789941637 -> dir mtime 1789941637
```

That is also the failure. **A change landing in the same second the index was written is invisible
forever.** The mtime recorded in the index already *is* the mtime the change produces, so no later
comparison can ever see a difference — not browsing, and not a full refresh either.

This was not theoretical. It happened during this measurement: a file copied in immediately after a scan
stayed missing from both `--node` and a full `--scan`, and the first reading of that was "the code is
broken". It was not; the rule was.

**Fix:** the index also records `confirm_at`, the moment it was written. Trust it only when
`confirm_at > dir_mtime`. A folder indexed in the same second as its last change is re-read once more and
then settles permanently. Cost on the real card: a full refresh still rewrites **0** folders.

```c
static bool index_trustworthy(const fidx_header_t *h, uint32_t dir_mtime)
{
    return h->dir_mtime == dir_mtime && h->confirm_at > dir_mtime;
}
```

## What it means

Any mtime-based cache on this filesystem needs the same guard, not just this one. "mtime is unchanged"
means "unchanged, *or* changed within the same second I looked" — and a cache that cannot tell those
apart is wrong silently and permanently, which is the worst way to be wrong.
