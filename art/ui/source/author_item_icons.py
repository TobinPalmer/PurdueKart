"""Build the transparent Campus Circuit item icon atlas using Pillow."""
from math import cos, pi, radians, sin
from pathlib import Path

from PIL import Image, ImageDraw

SCALE = 4
UNIT = 64
CELL = 96
COLUMNS = 7
INK = "#18212c"
CREAM = "#fff1cb"
GOLD = "#f9c552"
TEAL = "#67e0dc"
PINK = "#ffb2c9"


class Icon:
    def __init__(self):
        self.image = Image.new("RGBA", (UNIT * SCALE, UNIT * SCALE))
        self.draw = ImageDraw.Draw(self.image)

    @staticmethod
    def points(values):
        return tuple(round(value * SCALE) for value in values)

    def polygon(self, points, fill, outline=INK, width=2):
        scaled = self.points(points)
        self.draw.polygon(list(zip(scaled[::2], scaled[1::2])), fill=fill, outline=outline, width=round(width * SCALE))

    def ellipse(self, box, fill, outline=INK, width=2):
        self.draw.ellipse(self.points(box), fill=fill, outline=outline, width=round(width * SCALE))

    def line(self, points, fill, width=2):
        self.draw.line(self.points(points), fill=fill, width=round(width * SCALE), joint="curve")

    def box(self, bounds, fill, radius=5, outline=INK, width=2):
        self.draw.rounded_rectangle(self.points(bounds), radius * SCALE, fill, outline, round(width * SCALE))

    def star(self, x, y, outer, inner, fill, tips=5, outline=INK):
        points = []
        for i in range(tips * 2):
            angle = pi * i / tips - pi / 2
            radius = outer if i % 2 == 0 else inner
            points.extend((x + cos(angle) * radius, y + sin(angle) * radius))
        self.polygon(points, fill, outline)

    def image_cell(self):
        return self.image.resize((CELL, CELL), Image.Resampling.LANCZOS)


def mushroom(icon, golden=False):
    if golden:
        icon.star(32, 31, 29, 15, "#bb782f", 8, None)
        icon.star(52, 14, 6, 2.5, CREAM, 4, None)
    icon.polygon([22, 33, 42, 34, 45, 47, 40, 55, 26, 56, 19, 50], "#f5dba4")
    icon.line([27, 43, 26, 50, 31, 52], "#ba825b", 1.5)
    icon.line([37, 43, 39, 50, 35, 52], "#ba825b", 1.5)
    icon.polygon([9, 35, 10, 26, 16, 16, 23, 11, 37, 9, 48, 15, 54, 24, 56, 32, 50, 39,
                  36, 42, 19, 41], "#e89936" if golden else "#e95d5b")
    icon.polygon([11, 30, 18, 21, 28, 15, 38, 14, 46, 17, 36, 11, 24, 13, 17, 18],
                 CREAM if golden else "#ff9683", None)
    for x, y, r in [(24, 29, 6), (38, 23, 5), (47, 31, 3.5)]:
        icon.polygon([x, y-r, x+r, y, x, y+r, x-r, y], "#8c572b" if golden else CREAM, None)


def slipstream(icon):
    for y, color in [(16, TEAL), (30, "#50a6eb"), (43, "#a4d7ff")]:
        icon.polygon([5, y+6, 36, y-1, 33, y-6, 58, y-4, 46, y+12, 41, y+5, 8, y+10], color)


def grip(icon):
    icon.ellipse([9, 8, 52, 56], "#434d60")
    icon.ellipse([17, 10, 56, 54], "#627286")
    icon.ellipse([26, 17, 49, 47], INK)
    icon.ellipse([31, 23, 44, 42], TEAL)
    for x, y in [(15, 21), (12, 29), (13, 38), (18, 47)]:
        icon.line([x, y, x+6, y-3], "#a9b9c7", 1.5)
    icon.line([29, 14, 37, 13, 43, 15], "#c3c9dd", 2)


def peel(icon):
    icon.polygon([29, 31, 17, 41, 6, 47, 9, 52, 26, 49, 34, 42, 43, 51, 54, 52, 59, 46,
                  48, 40, 41, 27, 38, 14, 35, 10, 31, 12, 33, 18], "#e2a12c")
    icon.polygon([11, 47, 23, 40, 34, 27, 35, 17, 39, 32, 51, 45, 55, 46, 52, 49, 43, 46, 35, 38,
                  24, 46], GOLD, None)
    icon.polygon([29, 39, 31, 24, 38, 15, 38, 28, 36, 41, 27, 54, 17, 56, 16, 51], "#ffdf75")
    icon.line([21, 50, 28, 43, 34, 32], CREAM, 1.5)
    icon.box([31, 9, 37, 15], "#825339", 2)


def puck(icon, color, pale, dark, spiny=False):
    if spiny:
        icon.star(32, 33, 29, 17, "#c5d7ed", 7)
    icon.polygon([7, 35, 11, 44, 22, 51, 43, 52, 55, 44, 57, 36, 45, 29, 19, 29], dark)
    icon.polygon([7, 34, 14, 39, 22, 44, 43, 45, 55, 41, 57, 34, 44, 30, 19, 29], "#e7bb71")
    icon.polygon([9, 33, 15, 21, 25, 14, 40, 14, 50, 21, 55, 34, 43, 40, 23, 40], color)
    icon.polygon([24, 20, 32, 16, 41, 21, 45, 29, 37, 35, 25, 34, 19, 27], pale)
    icon.line([15, 25, 21, 22, 25, 23], CREAM, 1.3)
    icon.line([13, 35, 22, 38, 28, 37], dark, 1.5)
    icon.line([44, 21, 48, 27, 50, 33], dark, 1.5)
    if spiny:
        for x, y, length in [(23, 31, 10), (38, 30, 13), (33, 22, 9)]:
            icon.polygon([x-4, y, x+3, y-length, x+5, y+1, x, y+4], "#dceffc")


