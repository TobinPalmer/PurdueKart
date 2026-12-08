#!/usr/bin/env python3
"""Legibility pass on the darkest HUD item icons in art/ui/campus-item-icons.png.

The tire (cell 3) and bomb (cell 8) are drawn in slate tones that sink into the dark item slot. This lifts their
body tones a step, adds a crisp highlight in the atlas's own cel style, and rims each silhouette in light grey
outside its dark outline. The drawings, their outlines and every other cell stay as they are.

Run from the project root:  python3 art/ui/source/brighten_dark_icons.py [--preview=out.png]
With --alternates it treats art/ui/campus-item-icons-alt.png instead, where the tire stays in cell 3 and the
black pace car in cell 9 takes the bomb's place (that atlas's cell 8 is the cream-faced alarm clock).
A cell that already carries the rim is left alone, so running it twice changes nothing.
"""
import argparse
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ATLAS = "art/ui/campus-item-icons.png"
ALT_ATLAS = "art/ui/campus-item-icons-alt.png"
CELL = 96
COLUMNS = 7
RIM_WIDTH = 2.0
RIM_COLOR = np.array([214, 222, 233]) / 255.0
RIM_ALPHA = 0.92
# Ink lines and outlines stay as drawn; only the fills above this luminance are lifted.
INK_LUMA = 0.16
# Parts smaller than this get a fainter rim so they stay dots rather than rings.
SMALL_PART = 260
# Pale, low-saturation strokes that stand out from the fill around them are the drawn highlights.
HIGHLIGHT_CONTRAST = 0.1
HIGHLIGHT_LUMA = 0.4
HIGHLIGHT_SATURATION = 0.3
HIGHLIGHT_BOOST = 0.45

# cell: (body lift, lift for small parts)
CELLS = {
    3: (0.24, 0.0),
    8: (0.30, 0.0),
}
# The same for campus-item-icons-alt.png.
ALT_CELLS = {
    3: (0.24, 0.0),
    9: (0.30, 0.0),
}


def luma(rgb):
    return rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722


def has_rim(tile):
    rgb = tile[..., :3]
    near = np.all(np.abs(rgb - RIM_COLOR) < 3.0 / 255.0, axis=-1) & (tile[..., 3] > 0.8)
    return int(near.sum()) > 40


def saturation(rgb):
    high = rgb.max(axis=-1)
    low = rgb.min(axis=-1)
    return np.where(high > 0.0, (high - low) / np.maximum(high, 1e-6), 0.0)


def parts(tile):
    """Label the separate solid parts of an icon, and flag the small ones."""
    solid = tile[..., 3] >= 0.5
    labels, count = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    small = np.zeros_like(solid)
    for index, size in enumerate(sizes, start=1):
        if size < SMALL_PART:
            small |= labels == index
    return labels, count, small


def lift_body(tile, lift, small_lift):
    rgb = tile[..., :3]
    alpha = tile[..., 3]
    solid = alpha > 0.5
    _labels, _count, small = parts(tile)
    # Keep a two-pixel band at the silhouette edge (the outline) as drawn; a small part keeps one pixel.
    body = ndimage.binary_erosion(solid & ~small, iterations=2) | ndimage.binary_erosion(small, iterations=1)
    fill = body & (luma(rgb) > INK_LUMA)
    gain = np.where(small, 1.0 + small_lift, 1.0 + lift)[..., None]
    lifted = np.clip(rgb * gain, 0.0, 1.0)
    # The pale strokes the artist drew as highlights shine a little brighter.
    brightness = luma(lifted)
    around = ndimage.median_filter(brightness, size=9)
    shine = fill & ~small & (brightness > np.maximum(around + HIGHLIGHT_CONTRAST, HIGHLIGHT_LUMA)) \
        & (saturation(lifted) < HIGHLIGHT_SATURATION)
    lifted = np.where(shine[..., None], lifted + (1.0 - lifted) * HIGHLIGHT_BOOST, lifted)
    out = tile.copy()
    out[..., :3] = np.where(fill[..., None], lifted, rgb)
    return out


