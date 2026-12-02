# 0016 — the CJK font: three options, measured

- Date: 2026-09-21
- Device: R3 Pro II, 480x720, with a real music card
- Why: the test library is 18453 files using **4283 distinct Han/kana/fullwidth characters**.
  The built-in Latin fonts render none of them, so every title on screen was a box. The three
  candidates were measured rather than chosen from a description; the criteria were: good result,
  little memory, little preprocessing.

## The device's own font cannot be used

`/usr/resource/fonts/default.otf` (6.5 MB) begins `4f 54 54 4f` — **`OTTO`, CFF outlines**. LVGL's
built-in renderer is stb_truetype, which reads `glyf` outlines only. `Korean.ttf` (4.3 MB) *is*
TrueType, but it is a Korean face and its Han coverage is partial. So a font has to be supplied.

Droid Sans Fallback (3.85 MB, TrueType, Apache 2.0) was checked against the library's actual character
set: **0 of 4283 missing.**

## The three, measured

| | card | resident RAM | first draw | redraw | new characters | preprocessing |
|---|---|---|---|---|---|---|
| **A. TrueType, mapped, rendered at runtime** | 3.85 MB | **1868 KB** | 32.9 ms | 8.6 ms | work | **none** |
| B. Bitmap subset of the library's 4283 chars | **5.74 MB** | ≈ file, per size loaded | 0 | 0 | **become boxes** | a font build per size |
| C. Bitmap, full CJK block | ≈ 30 MB | ≈ file, per size loaded | 0 | 0 | work | a long font build |

The UI uses five sizes (14/16/20/28/40), which is what makes the bitmap options expensive — every glyph
is stored five times. Measured `lv_font_conv` output, 4 bpp:

```
subset  14px  402 KB   16px  498 KB   20px  765 KB   28px 1412 KB   40px 2797 KB   = 5.74 MB
full    16px 2509 KB   20px 3868 KB                                  (~30 MB over five sizes)
```

**The subset is bigger than the whole TrueType font it was generated from**, and it is the only option
that breaks when a new file arrives.

Option A in full, on the device:

```
mmap                        0.08 ms
create 5 font sizes        12.14 ms    (once, at startup)
first draw, cold glyphs    32.87 ms    (a screenful of Chinese never seen before)
redraw, cached              8.57 ms
RSS, over the same screen in Latin:  +1868 KB
```

The file is `mmap`ed rather than read. Those pages are clean and file-backed, so the kernel may reclaim
them under pressure; a font read onto the heap cannot be reclaimed at all. On 56 MB that is the argument.

## Latin stays on the built-in font

The first attempt made the TrueType font primary, and **every ASCII character turned into a box** —
Droid Sans Fallback has no Latin at all. So the built-in bitmap font is primary and the mapped one is
its `fallback`: Latin costs nothing to draw and keeps the face the UI was designed in, and only Han and
kana pay for rasterising. Strings that mix Latin and Han characters render correctly in one label.

## The font is swappable, and the swap is measured too

It is mapped from a file, so changing it is a file operation - `baseos/fonts/cjk.ttf`, or named in a
theme (`[font] file = ...`). Verified on the device by switching to the stock `Korean.ttf`: the same
folder names came back in a different face.

Two numbers worth keeping apart, both from the device:

```
first draw, font file cold on the card   120.5 ms
first draw, file already in page cache    27.1 ms
```

The 120 ms is the card read, not the rasteriser. It happens once after a boot or a swap.

A swap that cannot work now fails loudly:

```
font .../default.otf is CFF ("OTTO"); the built-in renderer reads TrueType outlines only
font cjk.txt is not a font file (starts e5 af 82 e5)
```

That matters more than it looks. A CFF font renders *nothing*, and without the check it renders nothing
silently - a full screen of boxes, identical to having no font at all, with no way to tell which of the
two happened.

## Conclusion

A wins on every one of the criteria: it is the only one that never shows a box, it uses a third
of the memory of the cheapest bitmap option, and its preprocessing is copying one file onto the card.
The cost it does have — 33 ms the first time a screen of unseen characters is drawn — is paid once per
glyph and is invisible next to the 113-400 ms a cover art decode already costs (measurements/0015).
