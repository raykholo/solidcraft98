#!/usr/bin/env python3
"""Draw the disk image's window and the app icon, in the look of 1998.

Everything comes from the repository: the pixel font and the icon art are the
program's own, and the colours are the sixteen of the time.

Usage: art.py OUT_DIR   (writes dmg.png, dmg@2x.png, and SolidCraft98.iconset)
"""
import pathlib
import re
import sys

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from pixpng import QB, parse  # noqa: E402

# The window, in points. Labels are drawn by Finder: black in light mode, white
# in dark mode. Teal is readable under both, so the icons stand on it.
SIZE = (680, 500)
ICON = 128
APP_AT = (170, 198)
APPLICATIONS_AT = (510, 198)
FREE_BELOW = 40  # Finder's path bar covers the lowest points when it is on.

TEAL, GREY, WHITE, BLACK = (0, 128, 128), (192, 192, 192), (255, 255, 255), (0, 0, 0)
SHADOW, NAVY, BLUE, YELLOW = (128, 128, 128), (0, 0, 128), (16, 132, 208), (255, 255, 0)

HEADING = "Drag SolidCraft 98 to Applications"
STEPS = (
    "The first time you open it:",
    "1. Open SolidCraft 98, and click Done.",
    "2. Open System Settings > Privacy & Security.",
    "3. Scroll down, and click Open Anyway.",
)


def font():
    text = (ROOT / "rust/sc98-pixels/src/font.rs").read_text()
    widths = re.search(r"WIDTHS[^=]*=\s*\[([^\]]*)\]", text).group(1)
    bits = text[text.index("=", text.index("BITS")) + 1:]
    rows = re.findall(r"\[((?:\s*\d+\s*,?)+)\]", bits)
    numbers = lambda s: [int(n) for n in re.findall(r"\d+", s)]
    widths, rows = numbers(widths), [numbers(r) for r in rows]
    if len(widths) != 256 or len(rows) != 256:
        raise SystemExit("art: the font in sc98-pixels has another shape now")
    return widths, rows


WIDTHS, BITS = font()


def text_width(text, scale, bold=False):
    return sum((WIDTHS[ord(c)] + 1 + bold) * scale for c in text) - scale


def write(draw, x, y, text, colour, scale, bold=False):
    for c in text:
        for row, line in enumerate(BITS[ord(c)]):
            for col in range(WIDTHS[ord(c)]):
                if line & (1 << col):
                    left, top = x + col * scale, y + row * scale
                    draw.rectangle((left, top, left + scale * (1 + bold) - 1, top + scale - 1), colour)
        x += (WIDTHS[ord(c)] + 1 + bold) * scale


def bevel(draw, box, sunken=False):
    """A raised or sunken grey panel with two-point edges."""
    x0, y0, x1, y1 = box
    light, dark = (SHADOW, WHITE) if sunken else (WHITE, BLACK)
    draw.rectangle((x0, y0, x1 - 1, y1 - 1), GREY)
    for i in range(2):
        draw.line((x0 + i, y0 + i, x1 - 1 - i, y0 + i), light)
        draw.line((x0 + i, y0 + i, x0 + i, y1 - 1 - i), light)
        draw.line((x0 + i, y1 - 1 - i, x1 - 1 - i, y1 - 1 - i), dark)
        draw.line((x1 - 1 - i, y0 + i, x1 - 1 - i, y1 - 1 - i), dark)


def app_art():
    """The program's 16 x 16 icon, as rows of colours or None."""
    rows = dict(parse(ROOT / "src/modIcons.bas"))["App"]
    return [[None if c == "." else QB[int(c, 16)] for c in row] for row in rows]


def paste_art(draw, x, y, scale):
    for row, line in enumerate(app_art()):
        for col, colour in enumerate(line):
            if colour:
                left, top = x + col * scale, y + row * scale
                draw.rectangle((left, top, left + scale - 1, top + scale - 1), colour)


