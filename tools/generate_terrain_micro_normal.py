#!/usr/bin/env python3
"""Generate the original, seamless terrain detail normal texture (stdlib only)."""

import math
import struct
import zlib
from pathlib import Path


SIZE = 512
OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "terrain" / "terrain_micro_normal.png"


def height_at(x: float, y: float) -> float:
    value = 0.0
    for fx, fy, amplitude, phase in (
        (3, 5, 0.16, 0.4),
        (7, 11, 0.10, 1.7),
        (17, 13, 0.075, 2.8),
        (31, 29, 0.045, 4.1),
        (61, 47, 0.025, 5.3),
        (101, 83, 0.012, 0.9),
    ):
        value += amplitude * math.sin(2.0 * math.pi * (fx * x + fy * y) + phase)
    return value


def png_chunk(kind: bytes, data: bytes) -> bytes:
    payload = kind + data
    return struct.pack(">I", len(data)) + payload + struct.pack(">I", zlib.crc32(payload) & 0xFFFFFFFF)


def main() -> None:
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    rows = bytearray()
    epsilon = 1.0 / SIZE
    strength = 5.0
    for py in range(SIZE):
        rows.append(0)
        y = py / SIZE
        for px in range(SIZE):
            x = px / SIZE
            dx = (height_at(x + epsilon, y) - height_at(x - epsilon, y)) * strength
            dy = (height_at(x, y + epsilon) - height_at(x, y - epsilon)) * strength
            nx, ny, nz = -dx, -dy, 1.0
            length = math.sqrt(nx * nx + ny * ny + nz * nz)
            rows.extend(
                (
                    round((nx / length * 0.5 + 0.5) * 255),
                    round((ny / length * 0.5 + 0.5) * 255),
                    round((nz / length * 0.5 + 0.5) * 255),
                )
            )

    image = (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", struct.pack(">2I5B", SIZE, SIZE, 8, 2, 0, 0, 0))
        + png_chunk(b"IDAT", zlib.compress(bytes(rows), 9))
        + png_chunk(b"IEND", b"")
    )
    OUTPUT.write_bytes(image)
    print(f"Wrote {OUTPUT} ({SIZE}x{SIZE}, {len(image)} bytes)")


if __name__ == "__main__":
    main()
