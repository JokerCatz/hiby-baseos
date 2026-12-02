# 0013 — exFAT updates a directory's mtime when its contents change

- Date: 2026-09-21
- Device: R3 Pro II, the 477 GB exFAT card, mounted `rw,relatime,...,delayed_meta`
- Why: the music library is one index file per folder, refreshed incrementally
  (hiby-shell/docs/LIBRARY.md). Whether that is cheap or pointless depends entirely on this behaviour,
  so it was tested rather than assumed. Done in `baseos/`, our own directory - the music on the card
  was not touched.

## Test

```
mkdir sub                      sub mtime = 1789940576
echo hello > sub/newfile.txt   sub mtime = 1789940581   changed
rm sub/newfile.txt             sub mtime = 1789940585   changed
mkdir parent/sub2              parent mtime changed too
```

**All three change the directory's own mtime**: adding a file, removing a file, and creating a
subdirectory.

## What it means

A refresh can stat **directories only** and re-read just those whose mtime is newer than what the
folder's index recorded. On this card that is a few hundred stats instead of eighteen thousand.

Without this, "check whether anything changed" would mean stat-ing every file, which costs about as
much as the full scan it was meant to avoid - the 12 s measured in the first full scan was almost
entirely those per-file stats.

## A trap worth recording

The first attempt at this test used `stat -c %Y`, which **does not exist on this device** - busybox has
no `stat` applet at all, and the shell reported `stat: not found` while the surrounding script happily
carried on and printed "directory mtime does not change". A broken measurement that produces a plausible
answer is worse than no measurement.

What works here: `date -r FILE +%s`, or `ls -ld --full-time`.
