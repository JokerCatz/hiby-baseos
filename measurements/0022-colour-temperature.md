# 0022 — warming the screen: no hardware for it, and it does not matter

- Date: 2026-09-21
- Device: R3 Pro II, 480x720 RGB565 panel
- Why: another player (earlier work by the same author) has colour temperature; could this device do
  the same?
  measurement 0011 guessed "probably, worth measuring before promising". This measures it.

## There is no hardware for it

`/sys/class/graphics/fb0/` holds `blank`, `brightness`, `rotate`, `mode`, `stride` and nothing else. A
search of `/sys` for gamma, CLUT, colour matrix or CCM finds only `/sys/module/vt/parameters/color`,
which belongs to the virtual terminal. `FBIOPUTCMAP` is meaningless at 16 bpp.

So warming the screen means transforming every pixel on its way out. The question is what that costs.

## It costs 7.94 ms for a whole frame

RGB565 splits into 5, 6 and 5 bits, so the transform is three lookups into tables of 32, 64 and 32
entries - which live in cache for ever - and no arithmetic per pixel at all.

```
full frame 480x720 RGB565      7.94 ms      (126 fps, if that were all it did)
a dirty rectangle of 480x64    0.71 ms
```

**That is affordable here because of a decision made somewhere else.** hiby-shell/docs/SCOPE.md forbids animation:
nothing redraws because time passed. So the cost is paid per *change* - a track title, a clock digit, a
page - and not per frame. While the screen is off, which is most of a player's life, it is not paid at
all.

For scale, on the same device: decoding a cover art JPEG is 113-400 ms, the first draw of a screen of
unseen CJK is 33 ms, and a full library refresh is 27 s.

## Where it goes, and why there

On the **draw buffer**, not the framebuffer. The draw buffer is ordinary cached memory; the framebuffer
is uncached, and a read-modify-write there would cost far more than the transform. LVGL's fbdev driver
owns the flush, so ours wraps it: transform the buffer LVGL just rendered, then hand it to the driver
to copy out. The cost is exactly the figure above and nothing else moves.

This reads `lv_display_private.h` because LVGL offers a flush setter and no getter. LVGL is pinned to
`release/v9.2` in the Makefile, so it is a known shape rather than a guess about a moving target.

## What it looks like

Red is left alone, blue is scaled down, green is lifted by a third of the difference so the picture
tints rather than darkens. At the warmest setting a blue accent goes yellow-green - which is simply what
removing blue from a blue accent does, and is the point of a night mode rather than a fault.

Checked by arithmetic in the selftest rather than by eye, because the panel cannot be photographed from
here: blue comes down, red is untouched, green is not cut.
