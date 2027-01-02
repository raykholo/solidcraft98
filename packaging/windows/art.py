#!/usr/bin/env python3
"""Draw the setup program's pictures and icons. Needs Pillow.

Usage: art.py <out-folder>

Everything comes from this repository: the program's own icon
(src/SolidCraft98.ico), the folder from its toolbar (src/modIcons.bas), its
pixel font (freebasic/tools/font.txt), and the block its splash screen draws.

It writes, for the light and for the dark wizard:
  side-<mode>-<width>.png    the tall picture on the first and the last page
  small-<mode>-<width>.png   the one at the top right of the other pages
at the exact sizes Inno Setup shows at 100, 125, 150, 175, and 200 %, so none
is ever stretched, and setup.ico, folder.ico, and stop.ico.
"""
import os
import re
import struct
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from pixpng import QB, parse  # noqa: E402

# Inno Setup 6.7 with its default font and window size, 100 to 200 %.
SIDE = [(202, 386), (269, 515), (336, 643), (403, 772), (430, 824)]
SMALL = [58, 77, 97, 116, 124]
ICON_SIZES = [16, 32, 48, 64, 128, 256]
SPECIAL = {"SP": " ", "AT": "@", "HASH": "#"}

# The 1998 desktop, and the same desktop with the lights off.
LIGHT = {
    "desk": (0, 128, 128), "face": (192, 192, 192), "hi": (255, 255, 255),
    "sh": (128, 128, 128), "dk": (0, 0, 0), "text": (0, 0, 0),
    "bar1": (0, 0, 128), "bar2": (16, 132, 208), "title": (255, 255, 255),
    "view1": (0, 0, 128), "view2": (0, 0, 0), "line": (255, 255, 0),
    "big": (255, 255, 255), "num": (255, 255, 0),
}
DARK = {
    "desk": (0, 48, 48), "face": (64, 64, 64), "hi": (112, 112, 112),
    "sh": (32, 32, 32), "dk": (0, 0, 0), "text": (224, 224, 224),
    "bar1": (0, 0, 72), "bar2": (8, 66, 104), "title": (224, 224, 224),
    "view1": (0, 0, 72), "view2": (0, 0, 0), "line": (224, 224, 0),
    "big": (208, 240, 240), "num": (224, 224, 0),
}


def app_icon():
    with Image.open(os.path.join(ROOT, "src", "SolidCraft98.ico")) as im:
        im.size = (16, 16)
        return im.convert("RGBA")


def toolbar_icon(key):
    rows = dict(parse(os.path.join(ROOT, "src", "modIcons.bas")))[key]
    return pixels(rows, {"%X" % i: c for i, c in enumerate(QB)})