def bomb(icon):
    icon.line([39, 25, 46, 14, 53, 13], INK, 6)
    icon.line([39, 25, 46, 14, 53, 13], "#c18b49", 3)
    icon.star(54, 11, 8, 3, GOLD, 6, None)
    icon.ellipse([10, 18, 53, 57], "#29334d")
    icon.ellipse([15, 21, 46, 46], "#4c5573", None)
    icon.line([16, 34, 20, 28, 27, 25], "#a0bed3", 2)
    icon.box([29, 16, 44, 23], "#b78548", 2)
    icon.line([19, 49, 28, 52, 39, 51, 46, 46], "#ef8b51", 2)
    icon.line([24, 47, 29, 49, 38, 48, 43, 45], GOLD, 1)


def rocket(icon):
    icon.polygon([12, 39, 3, 43, 13, 46, 4, 53, 21, 51, 29, 43], "#ff9c48", None)
    icon.polygon([12, 42, 7, 40, 16, 32, 24, 33, 31, 44, 23, 53, 19, 49], "#de6f58")
    icon.polygon([16, 36, 25, 24, 43, 14, 54, 14, 57, 19, 55, 29, 43, 42, 28, 48], "#3c5669")
    icon.polygon([37, 19, 49, 14, 55, 15, 57, 20, 52, 32, 46, 30], "#e98857")
    icon.ellipse([31, 24, 45, 38], "#80d3e4")
    icon.line([35, 29, 38, 27, 42, 29], CREAM, 1.5)


def canister(icon):
    # The Chalk Cloud: a cream chalk-dust canister with banded ends, a cloud emblem and a puff from its nozzle.
    icon.line([26, 16, 35, 8], INK, 8)
    icon.line([26, 16, 35, 8], "#6f695c", 4)
    for x, y, r in [(37, 11, 7), (46, 6, 6.5), (54, 12, 6), (46, 16, 6.5)]:
        icon.ellipse([x - r, y - r, x + r, y + r], "#fbf9f3")
    icon.polygon([33, 14, 38, 17, 44, 21, 51, 20, 57, 15, 53, 19, 46, 22, 39, 20], "#ddd7ca", None)
    icon.box([20, 12, 31, 19], "#8d8676", 2)
    icon.ellipse([12, 15, 40, 27], "#ece7da")
    icon.box([10, 24, 42, 57], "#d9d3c5", 7)
    icon.box([9, 21, 43, 29], "#8d8676", 3)
    icon.box([9, 50, 43, 58], "#8d8676", 3)
    icon.line([14, 32, 14, 46], "#fbf9f3", 2.5)
    for box in ([17, 36, 26, 45], [22, 32, 32, 42], [28, 36, 36, 44]):
        icon.ellipse(box, "#5f594d", None)
    icon.box([19, 40, 34, 46], "#5f594d", 2, None)
    icon.line([13, 26, 22, 25], "#bab3a3", 1.5)


def lightning(icon):
    icon.polygon([31, 5, 54, 9, 39, 25, 54, 26, 19, 59, 27, 35, 10, 34], GOLD)
    icon.line([31, 11, 44, 13, 33, 26], CREAM, 2.5)
    icon.line([46, 36, 54, 34, 59, 38], TEAL, 2)
    icon.line([9, 19, 14, 16, 18, 17], TEAL, 2)


def super_star(icon):
    icon.star(33, 33, 27, 13, "#be792e")
    icon.star(30, 29, 27, 13, GOLD)
    icon.star(30, 29, 16, 7, "#ffdf83", 5, None)
    icon.polygon([30, 18, 39, 29, 30, 42, 21, 29], "#f8a93c", None)
    icon.line([30, 21, 24, 28, 30, 35], CREAM, 2)
    icon.star(54, 13, 6, 2, "#fdf0db", 4, None)


def fire(icon):
    for i in range(5):
        angle = -pi / 2 + 2 * pi * i / 5
        x, y = 32 + cos(angle) * 17, 32 + sin(angle) * 17
        icon.ellipse([x - 9, y - 10, x + 9, y + 10], "#ed694c")
    icon.ellipse([16, 16, 48, 48], "#b94c57")
    icon.polygon([21, 39, 24, 32, 31, 25, 33, 30, 40, 20, 45, 35, 43, 42, 33, 47, 25, 45],
                 "#ffbc54", None)
    icon.polygon([27, 40, 34, 31, 39, 39, 34, 43], CREAM, None)


def boomerang(icon):
    icon.polygon([7, 45, 17, 25, 30, 10, 38, 8, 48, 11, 58, 19, 54, 25, 39, 23, 32, 27, 26, 43,
                  19, 51, 11, 53], "#8e73ca")
    icon.polygon([10, 45, 20, 26, 33, 13, 40, 11, 54, 19, 49, 21, 36, 18, 30, 24, 20, 41, 16, 48],
                 "#d1b6fd", None)
    icon.line([24, 46, 35, 41, 50, 40, 56, 35], TEAL, 2)
    icon.line([31, 52, 43, 50, 52, 45], "#a7b8f6", 2)


