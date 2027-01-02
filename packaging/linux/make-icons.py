#!/usr/bin/env python3
"""Draw the program's icon files from src/SolidCraft98.ico: make-icons.py <icons folder>

Writes hicolor/<size>x<size>/apps/solidcraft98.png. Every size is the 16 x 16
picture at a whole multiple, so each pixel stays a sharp square. 24 is the 16
with a clear border. Fails if the .ico isn't what we expect.
"""
import pathlib
import struct
import sys
import zlib

ICO = pathlib.Path(__file__).resolve().parents[2] / "src/SolidCraft98.ico"
SIZES = {16: 1, 24: 1, 32: 2, 48: 3, 64: 4, 96: 6, 128: 8, 256: 16}


def read_ico(size):
    """The picture of that size, as rows of (red, green, blue, alpha)."""
    data = ICO.read_bytes()
    reserved, kind, count = struct.unpack_from("<3H", data)
    if (reserved, kind) != (0, 1):
        raise SystemExit(f"{ICO} is not an icon file")
    for i in range(count):
        width, height, _, _, _, bits, _, offset = struct.unpack_from("<4B2H2I", data, 6 + 16 * i)
        if (width, height, bits) != (size, size, 32):
            continue
        start = offset + struct.unpack_from("<I", data, offset)[0]
        rows = []
        for y in reversed(range(size)):  # stored bottom row first
            row = data[start + y * size * 4:start + (y + 1) * size * 4]
            rows.append([(row[x + 2], row[x + 1], row[x], row[x + 3]) for x in range(0, size * 4, 4)])
        return rows
    raise SystemExit(f"{ICO} has no {size} x {size} picture in 32 bits")


def enlarge(rows, scale):
    return [[pixel for pixel in row for _ in range(scale)] for row in rows for _ in range(scale)]


def center(rows, size):
    clear = (0, 0, 0, 0)
    edge = (size - len(rows)) // 2
    blank = [[clear] * size for _ in range(edge)]
    return blank + [[clear] * edge + row + [clear] * edge for row in rows] + blank


def png(rows):
    def chunk(name, body):
        return struct.pack(">I", len(body)) + name + body + struct.pack(">I", zlib.crc32(name + body))

    raw = b"".join(b"\0" + b"".join(bytes(pixel) for pixel in row) for row in rows)
    header = struct.pack(">2I5B", len(rows[0]), len(rows), 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def main(folder):
    art = read_ico(16)
    if enlarge(art, 2) != read_ico(32):
        raise SystemExit(f"The two pictures in {ICO} are no longer the same drawing: draw the sizes from both")
    for size, scale in SIZES.items():
        target = pathlib.Path(folder) / f"hicolor/{size}x{size}/apps/solidcraft98.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(png(center(enlarge(art, scale), size)))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(sys.argv[1])
