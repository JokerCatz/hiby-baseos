#!/usr/bin/env python3
"""The pictures baselaunch puts on the panel when it falls back to the stock player.

    tools/make_screens.py [--png DIR]

Writes base/overlay/usr/share/baselaunch/<name>.rgb565.gz (480x720, RGB565 little endian, the
framebuffer's own layout). They are committed, so building an image needs neither Pillow nor the font;
run this again only after changing the words. --png also writes each one as a PNG to look at.
Needs Pillow and the DejaVu fonts.
"""
import argparse
import gzip
import os

from PIL import Image, ImageDraw, ImageFont

W, H = 480, 720
MARGIN = 36
FONTS = "/usr/share/fonts/truetype/dejavu/"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "base", "overlay", "usr", "share",
                   "baselaunch")

ACCENT = (255, 176, 0)
TEXT = (236, 236, 236)
QUIET = (150, 150, 150)

# name: (title, what happened, what to do or where to look)
SCREENS = {
    "no-card": ("No SD card",
                "BaseOS found no SD card, or could not read it.",
                "Insert the card, then restart."),
    "no-frontend": ("No frontend",
                    "BaseOS found no frontend it can start on the SD card.",
                    "They go in:\n_r3proii/frontends/"),
    "frontend-stopped": ("The frontend keeps stopping",
                         "It stopped 3 times in a row.",
                         "Details are on the card:\n_r3proii/logs/\nbaselaunch.log"),
}
LAST = "Starting the stock player…"


def wrap(draw, text, font):
    lines = []
    for paragraph in text.split("\n"):
        line = ""
        for word in paragraph.split():
            longer = (line + " " + word).strip()
            if line and draw.textlength(longer, font=font) > W - 2 * MARGIN:
                lines.append(line)
                line = word
            else:
                line = longer
        lines.append(line)
    return lines


def render(title, what, then):
    image = Image.new("RGB", (W, H), (0, 0, 0))
    draw = ImageDraw.Draw(image)
    big = ImageFont.truetype(FONTS + "DejaVuSans-Bold.ttf", 38)
    body = ImageFont.truetype(FONTS + "DejaVuSans.ttf", 28)
    small = ImageFont.truetype(FONTS + "DejaVuSans.ttf", 22)

    def block(y, text, font, colour, gap):
        for line in wrap(draw, text, font):
            assert draw.textlength(line, font=font) <= W - 2 * MARGIN, "too wide: " + line
            draw.text((MARGIN, y), line, font=font, fill=colour)
            y += int(font.size * 1.35)
        return y + gap

    draw.rectangle((MARGIN, 120, MARGIN + 72, 128), fill=ACCENT)
    y = block(160, title, big, TEXT, 28)
    y = block(y, what, body, TEXT, 28)
    y = block(y, then, body, QUIET, 0)
    assert y < H - 120, "too long: " + title
    block(H - 96, LAST, small, QUIET, 0)
    return image


def rgb565(image):
    out = bytearray()
    for r, g, b in image.getdata():
        v = (r >> 3) << 11 | (g >> 2) << 5 | b >> 3
        out += bytes((v & 0xff, v >> 8))
    return bytes(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--png", metavar="DIR")
    args = parser.parse_args()
    os.makedirs(OUT, exist_ok=True)
    for name, words in SCREENS.items():
        image = render(*words)
        path = os.path.join(OUT, name + ".rgb565.gz")
        with open(path, "wb") as f:
            f.write(gzip.compress(rgb565(image), 9, mtime=0))
        print("%s: %d bytes" % (os.path.relpath(path), os.path.getsize(path)))
        if args.png:
            image.save(os.path.join(args.png, name + ".png"))


if __name__ == "__main__":
    main()