def hound(icon):
    # The Track Hound: a brass clockwork hound's head on a bellows neck, with a lamp eye and its jaw open.
    icon.polygon([22, 14, 27, 2, 35, 15], "#9c6d14")
    icon.polygon([25, 13, 27.5, 6, 31, 14], "#1c1d24", None)
    icon.box([10, 55, 38, 61], "#c58a1a", 2)
    icon.polygon([15, 43, 33, 43, 35, 57, 13, 57], "#2e3039")
    for y in (48, 53):
        icon.line([15, y, 33, y], "#565967", 1.5)
    icon.ellipse([12, 39, 36, 47], TEAL)
    icon.polygon([27, 36, 48, 40, 54, 44, 51, 48, 36, 47, 27, 43], "#d39a1c")
    icon.polygon([30, 33, 55, 32, 52, 40, 31, 38], "#2a1418", None)
    icon.polygon([33, 38, 44, 39, 48, 42, 41, 44, 33, 42], "#e5485a", None)
    for x in (37, 42, 47):
        icon.polygon([x - 2, 41, x, 37, x + 2, 41], CREAM, None)
    icon.ellipse([8, 12, 40, 42], "#d39a1c")
    icon.polygon([27, 19, 45, 20, 54, 22, 59, 27, 57, 32, 33, 34], "#d39a1c")
    for x in (38, 43, 48, 53):
        icon.polygon([x - 2, 33, x, 37, x + 2, 33], CREAM, None)
    icon.ellipse([53, 22, 61, 29], "#1c1d24")
    icon.line([31, 22, 44, 23, 52, 25], "#f6d77a", 2)
    icon.polygon([11, 21, 6, 3, 23, 13], "#d39a1c")
    icon.polygon([11, 17, 9, 8, 18, 13], "#1c1d24", None)
    icon.ellipse([23, 18, 35, 30], "#1c1d24")
    icon.ellipse([25.5, 20.5, 32.5, 27.5], TEAL, None)
    icon.ellipse([26.5, 21.5, 29, 24], "#e9ffff", None)
    icon.ellipse([23, 31, 32, 40], "#9c6d14")
    icon.ellipse([26, 34, 29, 37], "#f6d77a", None)
    icon.line([12, 33, 13, 26, 17, 21], CREAM, 1.5)


def horn(icon):
    icon.polygon([8, 26, 24, 25, 46, 14, 49, 44, 25, 37, 10, 38], "#d16f48")
    icon.polygon([22, 34, 30, 37, 27, 53, 17, 51], "#a74442")
    icon.ellipse([38, 12, 57, 47], GOLD)
    icon.ellipse([42, 18, 53, 41], "#7b3f4d")
    icon.line([44, 23, 48, 20, 51, 22], CREAM, 1.5)
    icon.line([26, 25, 37, 20], "#ffca8c", 2)
    icon.line([56, 13, 59, 21], TEAL, 2)
    icon.line([56, 43, 59, 37], TEAL, 2)


def eight(icon):
    colors = ["#69cfa2", "#65a5f3", "#c49cf0", "#fd8070", "#e9b64f", "#74cde6", "#ec9173", "#fadc80"]
    for i, color in enumerate(colors):
        a = pi * i / 4
        x, y = 32 + 22 * cos(a), 32 + 22 * sin(a)
        icon.star(x, y, 7, 4.5, color, 4)
    icon.ellipse([21, 13, 43, 34], "#495886")
    icon.ellipse([20, 29, 44, 52], "#495886")
    icon.ellipse([26, 18, 38, 30], "#19263c", TEAL)
    icon.ellipse([25, 35, 39, 47], "#19263c", TEAL)
    icon.line([21, 33, 26, 31, 39, 32, 43, 29], "#a8d7fe", 2)


def coin(icon):
    icon.ellipse([15, 9, 55, 57], "#ae6c2d")
    icon.ellipse([9, 8, 49, 56], GOLD)
    icon.ellipse([14, 13, 44, 51], "#e9a63c", "#ffde90", 1)
    icon.polygon([22, 25, 29, 18, 36, 24, 33, 37, 28, 44, 21, 38], "#ffe29b")
    icon.line([17, 23, 22, 17, 27, 15], CREAM, 2)


def pennant(icon):
    # The Decoy Pennant: a see-through lavender pennant waving from a short gold staff.
    icon.line([17, 60, 17, 9], INK, 8)
    icon.line([17, 60, 17, 9], "#f2cc5a", 4)
    icon.polygon([19, 12, 28, 15, 37, 12, 46, 17, 61, 29, 47, 30, 38, 36, 28, 34, 19, 42], "#c3a9ff")
    icon.polygon([45, 18, 59, 28.5, 47, 29, 40, 32], "#9b7cf2", None)
    icon.polygon([20, 13.5, 25, 14.5, 25, 38.5, 20, 40.5], "#f1e9ff", None)
    icon.line([30, 17, 32, 25, 30, 32], "#9b7cf2", 1.5)
    icon.line([40, 16, 41, 23, 39, 31], "#9b7cf2", 1.5)
    icon.line([27, 19, 33, 17, 37, 16], CREAM, 1.5)
    icon.box([12, 42, 22, 46], "#c9941e", 2)
    icon.ellipse([11, 3, 23, 15], "#f2cc5a")
    icon.line([14, 8, 16, 6], CREAM, 1.5)
    icon.star(50, 47, 7, 3, TEAL, 4, None)


def feather(icon):
    icon.polygon([10, 44, 15, 31, 22, 21, 34, 11, 51, 7, 54, 15, 53, 25, 47, 34, 38, 38, 30, 47,
                  17, 50], "#a9deda")
    icon.polygon([18, 38, 28, 24, 42, 15, 50, 11, 50, 20, 43, 29, 36, 34, 27, 42], "#e4f5d8", None)
    icon.line([12, 55, 23, 46, 34, 34, 47, 17], "#488e9d", 2)
    icon.line([29, 40, 42, 34], "#70b5bb", 1.5)
    icon.line([34, 34, 33, 24], "#70b5bb", 1.5)
    icon.star(51, 44, 8, 3, GOLD, 4, None)


# ---------------------------------------------------------------- campus alternates
# Icons for the original alternate props (art/items/source/author_items.py, "campus alternates"). Each keeps its
# prop's colours. build_atlas(alternates=True) draws them into the cells of the icons they replace, for
# campus-item-icons-alt.png and retro-item-icons-alt.png; every other cell is drawn as before.


