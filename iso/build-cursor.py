#!/usr/bin/env python3
import struct
import sys
from pathlib import Path


def build_cursor(source: Path, output: Path) -> None:
    pixels = source.read_bytes()
    if len(pixels) != 64 * 64 * 4:
        raise ValueError(f"{source} must contain a 64 by 64 RGBA image")

    sizes = [24, 32, 48, 64, 72, 96, 128, 144, 192, 256, 288, 384]
    image_type = 0xFFFD0002
    offset = 16 + 12 * len(sizes)
    with output.open("wb") as cursor:
        cursor.write(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(sizes)))
        for size in sizes:
            width = size * 2
            cursor.write(struct.pack("<III", image_type, size, offset))
            offset += 36 + 4 * width * width

        for size in sizes:
            width = size * 2
            hotspot = max(1, round(size / 32))
            cursor.write(struct.pack("<9I", 36, image_type, size, 1, width, width, hotspot, hotspot, 0))
            for y in range(width):
                row = bytearray()
                for x in range(width):
                    i = ((y * 64 // width) * 64 + x * 64 // width) * 4
                    r, g, b, a = pixels[i:i + 4]
                    row.extend((b * a // 255, g * a // 255, r * a // 255, a))
                cursor.write(row)


if __name__ == "__main__":
    build_cursor(Path(sys.argv[1]), Path(sys.argv[2]))