def pixels(rows, colors):
    im = Image.new("RGBA", (len(rows[0]), len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                im.putpixel((x, y), colors[ch] + (255,))
    return im


def stop_icon():
    """A red disc with a white cross, 16 x 16."""
    rows = []
    for y in range(16):
        row = ""
        for x in range(16):
            dx, dy = x - 7.5, y - 7.5
            r = dx * dx + dy * dy
            if r > 57:
                row += "."
            elif r > 44:
                row += "4"
            elif abs(abs(dx) - abs(dy)) < 1.1 and abs(dx) < 4:
                row += "F"
            else:
                row += "C"
        rows.append(row)
    return pixels(rows, {"4": QB[4], "C": QB[12], "F": QB[15]})


def grow(im, k):
    """k times larger, every pixel a clean square."""
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def write_ico(im16, path):
    """One .ico with every size, 32 bits. 256 is stored as PNG, as usual."""
    import io
    blobs = []
    for n in ICON_SIZES:
        im = grow(im16, n // 16)
        if n == 256:
            b = io.BytesIO()
            im.save(b, "PNG")
            blobs.append(b.getvalue())
            continue
        bgra = b"".join(
            struct.pack("4B", p[2], p[1], p[0], p[3])
            for y in range(n - 1, -1, -1)
            for p in (im.getpixel((x, y)) for x in range(n)))
        mask = b"\0" * (((n + 31) // 32) * 4 * n)
        blobs.append(struct.pack("<IiiHHIIiiII", 40, n, n * 2, 1, 32, 0,
                                 len(bgra) + len(mask), 0, 0, 0, 0) + bgra + mask)
    off = 6 + 16 * len(blobs)
    out = struct.pack("<HHH", 0, 1, len(blobs))
    for n, b in zip(ICON_SIZES, blobs):
        out += struct.pack("<BBBBHHII", n % 256, n % 256, 0, 0, 1, 32, len(b), off)
        off += len(b)
    with open(path, "wb") as f:
        f.write(out + b"".join(blobs))


def load_font():
    font, cur = {}, None
    with open(os.path.join(ROOT, "freebasic", "tools", "font.txt"), encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            m = re.match(r"@(\S+) (\d+) (\d+)$", line)
            if m:
                cur = {"w": int(m.group(2)), "top": int(m.group(3)), "rows": []}
                font[SPECIAL.get(m.group(1), m.group(1))] = cur
            elif cur is not None and line and line[0] in "#." and len(line) == cur["w"]:
                cur["rows"].append(line)
    return font


FONT = load_font()


def text_width(s, k):
    return sum(FONT[c]["w"] + 1 for c in s) * k - k


def text(d, x, y, s, k, color):
    for c in s:
        g = FONT[c]
        for j, row in enumerate(g["rows"]):
            for i, ch in enumerate(row):
                if ch == "#":
                    x0, y0 = x + i * k, y + (g["top"] + j) * k
                    d.rectangle((x0, y0, x0 + k - 1, y0 + k - 1), fill=color)
        x += (g["w"] + 1) * k


def centred(d, x0, x1, y, s, k, color):
    w = text_width(s, k)
    if w > x1 - x0:
        raise SystemExit(f"art: {s!r} is {w} wide, and only {x1 - x0} fit")
    text(d, x0 + (x1 - x0 - w) // 2, y, s, k, color)


def bevel(d, box, c, t, sunken=False):
    """A raised (or sunken) grey box, its edges t pixels thick."""
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=c["face"])
    edges = [(c["hi"], c["dk"]), (c["face"], c["sh"])]
    if sunken:
        edges = [(c["sh"], c["hi"]), (c["dk"], c["face"])]
    for ring, (lt, rb) in enumerate(edges):
        for i in range(ring * t, (ring + 1) * t):
            d.line((x0 + i, y1 - i, x1 - i, y1 - i), fill=rb)
            d.line((x1 - i, y0 + i, x1 - i, y1 - i), fill=rb)
            d.line((x0 + i, y0 + i, x1 - i - 1, y0 + i), fill=lt)
            d.line((x0 + i, y0 + i, x0 + i, y1 - i - 1), fill=lt)


def blend(a, b, t):
    return tuple(round(p + (q - p) * t) for p, q in zip(a, b))


def gradient(d, box, a, b, steps, across=False):
    """In visible steps: 256 colours was the good monitor."""
    x0, y0, x1, y1 = box
    span = (x1 - x0 if across else y1 - y0) + 1
    for i in range(span):
        c = blend(a, b, (i * steps // span) / (steps - 1))
        if across:
            d.line((x0 + i, y0, x0 + i, y1), fill=c)
        else:
            d.line((x0, y0 + i, x1, y0 + i), fill=c)


def block(d, box, width, color):
    """The logo from modArt.bas: a wireframe block with a hole in its top."""
    x0, y0, x1, y1 = box
    u = min((x1 - x0) / (7 * 0.866), (y1 - y0) / 5.0)
    ox = (x0 + x1) / 2 - 0.5 * 0.866 * u
    oy = (y0 + y1) / 2 - 1.0 * u

    def iso(x, y, z):
        return ox + (x - y) * 0.866 * u, oy + (x + y) * 0.5 * u - z * u

    low = [iso(x, y, 0) for x, y in ((0, 0), (4, 0), (4, 3), (0, 3))]
    top = [iso(x, y, 1.5) for x, y in ((0, 0), (4, 0), (4, 3), (0, 3))]
    for i in range(4):
        d.line((low[i], low[(i + 1) % 4]), fill=color, width=width)
        d.line((top[i], top[(i + 1) % 4]), fill=color, width=width)
        d.line((low[i], top[i]), fill=color, width=width)
    hx, hy = iso(2, 1.5, 1.5)
    r = 0.75 * u
    d.ellipse((hx - r, hy - r * 0.55, hx + r, hy + r * 0.55), outline=color, width=width)


def side(size, c):
    """A desktop with one window on it: the part, and the name below."""
    w, h = size
    s = w / 202
    t = max(1, round(s))
    small = max(1, int(s))                 # text one pixel, or two from 200 %
    im = Image.new("RGB", size, c["desk"])
    d = ImageDraw.Draw(im)

    def z(v):
        return round(v * s)

    # the desktop's one icon, with its label
    k = max(2, round(3 * s))
    ic = grow(app_icon(), k)
    im.paste(ic, ((w - ic.width) // 2, z(14)), ic)
    centred(d, 0, w, z(14) + ic.height + z(4), "SolidCraft 98", small, c["big"])

    # the window
    win = (z(14), z(96), w - z(14) - 1, z(262))
    bevel(d, win, c, t)
    bar = (win[0] + 3 * t, win[1] + 3 * t, win[2] - 3 * t, win[1] + 3 * t + z(17))
    gradient(d, bar, c["bar1"], c["bar2"], 24, across=True)
    text(d, bar[0] + z(4), bar[1] + (bar[3] - bar[1] + 1 - 9 * small) // 2, "Part1", small, c["title"])
    b = bar[3] - bar[1] - 3 * t            # the three title bar buttons, blank
    for i in range(3):
        x1 = bar[2] - 2 * t - i * (b + t) - (0 if i == 0 else t)
        bevel(d, (x1 - b, bar[1] + 2 * t, x1, bar[1] + 2 * t + b - t), c, 1)
    view = (win[0] + 5 * t, bar[3] + 3 * t, win[2] - 5 * t, win[3] - z(20))
    bevel(d, view, c, t, sunken=True)
    inner = (view[0] + 2 * t, view[1] + 2 * t, view[2] - 2 * t, view[3] - 2 * t)
    gradient(d, inner, c["view1"], c["view2"], 16)
    block(d, (inner[0] + z(14), inner[1] + z(10), inner[2] - z(14), inner[3] - z(10)),
          max(2, round(2 * s)), c["line"])
    text(d, view[0], view[3] + z(5), "Ready", small, c["text"])

    # the name, large, with a hard 1998 shadow
    k = max(3, round(3 * s))
    for (word, y, kk, col) in (("SolidCraft", z(276), k, c["big"]), ("98", z(310), k + max(1, round(s)), c["num"])):
        centred(d, t * 2, w + t * 2, y + t * 2, word, kk, c["dk"])
        centred(d, 0, w, y, word, kk, col)
    centred(d, 0, w, h - z(18), "Professional Edition", small, c["big"])
    return im


def small(n, c):
    """The icon on a raised grey button."""
    im = Image.new("RGB", (n, n), c["face"])
    t = max(1, round(n / 58))
    bevel(ImageDraw.Draw(im), (0, 0, n - 1, n - 1), c, t)
    k = (n - 6 * t) // 16
    ic = grow(app_icon(), k)
    im.paste(ic, ((n - ic.width) // 2, (n - ic.height) // 2), ic)
    return im


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for mode, c in (("light", LIGHT), ("dark", DARK)):
        for size in SIDE:
            side(size, c).save(os.path.join(out, f"side-{mode}-{size[0]}.png"))
        for n in SMALL:
            small(n, c).save(os.path.join(out, f"small-{mode}-{n}.png"))
    write_ico(app_icon(), os.path.join(out, "setup.ico"))
    write_ico(toolbar_icon("Open"), os.path.join(out, "folder.ico"))
    write_ico(stop_icon(), os.path.join(out, "stop.ico"))
    print(f"{len(os.listdir(out))} pictures in {out}")


if __name__ == "__main__":
    main()