def ellipse_points(cx, cy, rx, ry, start=0.0, end=360.0, steps=24, turn=0.0):
    """Flat points along an ellipse from start to end degrees, clockwise from +x on screen, turned turn degrees."""
    c, s = cos(radians(turn)), sin(radians(turn))
    points = []
    for i in range(steps + 1):
        a = radians(start + (end - start) * i / steps)
        x, y = rx * cos(a), ry * sin(a)
        points.extend((cx + x * c - y * s, cy + x * s + y * c))
    return points


def turned(points, cx, cy, degrees):
    """Flat points turned clockwise on screen about (cx, cy)."""
    c, s = cos(radians(degrees)), sin(radians(degrees))
    out = []
    for x, y in zip(points[::2], points[1::2]):
        out.extend((cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c))
    return out


def turbo(icon, golden=False):
    # The Turbo: a tall boost canister with a valve wheel on top and a double up-chevron label. The Turbo Relay is
    # the gold one, in a burst like the golden mushroom's.
    if golden:
        icon.star(32, 33, 29, 15, "#bb782f", 8, None)
        icon.star(54, 16, 6, 2.5, CREAM, 4, None)
        body, light, shade, band, label, arrow = "#e8a000", "#ffd04a", "#c07c00", "#a86e08", "#fff1c8", "#e08a00"
        valve, hole = "#fff1c8", "#b07a10"
    else:
        body, light, shade, band, label, arrow = "#14b8d6", "#7fe6f5", "#0e93b2", "#0b6f8a", "#fbfbf4", "#ff6e1a"
        valve, hole = "#d8232c", "#7d1418"
    icon.box([28.5, 8, 35.5, 18], "#c4c8d2", 1.5)
    icon.box([16, 15, 48, 61], body, 9)
    icon.box([40, 21, 45, 56], shade, 2.5, None)
    icon.box([19.5, 21, 24, 56], light, 2.2, None)
    icon.line([18.5, 24.5, 45.5, 24.5], band, 2.5)
    icon.line([18.5, 53, 45.5, 53], band, 2.5)
    icon.box([16, 29.5, 48, 47.5], label, 1)
    for top in (36.8, 30.8):
        icon.polygon([24.5, top + 6, 32, top, 39.5, top + 6, 39.5, top + 9.5, 32, top + 3.5, 24.5, top + 9.5], arrow,
                     width=1)
    icon.line([21, 22, 23, 18.5, 27, 17], CREAM, 2)
    icon.ellipse([19, 3, 45, 14], valve)
    icon.ellipse([24.5, 6, 39.5, 11], hole, None)
    icon.line([26, 6.8, 38, 10.2], valve, 2)
    icon.line([26, 10.2, 38, 6.8], valve, 2)
    icon.ellipse([29.8, 7.3, 34.2, 9.7], "#c4c8d2", INK, 1)


def cone(icon):
    # The Marker: an orange traffic cone with two white bands on a square black base.
    def edge(y, side):
        return 32 + side * (3.4 + 0.2805 * (y - 8))

    icon.polygon([12, 46, 52, 46, 58.5, 53, 5.5, 53], "#4a4d5a")
    icon.box([5.5, 52, 58.5, 58.5], "#2b2d36", 2)
    icon.line([14, 48.5, 30, 48.5], "#8a8f9e", 1.5)
    icon.polygon([30, 5.5, 34, 5.5, edge(8, 1), 8, edge(48.5, 1), 48.5, 41, 51.8, 32, 52.8, 23, 51.8,
                  edge(48.5, -1), 48.5, edge(8, -1), 8], "#ff6a14")
    icon.polygon([33.8, 9.5, edge(9.5, 1) - 1.8, 9.5, edge(47, 1) - 1.8, 47, 40, 50.5], "#d9500c", None)
    icon.polygon([29.6, 10, 31, 10, 24.8, 49.5, 21, 48.5], "#ff9a55", None)
    for y0, y1 in ((18.5, 25), (32.5, 39.5)):
        icon.polygon([edge(y0, -1) + 1.5, y0, 32, y0 + 1.3, edge(y0, 1) - 1.5, y0, edge(y1, 1) - 1.5, y1, 32, y1 + 1.6,
                      edge(y1, -1) + 1.5, y1], "#fbfbf4", None)
        icon.polygon([edge(y0, 1) - 6, y0 + 0.9, edge(y0, 1) - 1.5, y0, edge(y1, 1) - 1.5, y1, edge(y1, 1) - 6.5,
                      y1 + 1.2], "#d9d6cc", None)
    icon.line([28.2, 12, 26.8, 17], CREAM, 1.5)
    icon.line([25.6, 27.5, 24.4, 31.5], CREAM, 1.5)


def bank_puck(icon):
    # The Bank Shot: a chunky green rubber puck with a gold bumper band, three cream chevrons and a gold boss on top.
    green, deep, light, gold = "#1fa846", "#0c6428", "#5fd472", "#f5b625"
    icon.polygon([7, 27] + ellipse_points(32, 40, 25, 11, 180, 0, 18) + [57, 27], green)
    icon.polygon(ellipse_points(32, 39.6, 23, 9.8, 160, 20, 14) + ellipse_points(32, 36.5, 23, 9.8, 20, 160, 14), deep,
                 None)
    icon.polygon(ellipse_points(32, 30.5, 25, 11, 180, 0, 18) + ellipse_points(32, 35, 25, 11, 0, 180, 18), gold,
                 width=1.5)
    icon.line(ellipse_points(32, 32.2, 23.5, 10.5, 168, 128, 6), "#ffe07a", 1.5)
    icon.ellipse([7, 16, 57, 38], green)
    icon.ellipse([12, 18, 50, 35], "#3cc35c", None)
    icon.ellipse([16, 19.5, 42, 30], light, None)
    for degrees in (30, 150, 270):
        a = radians(degrees)
        tx, ty, nx, ny = -sin(a), cos(a), cos(a), sin(a)
        points = []
        for u, v in ((-3.6, 4.6), (-0.6, 4.6), (3.6, 0), (-0.6, -4.6), (-3.6, -4.6), (0.6, 0)):
            x = 13.5 * nx + u * tx + v * nx
            y = 13.5 * ny + u * ty + v * ny
            points.extend((32 + x, 27 + y * 0.44))
        icon.polygon(points, CREAM, width=1)
    icon.ellipse([27.5, 24.5, 36.5, 29.5], gold, INK, 1.5)
    icon.ellipse([29.5, 25.2, 33, 27.2], "#ffe07a", None)
    icon.line(ellipse_points(32, 27, 22, 9, 195, 245, 6), CREAM, 1.5)