def add_rim(tile):
    alpha = tile[..., 3]
    solid = alpha >= 0.5
    labels, count, small = parts(tile)
    distance, (iy, ix) = ndimage.distance_transform_edt(~solid, return_indices=True)
    coverage = np.clip(RIM_WIDTH + 1.0 - distance, 0.0, 1.0)
    # No rim against parts that are already bright, such as a lit fuse spark.
    nearest = luma(tile[iy, ix, :3])
    coverage *= 1.0 - np.clip((nearest - 0.5) / 0.2, 0.0, 1.0)
    # Small parts get a fainter, thinner rim.
    near_small = small[iy, ix]
    coverage = np.where(near_small, np.clip(1.6 - distance, 0.0, 1.0) * 0.55, coverage)
    # Where two parts sit closer than two rims, leave the gap between them dark rather than bridging it.
    if count > 1:
        owner = labels[iy, ix]
        for index in range(1, count + 1):
            others = solid & (labels != index)
            gap = ndimage.distance_transform_edt(~others)
            coverage = np.where((owner == index) & (gap < RIM_WIDTH + 1.5), 0.0, coverage)
    rim_alpha = coverage * RIM_ALPHA
    # The icon sits over its rim.
    top_alpha = alpha
    out_alpha = top_alpha + rim_alpha * (1.0 - top_alpha)
    safe = np.maximum(out_alpha, 1e-6)
    rgb = (tile[..., :3] * top_alpha[..., None] + RIM_COLOR * (rim_alpha * (1.0 - top_alpha))[..., None]) / safe[..., None]
    out = np.zeros_like(tile)
    out[..., :3] = np.where(out_alpha[..., None] > 0.0, rgb, tile[..., :3])
    out[..., 3] = out_alpha
    return out


def process(atlas, cells=None):
    pixels = np.asarray(atlas.convert("RGBA"), dtype=np.float64) / 255.0
    for cell, (lift, small_lift) in (CELLS if cells is None else cells).items():
        x0 = (cell % COLUMNS) * CELL
        y0 = (cell // COLUMNS) * CELL
        tile = pixels[y0:y0 + CELL, x0:x0 + CELL].copy()
        if has_rim(tile):
            print("cell %d already has its rim; skipped" % cell)
            continue
        tile = lift_body(tile, lift, small_lift)
        tile = add_rim(tile)
        pixels[y0:y0 + CELL, x0:x0 + CELL] = tile
    return Image.fromarray(np.round(np.clip(pixels, 0.0, 1.0) * 255.0).astype(np.uint8), "RGBA")


def cell_image(atlas, cell):
    x0 = (cell % COLUMNS) * CELL
    y0 = (cell // COLUMNS) * CELL
    return atlas.crop((x0, y0, x0 + CELL, y0 + CELL))


def slot_disc(size):
    """The HUD slot: a disc shaded from #3a3f48 at the top to #0d0f14 at the bottom."""
    top = np.array([0x3a, 0x3f, 0x48], dtype=np.float64)
    bottom = np.array([0x0d, 0x0f, 0x14], dtype=np.float64)
    t = np.linspace(0.0, 1.0, size)[:, None, None]
    gradient = (top * (1.0 - t) + bottom * t).repeat(size, axis=1)
    disc = Image.fromarray(gradient.astype(np.uint8), "RGB").convert("RGBA")
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size - 1, size - 1), fill=255)
    disc.putalpha(mask)
    return disc


def preview(before, after, path, cells=(3, 8, 10, 0, 5)):
    sizes = [104, 72]
    pad = 12
    width = pad + len(cells) * 2 * (104 + pad)
    height = pad + len(sizes) * 2 * (104 + pad)
    sheet = Image.new("RGBA", (width, height), (13, 15, 20, 255))
    draw = ImageDraw.Draw(sheet)
    y = pad
    for size in sizes:
        for backdrop in ("flat", "disc"):
            x = pad
            for cell in cells:
                for atlas in (before, after):
                    if backdrop == "disc":
                        sheet.alpha_composite(slot_disc(size + 8), (x - 4 + (104 - size) // 2, y - 4 + (104 - size) // 2))
                    icon = cell_image(atlas, cell).resize((size, size), Image.BILINEAR)
                    sheet.alpha_composite(icon, (x + (104 - size) // 2, y + (104 - size) // 2))
                    x += 104 + pad
            draw.text((4, y), "%d %s" % (size, backdrop), fill=(120, 130, 140, 255))
            y += 104 + pad
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--atlas", default="", help="the atlas to treat (default %s, or %s with --alternates)"
                        % (ATLAS, ALT_ATLAS))
    parser.add_argument("--alternates", action="store_true", help="treat the cells of the alternate-icon atlas")
    parser.add_argument("--out", default="", help="write here instead of over the atlas")
    parser.add_argument("--preview", default="", help="also save a before/after sheet on the slot disc")
    args = parser.parse_args()
    path = args.atlas or (ALT_ATLAS if args.alternates else ATLAS)
    cells = ALT_CELLS if args.alternates else CELLS
    before = Image.open(path).convert("RGBA")
    after = process(before, cells)
    after.save(args.out or path, optimize=True)
    if args.preview:
        preview(before, after, args.preview, (3, 9, 8, 0, 5) if args.alternates else (3, 8, 10, 0, 5))
    print("wrote", os.path.abspath(args.out or path))


if __name__ == "__main__":
    main()
