# 0017 — what the player actually costs, and what tmpfs costs

- Date: 2026-09-21
- Device: R3 Pro II, hiby-shell as the booted frontend, screen off, library scanned (18464 tracks)

## The player

```
VmRSS    1956 kB      the whole frontend, screen off
VmSize  16976 kB
MemAvailable 33144 kB of 56872 kB total
```

**Under 2 MB resident** with an 18464-track library indexed and a CJK font in use. That number is the
argument for every design decision in hiby-shell/docs/LIBRARY.md: the index lives on the card and is opened one
folder at a time, a queue is a path and a position rather than a list, the font is mapped rather than
read, and cover art is decoded once into a file. Nothing here grows with the size of the library.

For comparison, the things that were rejected: a bitmap CJK font at the five sizes the UI uses is 5.74 MB
resident (measurements/0016), and the browser's old "copy the folder into an array" cost 716 KB of
static memory on its own.

Boot to the frontend is 4.49 s, and the screen turns itself off 18 s later without being asked.

## tmpfs is not free memory, and it wedged the device

`/tmp` is a tmpfs. Files written there are **memory the kernel cannot reclaim** - they appear under
`Cached`, which makes the machine look healthier than it is, but they are `Shmem` and they are not
coming back.

Two `--shots` runs writing framebuffer dumps to `/tmp` left about thirty 1 MB files:

```
Shmem     28448 kB        of 56872 kB total
MemFree    1200 kB
MemAvailable 3960 kB
```

At that point **`adbd` could no longer fork**: `adb shell` and `adb push` both returned
`error: closed`, so there was no way to delete the files causing it. Four minutes of retrying did not
help and could not have - tmpfs does not free itself under pressure.

**`adb pull` kept working.** That is the useful part: `/proc/meminfo` and `/proc/loadavg` can be pulled
when nothing else responds, which is how the cause was found rather than guessed at.

`adb reboot` brought the device back in six seconds, `Shmem` at 24 kB, the frontend running and ADB up -
the baselaunch recovery path doing exactly what it was built for.

**The rule:** write to the card (`/usr/data/mnt/sd_0/hsh/`), not to `/tmp`. Anything that must go in
`/tmp` is deleted in the same command that created it. Recorded in hiby-shell/docs/DEVELOPING.md.
