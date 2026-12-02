#!/usr/bin/env python3
"""Generate original tileable soil albedo and tangent-space normal textures."""

from math import tau
from pathlib import Path

import numpy as np
from PIL import Image


SIZE = 512
OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "terrain"


def periodic_noise(rng: np.random.Generator, frequency: int) -> np.ndarray:
    spectrum = np.zeros((SIZE, SIZE), dtype=np.complex128)
    for y in range(frequency + 1):
        for x in range(-frequency, frequency + 1):
            if x * x + y * y > frequency * frequency:
                continue
            if y == 0 and x < 0:
                continue
            value = complex(rng.normal(), rng.normal())
            spectrum[y, x] = value
            if y != 0 or x != 0:
                spectrum[-y % SIZE, -x % SIZE] = value.conjugate()
    values = np.fft.ifft2(spectrum).real
    values -= values.min()
    return values / max(values.max(), 1e-6)


def normal_map(height: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    normal = np.stack((-dx, -dy, np.ones_like(height)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    return np.uint8(np.clip(normal * 0.5 + 0.5, 0.0, 1.0) * 255.0)


def main() -> None:
    rng = np.random.default_rng(481516)
    broad = periodic_noise(rng, 9)
    clumps = periodic_noise(rng, 28)
    grains = periodic_noise(rng, 92)
    pebbles = periodic_noise(rng, 150)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    fibres = np.sin(xx * tau * 3.0 / SIZE + np.sin(yy * tau / SIZE) * 2.2) * np.sin(yy * tau * 2.0 / SIZE)

    height = broad * 0.32 + clumps * 0.30 + grains * 0.23 + pebbles * 0.15
    height += (pebbles > 0.84).astype(float) * 0.20
    height = (height - height.min()) / (height.max() - height.min())

    shade = np.clip(0.74 + broad * 0.35 + clumps * 0.18 + grains * 0.11 + fibres * 0.025, 0.0, 1.2)
    stone = np.clip((pebbles - 0.87) / 0.13, 0.0, 1.0) * 0.36
    albedo = np.zeros((SIZE, SIZE, 3), dtype=float)
    albedo[:, :, 0] = (0.37 * shade + stone * 0.20) * 255.0
    albedo[:, :, 1] = (0.245 * shade + stone * 0.19) * 255.0
    albedo[:, :, 2] = (0.145 * shade + stone * 0.17) * 255.0
    Image.fromarray(np.uint8(np.clip(albedo, 0, 255))).save(OUTPUT / "soil_albedo.png")
    Image.fromarray(normal_map(height, 4.2)).save(OUTPUT / "soil_normal.png")

    for filename in ("soil_albedo.png", "soil_normal.png"):
        image = Image.open(OUTPUT / filename)
        print(f"Wrote {OUTPUT / filename} ({image.size[0]}x{image.size[1]})")


if __name__ == "__main__":
    main()