def paper_glider(icon):
    # The Route Finder: a red folded paper glider flying up and to the right, with white wingtip stripes, folded-up
    # tips and an amber tail lamp, and dots behind it for its route.
    k, cx, cy = 0.94, 39, 25

    def place(points):
        return turned([v * k + (cx if i % 2 == 0 else cy) for i, v in enumerate(points)], cx, cy, 45)

    for side, wing, fin in ((-1, "#e1252b", "#fbfbf4"), (1, "#b51a22", "#d9d9d0")):
        icon.polygon(place([0, -27, side * 25.5, 14, side * 25.5, 20.5, 0, 23]), wing)
        icon.polygon(place([side * 17, 1.4, side * 20.5, 7, side * 20.5, 20, side * 17, 20.4]), "#fbfbf4", None)
        icon.polygon(place([side * 25.5, 13.5, side * 29.5, 11, side * 30, 18.5, side * 25.5, 20.5]), fin, width=1.5)
    icon.line(place([0, -26, 0, 22.5]), INK, 1.5)
    icon.line(place([-4.5, -17, -18, 4]), CREAM, 1.5)
    x, y = place([0, 23.5])
    icon.ellipse([x - 2.6, y - 2.6, x + 2.6, y + 2.6], "#ffc93a", INK, 1)
    for d in (6, 11, 16):
        icon.ellipse([x - d * 0.707 - 1.7, y + d * 0.707 - 1.7, x - d * 0.707 + 1.7, y + d * 0.707 + 1.7], TEAL, None)


def signal_lantern(icon):
    # The Lead Signal: a blue signal lantern with a glowing core and lens, a domed cap and carry ring, on white wings.
    blue, deep, light, gold = "#2a5fe8", "#0b2b8a", "#95b7ff", "#f5b625"
    for root, angles in ((21, (232, 208, 186)), (43, (308, 332, 354))):
        for degrees, length in zip(angles, (19, 16, 12.5)):
            a = radians(degrees)
            x, y = root + cos(a) * length * 0.5, 33 + sin(a) * length * 0.5
            icon.polygon(ellipse_points(x, y, length * 0.5, 3.4, 0, 360, 16, degrees), "#fbfbf8", width=1.5)
            tip_x, tip_y = root + cos(a) * length * 0.78, 33 + sin(a) * length * 0.78
            icon.polygon(ellipse_points(tip_x, tip_y, length * 0.2, 1.8, 0, 360, 12, degrees), "#b7cdfb", None)
    icon.box([17, 47, 47, 57], blue, 4)
    icon.box([19, 52.5, 45, 55], deep, 1.2, None)
    icon.box([20, 22, 44, 49], "#5cc8ff", 2)
    icon.ellipse([23, 25, 41, 47], "#e8fbff", None)
    for x in (23.5, 40.5):
        icon.line([x, 23, x, 48], blue, 2.5)
    icon.ellipse([25, 28, 39, 42], "#e8fbff", gold, 2.5)
    icon.ellipse([27.5, 30.5, 31, 34], "#ffffff", None)
    icon.box([18, 19.5, 46, 24], gold, 2, INK, 1.5)
    icon.box([18, 46.5, 46, 50.5], gold, 2, INK, 1.5)
    icon.polygon(ellipse_points(32, 21, 15.5, 11.5, 180, 360, 16), blue)
    icon.polygon(ellipse_points(27.5, 16.5, 5.5, 3.2, 0, 360, 12, -20), light, None)
    icon.line([21.5, 17, 24, 13.5, 28.5, 11.5], CREAM, 1.5)
    icon.ellipse([27, -0.5, 37, 8.5], None, INK, 3.5)
    icon.ellipse([28, 0.5, 36, 7.5], None, "#ffe07a", 1.6)
    icon.ellipse([28.5, 6.5, 35.5, 11.5], gold, INK, 1.5)