def background():
    image = Image.new("RGB", SIZE, TEAL)
    draw = ImageDraw.Draw(image)
    # The setup window on top, with its title bar and the one thing to do.
    left, right = 20, SIZE[0] - 20
    bevel(draw, (left, 16, right, 96))
    for x in range(left + 4, right - 4):
        part = (x - left) / (right - left)
        draw.line((x, 20, x, 45), tuple(round(a + (b - a) * part) for a, b in zip(NAVY, BLUE)))
    paste_art(draw, left + 8, 25, 1)
    write(draw, left + 32, 22, "SolidCraft 98 Setup", WHITE, 2, True)
    write(draw, (SIZE[0] - text_width(HEADING, 2, True)) // 2, 59, HEADING, BLACK, 2, True)
    # The arrow, as a grey block with its shadow, like a button.
    middle, tip = APP_AT[1], 404
    arrow = [(276, middle - 14), (352, middle - 14), (352, middle - 40), (tip, middle),
             (352, middle + 40), (352, middle + 14), (276, middle + 14)]
    draw.polygon([(x + 4, y + 4) for x, y in arrow], (0, 64, 64))
    draw.polygon(arrow, YELLOW, BLACK)
    # How to open it the first time.
    top = SIZE[1] - FREE_BELOW - 130
    bevel(draw, (left, top, right, SIZE[1] - FREE_BELOW))
    for i, line in enumerate(STEPS):
        write(draw, left + (20 if i == 0 else 40), top + 12 + i * 28, line, NAVY if i == 0 else BLACK, 2, i == 0)
    return image


def icon(size):
    """The icon on its own opaque plate. Art pixels stay whole at every size."""
    small = size <= 32
    fine = 8  # drawn larger, then reduced, for the round corners
    n = size * fine
    margin = 0 if size == 16 else fine if size == 32 else n * 100 // 1024
    radius = (n - 2 * margin) * 225 // 1000
    step = max(fine // 2, n // 64)

    def plate(shift=0, inset=0):
        mask = Image.new("L", (n, n))
        box = [margin + inset + shift, margin + inset + shift, n - 1 - margin - inset + shift, n - 1 - margin - inset + shift]
        ImageDraw.Draw(mask).rounded_rectangle(box, max(radius - inset, 1), 255)
        return mask

    whole = plate()
    image = Image.new("RGB", (n, n), TEAL)
    if not small:
        image.paste((0, 64, 64), (0, 0, n, n))
        light = Image.new("L", (n, n))
        light.paste(plate(-step), (0, 0), whole)
        image.paste((160, 224, 224), (0, 0), light)
        image.paste(TEAL, (0, 0), plate(0, step))
    image.putalpha(whole)
    image = image.resize((size, size), Image.Resampling.BOX)
    scale = {16: 1, 32: 2}.get(size, size * 3 // 64)
    at = (size - 16 * scale) // 2
    paste_art(ImageDraw.Draw(image), at, at, scale)
    return image


def contrast(a, b):
    def light(colour):
        parts = [c / 255 for c in colour[:3]]
        parts = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in parts]
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    high, low = sorted((light(a), light(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def check(image):
    """The promises the picture makes to Finder, which draws on top of it."""
    for name, (x, y) in {"app": APP_AT, "Applications": APPLICATIONS_AT}.items():
        # The icon and its label, one line of up to 200 points below it.
        around = image.crop((x - 100, y - ICON // 2, x + 100, y + ICON // 2 + 34))
        if [c for _, c in around.getcolors() or [(0, None)]] != [TEAL]:
            raise SystemExit(f"art: something is drawn behind the {name} icon or its label")
    for name, colour in {"light": BLACK, "dark": WHITE}.items():
        if contrast(TEAL, colour) < 4:
            raise SystemExit(f"art: labels are not readable in {name} mode")
    below = image.crop((0, SIZE[1] - FREE_BELOW, *SIZE))
    if [c for _, c in below.getcolors() or [(0, None)]] != [TEAL]:
        raise SystemExit("art: the lowest 40 points are not free")


def main():
    out = pathlib.Path(sys.argv[1])
    iconset = out / "SolidCraft98.iconset"
    iconset.mkdir(parents=True, exist_ok=True)
    picture = background()
    check(picture)
    # Finder reads the density, and shows both files at the same size.
    picture.save(out / "dmg.png", dpi=(72, 72))
    picture.resize((SIZE[0] * 2, SIZE[1] * 2), Image.Resampling.NEAREST).save(out / "dmg@2x.png", dpi=(144, 144))
    for points in (16, 32, 128, 256, 512):
        icon(points).save(iconset / f"icon_{points}x{points}.png")
        icon(points * 2).save(iconset / f"icon_{points}x{points}@2x.png")


if __name__ == "__main__":
    main()
