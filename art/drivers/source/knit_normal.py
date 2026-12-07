"""Writes the tileable knit normal map used by the shared matte driver material.

The tile holds two columns and two rows of stockinette stitches. Each stitch is a
pair of raised yarn legs leaning into a V, with faint ply ridges across each leg.
The legs are summed into a height field, and its slopes become a tangent-space
normal map in Godot's OpenGL convention (green points up the image). Both the
height and its derivatives wrap, so the tile repeats without seams.

    python3 art/drivers/source/knit_normal.py

Needs numpy and Pillow. Writes art/drivers/materials/driver_knit_normal.png.
driver_matte.tres projects it triplanar in each mesh's local space at about 60
tiles per metre, so a tile is about 17 mm and a stitch about 8 mm.
"""
from math import pi
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 128
COLUMNS = 2
ROWS = 2
LEAN = .45  # Leg tilt from vertical (radians); the two legs of a stitch lean toward each other.
LENGTH = .62  # Leg half-length as a fraction of a stitch row, so each V tucks under the next.
WIDTH = .25  # Leg half-width as a fraction of a stitch column.
PLY = 2.5  # Ply ridges per leg length.
SLOPE = 1.6  # Height-to-slope gain before the material's normal_scale.
OUT = Path(__file__).resolve().parents[1] / "materials" / "driver_knit_normal.png"


def wrapped(d):
    """Signed distance on the unit torus."""
    return (d + .5) % 1.0 - .5


def height():
    v, u = (np.mgrid[0:SIZE, 0:SIZE] + .5) / SIZE
    h = np.zeros((SIZE, SIZE))
    cell_w, cell_h = 1.0 / COLUMNS, 1.0 / ROWS
    for col in range(COLUMNS):
        for row in range(ROWS):
            cx, cy = (col + .5) * cell_w, (row + .5) * cell_h
            for side in (-1.0, 1.0):
                # Each leg centre sits about a quarter column out, and the leg slants down
                # toward the middle so the pair makes a V.
                dx = wrapped(u - (cx + side * cell_w * .22)) / cell_w
                dy = wrapped(v - cy) / cell_h
                c, s = np.cos(side * LEAN), np.sin(-side * LEAN)
                along = dx * s + dy * c
                across = dx * c - dy * s
                r = np.sqrt((along / LENGTH) ** 2 + (across / WIDTH) ** 2)
                dome = np.cos(np.clip(r, 0.0, 1.0) * pi / 2) ** 1.4
                ply = .95 + .05 * np.cos(2 * pi * PLY * (along / LENGTH + across / WIDTH * .35))
                h = np.maximum(h, dome * ply)
    return h


def normal_map(h):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * .5 * SIZE / COLUMNS / 8.0
    drow = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * .5 * SIZE / ROWS / 8.0
    n = np.dstack((-dx * SLOPE, drow * SLOPE, np.ones_like(h)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return np.round((n * .5 + .5) * 255).astype(np.uint8)


def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(normal_map(height()), "RGB").save(OUT, optimize=True)
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