def alarm_clock(icon):
    # The Time Charge: a black twin-bell alarm clock showing five to twelve, its fuse burning down to a spark.
    brass, brass_deep = "#f2b22e", "#b9801a"
    for side in (-1, 1):
        icon.line([31 + side * 9, 23, 31 + side * 12.5, 18.5], INK, 5)
        icon.line([31 + side * 9, 23, 31 + side * 12.5, 18.5], brass_deep, 2.5)
        x, y = 31 + side * 14.5, 15.5
        icon.polygon(ellipse_points(x, y, 9, 8, 180, 360, 12, side * 28), brass)
        icon.line(ellipse_points(x, y, 7.5, 6.5, 200, 250, 4, side * 28) if side < 0
                  else ellipse_points(x, y, 7.5, 6.5, 230, 270, 4, side * 28), CREAM, 1.5)
        icon.line(turned([x - 8, y, x + 8, y], x, y, side * 28), brass_deep, 2)
    icon.ellipse([10, 18, 52, 60], "#1d1e28")
    icon.line(ellipse_points(31, 39, 19.2, 19.2, 195, 245, 6), "#6b7080", 1.5)
    icon.ellipse([13.5, 21.5, 48.5, 56.5], brass, INK, 1.5)
    icon.ellipse([17, 25, 45, 53], "#fbf3dc", brass_deep, 1)
    for k in range(4):
        a = radians(90 * k)
        icon.line([31 + 10.5 * cos(a), 39 + 10.5 * sin(a), 31 + 12.5 * cos(a), 39 + 12.5 * sin(a)], "#2a2b33", 2)
    for tip in ((31, 30.5), (25.5, 29.5)):
        icon.line([31, 39, *tip], INK, 4)
        icon.line([31, 39, *tip], "#d8232c", 2.2)
    icon.ellipse([29.2, 37.2, 32.8, 40.8], brass, INK, 1)
    icon.box([28, 14.5, 34, 19.5], brass, 1.5, INK, 1.5)
    icon.line([31, 15, 33.5, 10, 39, 6.5, 45.5, 6.8, 49, 8.5], INK, 5.5)
    icon.line([31, 15, 33.5, 10, 39, 6.5, 45.5, 6.8, 49, 8.5], "#e9d6a6", 3)
    icon.star(52.5, 8.5, 7.5, 3, "#ffd84a", 6, None)
    icon.star(52.5, 8.5, 3.5, 1.5, CREAM, 4, None)


def pace_car(icon):
    # The Pace Car: a black mini pace car with a gold stripe, chunky wheels, a light bar and a rear wing. Nose right.
    black, gold = "#2c2f3b", "#f5b625"
    icon.line([9.5, 36.5, 9.5, 31.5], INK, 4)
    icon.line([9.5, 36.5, 9.5, 31.5], "#4a4d5a", 1.8)
    icon.box([3.5, 28.5, 17.5, 33], black, 1.5, INK, 1.5)
    icon.line([5, 29.8, 16, 29.8], gold, 1.2)
    icon.polygon(ellipse_points(29, 38, 12, 9, 180, 360, 14), "#34507e")
    icon.line([20.5, 35.5, 24, 31.5, 28.5, 30], "#a9c6ee", 1.8)
    icon.line([28.5, 31, 28.5, 26.5], INK, 3.5)
    icon.box([19.5, 23, 37.5, 28.5], "#ffb21e", 2.5)
    icon.box([25, 24.4, 32, 27.1], "#fff8e6", 1, None)
    icon.polygon([56.4, 52.6, 57.4, 50, 57.7, 47.3, 56.5, 44.5, 55.4, 42.7, 49, 41.2, 43.4, 39.9, 37.2, 38.6, 20.6, 38,
                  12, 36.6, 8.1, 35.8, 6.6, 37.5, 6.3, 40.5, 6.6, 47, 7.3, 52.6], black)
    icon.polygon([9, 49.5, 55.5, 49.5, 55.8, 51.2, 8.8, 51.2], "#16171d", None)
    icon.line([54.5, 44.4, 43.4, 42, 37.2, 40.7, 20.6, 40.1, 9, 38.4], gold, 2.4)
    icon.line([45, 41.2, 52.5, 42.6], CREAM, 1.3)
    icon.ellipse([55, 44, 58.6, 47.6], "#fff8e6", INK, 1)
    icon.ellipse([5.2, 39.6, 8.6, 43], "#ff2a2a", INK, 1)
    for x in (16, 47):
        icon.ellipse([x - 7, 44.5, x + 7, 58.5], "#24252c")
        icon.ellipse([x - 3.6, 47.9, x + 3.6, 55.1], "#d9dce4", INK, 1)
        icon.ellipse([x - 2.3, 49, x - 0.3, 51], "#ffffff", None)
    icon.star(43, 21, 5, 2, CREAM, 4, None)


def safety_flag(icon):
    # The Safety Flag: a yellow flag rippling from a short gold staff, its edge glowing.
    def top(x):
        u = (x - 16) / 43
        return 9.5 + 4 * u * u + 2.6 * sin(2 * pi * (x - 16) / 24 - 0.6) + 0.6 * u

    def bottom(x):
        u = (x - 16) / 43
        return 37 + 4 * u * u + 2.6 * sin(2 * pi * (x - 16) / 24 - 0.6) - 1.8 * u

    xs = [16 + 43 * i / 16 for i in range(17)]
    outline = [v for x in xs for v in (x, top(x))] + [v for x in reversed(xs) for v in (x, bottom(x))]
    icon.polygon(outline, "#fff3a6")
    inner_xs = [x for x in xs if x < 57]
    inner = ([v for x in inner_xs for v in (x, top(x) + 2.8)]
             + [v for x in reversed(inner_xs) for v in (x, bottom(x) - 2.8)])
    icon.polygon(inner, "#ffd21f", None)
    for start in (22, 46):
        band = [x for x in inner_xs if start <= x <= start + 8]
        shade = [v for x in band for v in (x, top(x) + 2.8)] + [v for x in reversed(band) for v in (x, bottom(x) - 2.8)]
        icon.polygon(shade, "#ffb000", None)
    icon.line([v for x in inner_xs[1:8] for v in (x, top(x) + 4.5)], CREAM, 1.5)
    icon.line([14, 61, 14, 9], INK, 7.5)
    icon.line([14, 61, 14, 9], "#f5b625", 3.5)
    icon.line([13, 58, 13, 12], "#ffe07a", 1.2)
    icon.box([10.5, 38.5, 17.5, 42], "#ffe07a", 1.5, INK, 1.5)
    icon.ellipse([9.5, 2, 18.5, 11], "#ffe07a")
    icon.line([12, 5.5, 14, 4], CREAM, 1.5)
    icon.star(46, 51, 7, 3, CREAM, 4, None)
    icon.star(57, 45, 4, 1.6, "#fff3a6", 4, None)


