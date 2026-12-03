"""Build the transparent Campus Circuit item icon atlas using Pillow."""
from math import cos, pi, sin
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
        self.draw.polygon(list(zip(scaled[::2], scaled[1::2])), fill=fill, outline=outline, width=width * SCALE)

    def ellipse(self, box, fill, outline=INK, width=2):
        self.draw.ellipse(self.points(box), fill=fill, outline=outline, width=width * SCALE)

    def line(self, points, fill, width=2):
        self.draw.line(self.points(points), fill=fill, width=round(width * SCALE), joint="curve")

    def box(self, bounds, fill, radius=5, outline=INK, width=2):
        self.draw.rounded_rectangle(self.points(bounds), radius * SCALE, fill, outline, width * SCALE)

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


def ink(icon):
    icon.polygon([20, 24, 24, 16, 32, 10, 41, 13, 48, 21, 49, 32, 45, 40, 49, 48, 40, 51, 33, 43,
                  26, 53, 18, 50, 22, 40, 13, 40, 10, 34], "#7e74a7")
    icon.polygon([23, 24, 25, 18, 32, 13, 39, 15, 44, 22, 38, 20, 30, 20], "#bdafdf", None)
    icon.ellipse([23, 25, 43, 36], "#302b49")
    icon.line([26, 28, 39, 28], "#6cf4e8", 2)
    icon.ellipse([8, 45, 15, 53], "#393151")
    icon.ellipse([49, 45, 59, 56], "#393151")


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


def plant(icon):
    icon.line([31, 56, 32, 47, 36, 35], "#285258", 9)
    icon.line([31, 56, 32, 47, 36, 35], "#70b878", 5)
    icon.polygon([33, 48, 43, 43, 54, 45, 47, 52, 36, 54], "#6ecc93")
    icon.polygon([33, 47, 20, 40, 12, 43, 15, 51, 26, 53], "#6ecc93")
    icon.polygon([10, 27, 18, 12, 31, 8, 47, 15, 55, 24, 50, 31, 42, 42,
                  26, 43, 15, 36], "#c54970")
    icon.polygon([14, 27, 23, 22, 35, 23, 48, 17, 54, 24, 45, 33, 35, 39, 24, 37], "#593354")
    icon.polygon([22, 23, 30, 24, 28, 31], CREAM, None)
    icon.polygon([37, 23, 45, 20, 42, 28], CREAM, None)
    icon.polygon([29, 37, 34, 32, 40, 36], CREAM, None)
    icon.line([20, 16, 27, 12, 34, 12], PINK, 2)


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


def ghost(icon):
    icon.polygon([9, 37, 11, 23, 21, 12, 35, 8, 48, 12, 54, 24, 53, 35, 60, 44, 55, 49, 47, 47,
                  42, 54, 34, 51, 27, 56, 21, 51, 13, 53, 15, 44], "#b5e5db")
    icon.polygon([11, 35, 22, 47, 31, 44, 40, 47, 48, 40, 55, 44, 48, 47, 42, 51, 34, 48, 27, 53,
                  21, 47, 16, 49, 18, 43], "#68aca9", None)
    icon.polygon([23, 26, 27, 28, 26, 34, 21, 31], "#3e4365", None)
    icon.polygon([37, 23, 40, 26, 39, 32, 34, 31], "#3e4365", None)
    icon.star(49, 13, 7, 3, TEAL, 4, None)


def feather(icon):
    icon.polygon([10, 44, 15, 31, 22, 21, 34, 11, 51, 7, 54, 15, 53, 25, 47, 34, 38, 38, 30, 47,
                  17, 50], "#a9deda")
    icon.polygon([18, 38, 28, 24, 42, 15, 50, 11, 50, 20, 43, 29, 36, 34, 27, 42], "#e4f5d8", None)
    icon.line([12, 55, 23, 46, 34, 34, 47, 17], "#488e9d", 2)
    icon.line([29, 40, 42, 34], "#70b5bb", 1.5)
    icon.line([34, 34, 33, 24], "#70b5bb", 1.5)
    icon.star(51, 44, 8, 3, GOLD, 4, None)


def build_atlas(retro=False):
    art = [
        mushroom, lambda icon: mushroom(icon, True), slipstream, grip, peel,
        lambda icon: puck(icon, "#4ab587", "#a4e5a7", "#286d66"),
        lambda icon: puck(icon, "#dd6266", "#f6a18c", "#9c455b"),
        lambda icon: puck(icon, "#4d88d5", "#96d8ec", "#344d88", True),
        bomb, rocket, ink, lightning, super_star, fire, boomerang, plant, horn, eight, coin, ghost, feather,
    ]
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
    panel_grain().save(destination / "retro-panel-grain.png", optimize=True)