def spirit_torch(icon):
    # The Rally Volley: a brass torch cup on a red-wrapped handle, holding a layered flame that throws sparks.
    def lean(points):
        return turned(points, 32, 40, 12)

    icon.polygon(lean([29, 58, 35, 58, 36.2, 36, 27.8, 36]), "#7a4a22")
    for y in (41, 47, 53):
        icon.polygon(lean([28.6, y + 2.2, 35.6, y - 1.4, 35.6, y + 1.4, 28.6, y + 5]), "#d8232c", None)
    icon.polygon(lean([27, 55.5, 37, 55.5, 37, 62, 27, 62]), "#f5b625", width=1.5)
    icon.polygon(lean([27.5, 38.5, 36.5, 38.5, 46.5, 26.5, 47.5, 24, 16.5, 24, 17.5, 26.5]), "#f5b625")
    icon.line(lean([26.5, 33, 37.5, 33]), "#c9851a", 2)
    icon.line(lean([20.5, 26.5, 26, 34]), CREAM, 1.5)
    icon.polygon(lean(ellipse_points(32, 24.3, 15.5, 3.4, 0, 360, 16)), "#c9851a", width=1.5)
    icon.polygon(lean([18, 24, 13.5, 17, 15.5, 9.5, 20, 13, 22.5, 4.5, 28.5, 10, 32, 1.5, 37, 9.5, 42, 4, 44, 12.5,
                       49, 9.5, 49.5, 17, 46, 24]), "#ff4512")
    icon.polygon(lean([20.5, 24, 18.5, 18, 21.5, 15.5, 24, 9.5, 28.5, 14, 32, 7, 36, 14, 40.5, 10, 42.5, 16.5,
                       45.5, 18.5, 43.5, 24]), "#ffae2a", None)
    icon.polygon(lean([25, 24, 24.5, 19.5, 28, 17, 32, 12, 35.5, 17.5, 39, 19.5, 39, 24]), "#fff4c0", None)
    for x, y, r in ((8.5, 12, 3.6), (58, 6, 3.2), (59, 22, 2.6)):
        icon.star(x, y, r, r * 0.4, "#fff4c0", 4, None)


def flying_disc(icon):
    # The Return Disc: a blue flying disc with a white ring and a gold return arrow on its crown.
    turn = -12
    icon.line([6, 50, 14, 55, 26, 57.5], TEAL, 2)
    icon.line([13, 60, 22, 61.5], "#a7b8f6", 2)
    icon.polygon(ellipse_points(31, 37.5, 25, 13, 0, 360, 32, turn), "#1646a8")
    icon.polygon(ellipse_points(31, 33, 25, 13, 0, 360, 32, turn), "#2b72f2")
    icon.line(ellipse_points(31, 33, 20.5, 10.4, 0, 360, 32, turn), "#fbfbf8", 2.2)
    icon.line(ellipse_points(31, 33, 23.2, 11.8, 195, 250, 6, turn), CREAM, 1.5)
    arc = ellipse_points(31, 33, 10.5, 5.4, 40, 290, 18, turn)
    icon.line(arc, INK, 4.4)
    icon.line(arc, "#ffc42a", 2.4)
    x, y = arc[-2], arc[-1]
    head = turned([x - 3.6, y + 0.8, x + 2.8, y - 2.6, x + 2.2, y + 3.6], x, y, turn)
    icon.polygon(head, "#ffc42a", width=1)
    icon.polygon(ellipse_points(31, 33, 3.2, 1.8, 0, 360, 12, turn), "#ffc42a", width=1)


def hand_bell(icon):
    # The Bell Burst: a brass hand bell on a red handle, rung so its clapper shows, with the burst of its ring.
    def place(points):
        return turned([v + (30 if i % 2 == 0 else 33) for i, v in enumerate(points)], 30, 33, -38)

    for r, color in ((13, TEAL), (19, "#a7b8f6")):
        icon.line(place(ellipse_points(0, 14, r * 1.1, r * 0.55, 30, 150, 10)), color, 2)
    icon.polygon(place([-4.5, -15, 4.5, -15, 3.5, -24, 3.5, -33, -3.5, -33, -3.5, -24]), "#d8232c")
    icon.line(place([-1.5, -31, -1.5, -18]), "#ff8a80", 1.5)
    icon.polygon(place([-6, -15, -5.5, -12.5, -9.5, -10, -11.5, -3, -13.5, 4, -17.5, 9, -19.5, 11.5, 0, 14.5,
                        19.5, 11.5, 17.5, 9, 13.5, 4, 11.5, -3, 9.5, -10, 5.5, -12.5, 6, -15]), "#f5b625")
    icon.polygon(place([-9, -8, -6.5, -11, -3, -12, -6.5, -2, -9.5, 7, -14, 9]), "#ffe07a", None)
    icon.polygon(place(ellipse_points(0, 11.5, 19.5, 5, 0, 360, 20)), "#c9851a")
    icon.polygon(place(ellipse_points(0, 13.5, 3.8, 3.8, 0, 360, 12)), "#3a3b46", width=1.5)
    icon.polygon(place([-6, -18.5, 6, -18.5, 6, -14.5, -6, -14.5]), "#ffe07a", width=1.5)


def pit_toolbox(icon):
    # The Pit Kit: a gold pit toolbox with a red band, black handle and latches, inside a ring of eight item colours.
    ring = ["#ff6a14", "#1fa846", "#14b8d6", "#e1252b", "#f9c552", "#3a3c48", "#ece7da", "#ffd21f"]
    def grow(points):
        return [32 + (v - 32) * 1.2 if i % 2 == 0 else 34 + (v - 34) * 1.2 for i, v in enumerate(points)]

    # The minis sit off the diagonals, between the box's corners and the handle.
    for k, color in enumerate(ring):
        a = radians(-67.5 + 45 * k)
        x, y = 32 + 23 * cos(a), 33 + 22 * sin(a)
        icon.ellipse([x - 4.6, y - 4.6, x + 4.6, y + 4.6], color, INK, 1.5)
        icon.ellipse([x - 2.6, y - 2.8, x - 0.6, y - 0.8], "#ffffff" if k != 6 else CREAM, None)
    handle = grow([26, 28, 26, 23, 29, 21, 35, 21, 38, 23, 38, 28])
    icon.line(handle, INK, 5)
    icon.line(handle, "#4a4c58", 2.4)
    icon.box(grow([21, 31, 43, 46]), "#ffc42a", 3)
    icon.box(grow([22.8, 37, 41.2, 40.5]), "#d8232c", 0.6, None)
    icon.box(grow([23.5, 33, 25.8, 44]), "#ffdf7a", 1.2, None)
    icon.box(grow([20, 27, 44, 32.5]), "#ffdf7a", 2.4)
    icon.line(grow([22.5, 29.2, 28, 29.2]), CREAM, 1.5)
    for x in (25.5, 38.5):
        icon.box(grow([x - 1.6, 30.5, x + 1.6, 34.5]), "#24252c", 0.7, INK, 1)


def vault_spring(icon):
    # The Vault: a springboard, an orange pad with a white up-chevron on a yellow coil spring over a dark base.
    icon.polygon([17, 52] + ellipse_points(32, 56, 15, 5, 180, 0, 12) + [47, 52], "#2a2b33")
    icon.ellipse([17, 47, 47, 57], "#4a4d5a")
    for i in range(7):
        y = 49 - i * 3.6
        icon.ellipse([21, y - 3.2, 43, y + 3.2], None, INK, 3.4)
        icon.ellipse([21.8, y - 2.4, 42.2, y + 2.4], None, "#ffd43c", 1.6)
    icon.polygon([10, 22] + ellipse_points(32, 26, 22, 7.5, 180, 0, 18) + [54, 22], "#ff6e1a")
    icon.line(ellipse_points(32, 24.3, 20.8, 7.5, 172, 8, 16), "#fbfbf4", 1.8)
    icon.ellipse([10, 14.5, 54, 29.5], "#ff6e1a")
    icon.ellipse([16, 16.5, 48, 27], "#ffa14a", None)
    icon.polygon([24, 24, 32, 18, 40, 24, 40, 26.6, 32, 20.8, 24, 26.6], "#fbfbf4", width=1)
    icon.line([19, 10, 21, 4.5], TEAL, 2)
    icon.line([45, 10, 43, 4.5], TEAL, 2)
    icon.star(53, 45, 6, 2.4, GOLD, 4, None)


# Cells of the alternate icons, keyed as in build_atlas.
ALTERNATES = {
    0: turbo, 1: lambda icon: turbo(icon, True), 4: cone, 5: bank_puck, 6: paper_glider, 7: signal_lantern,
    8: alarm_clock, 9: pace_car, 12: safety_flag, 13: spirit_torch, 14: flying_disc, 16: hand_bell, 17: pit_toolbox,
    20: vault_spring,
}


def build_atlas(retro=False, alternates=False):
    art = [
        mushroom, lambda icon: mushroom(icon, True), slipstream, grip, peel,
        lambda icon: puck(icon, "#4ab587", "#a4e5a7", "#286d66"),
        lambda icon: puck(icon, "#dd6266", "#f6a18c", "#9c455b"),
        lambda icon: puck(icon, "#4d88d5", "#96d8ec", "#344d88", True),
        bomb, rocket, canister, lightning, super_star, fire, boomerang, hound, horn, eight, coin, pennant, feather,
    ]
    if alternates:
        for cell, draw in ALTERNATES.items():
            art[cell] = draw
    cell = 32 if retro else CELL
    resampling = Image.Resampling.NEAREST if retro else Image.Resampling.LANCZOS
    atlas = Image.new("RGBA", (COLUMNS * cell, 4 * cell))
    for i, draw in enumerate(art):
        icon = Icon()
        draw(icon)
        atlas.paste(icon.image.resize((cell, cell), resampling), (i % COLUMNS * cell, i // COLUMNS * cell))
    for offset, single in enumerate((0, 4, 5, 6)):
        x, y = single % COLUMNS * cell, single // COLUMNS * cell
        image = atlas.crop((x, y, x + cell, y + cell))
        stack = Image.new("RGBA", (cell, cell))
        small_size = round(56 * cell / CELL)
        front_size = round(73 * cell / CELL)
        small = image.resize((small_size, small_size), resampling)
        stack.alpha_composite(small, (0, round(cell / CELL)))
        stack.alpha_composite(small, (cell - small_size, round(cell / CELL)))
        stack.alpha_composite(image.resize((front_size, front_size), resampling),
                              (round(11 * cell / CELL), round(22 * cell / CELL)))
        atlas.paste(stack, (offset * cell, 3 * cell))
    return atlas


def panel_grain():
    texture = Image.new("RGBA", (8, 8))
    for point, alpha in [((0, 0), 32), ((4, 4), 30), ((2, 6), 25), ((6, 2), 23), ((1, 3), 21), ((5, 7), 18)]:
        texture.putpixel(point, (214, 231, 255, alpha))
    return texture


if __name__ == "__main__":
    destination = Path(__file__).resolve().parent.parent
    build_atlas().save(destination / "campus-item-icons.png", optimize=True)
    build_atlas(retro=True).save(destination / "retro-item-icons.png", optimize=True)
    build_atlas(alternates=True).save(destination / "campus-item-icons-alt.png", optimize=True)
    build_atlas(retro=True, alternates=True).save(destination / "retro-item-icons-alt.png", optimize=True)
    panel_grain().save(destination / "retro-panel-grain.png", optimize=True)
