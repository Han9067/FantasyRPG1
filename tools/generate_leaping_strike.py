"""Run python3 tools/generate_leaping_strike.py with Pillow to bake the ground cut."""

from math import hypot
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

# Coordinates are native sprite pixels relative to the axe contact point.
# Paths meet at shared junctions. Their brightness falls with distance.
TRACKS = [
    (1.0, [(-7, 0), (-5, 4), (0, 5), (5, 5), (10, 3), (8, 0)]),
    (0.8, [(0, 5), (1, 2), (0, 0)]),
    (0.94, [(-5, 4), (-13, 6), (-16, 5), (-20, 4)]),
    (1.0, [(-13, 6), (-11, 10), (-9, 11), (-5, 13), (-2, 10), (2, 9), (5, 5)]),
    (0.86, [(-11, 10), (-14, 13), (-15, 15)]),
    (0.91, [(-2, 10), (0, 14), (2, 15), (3, 18)]),
    (0.83, [(2, 9), (7, 8), (11, 7), (8, 4)]),
    (1.0, [(11, 7), (15, 11), (20, 12), (24, 14)]),
    (0.81, [(7, 8), (5, 12), (2, 13)]),
    (0.85, [(15, 11), (17, 15)]),
    (0.94, [(16, 0), (18, 1), (20, 6), (25, 7), (28, 9)]),
    (0.73, [(20, 6), (18, 8)]),
    (0.88, [(-13, 6), (-17, 9), (-20, 12)]),
    (0.9, [(-7, 0), (-10, -3), (-6, -6), (-1, -5), (2, -2), (0, 0)]),
    (0.93, [(-10, -3), (-17, -4), (-20, -6), (-23, -6)]),
    (0.76, [(-17, -4), (-16, -8), (-19, -10)]),
    (0.94, [(-6, -6), (-10, -9), (-12, -12), (-16, -13)]),
    (0.88, [(-10, -9), (-4, -11), (-1, -10), (2, -8), (0, -5)]),
    (0.72, [(-4, -11), (-7, -14), (-6, -16)]),
    (1.0, [(2, -2), (9, -3), (12, -6), (10, -9), (2, -8)]),
    (0.83, [(10, -9), (15, -13), (19, -13), (22, -15)]),
    (0.93, [(12, -6), (18, -6), (21, -4), (27, -3)]),
    (0.7, [(18, -6), (19, -10), (15, -13)]),
    (0.89, [(9, -3), (14, 0)]),
    (0.76, [(-1, -5), (1, -8)]),
]

CELL = (104, 56)
ORIGIN = (52, 26)
# The initial spread runs at 60 fps. The open cut holds until 1/3 s
# after impact and the following frames cool at 24 fps.
TIMES = [i / 60 for i in range(8)] + [0.15] + [1 / 3 + i / 24 for i in range(1, 24)]


def ease(value, start, end):
    t = min(1, max(0, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)


def tint(start, end, amount):
    channels = zip(bytes.fromhex(start), bytes.fromhex(end))
    return tuple(round(a + (b - a) * amount) for a, b in channels)


def fractures(scale):
    ox, oy = ORIGIN
    mask = Image.new("L", CELL)
    for brightness, path in TRACKS:
        segment = Image.new("L", CELL)
        points = [(ox + round(x * scale), oy + round(y * scale)) for x, y in path]
        ImageDraw.Draw(segment).line(points, fill=int(255 * brightness))
        mask = ImageChops.lighter(mask, segment)

    for y in range(CELL[1]):
        for x in range(CELL[0]):
            alpha = mask.getpixel((x, y))
            if alpha:
                distance = hypot((x - ox) / 27 / scale, (y - oy) / 18 / scale)
                yield x, y, alpha, distance


def frame(scale, points, t):
    ox, oy = ORIGIN
    slit, rim, soil, veins, peak = (Image.new("L", CELL) for _ in range(5))
    shadow = 1 - ease(t, 0.58, 1.29)
    seam = 1 - ease(t, 0.47, 0.91)
    core = 1 - ease(t, 0.33, 0.60)
    spread = 1 - (1 - min(1, t / 0.142)) ** 3
    radius = (0.20 + 0.80 * spread) * 37 * scale

    for x, y, alpha, distance in points:
        edge = 1 - ease(distance, 1.03 * spread, 1.03 * spread + 0.18)
        value = alpha * edge * (1 - ease(distance, 0.37, 1.22) * 0.37)
        if value < 1:
            continue
        soil.putpixel((x, y), int(value * 0.97))
        soil.putpixel((x, y + 1), int(value * 0.60))
        light = 1 - ease(t + distance * 0.11, 0.455, 0.835)
        veins.putpixel((x, y), int(value * light))

    for dx in range(-int(radius), int(radius) + 1):
        x = ox + dx
        f = abs(dx) / radius
        width = (1 - f) * 1.83 * scale
        for dy in range(-3, 4):
            value = min(1, max(0, width + 0.59 - abs(dy)))
            value *= 1 - 0.74 * ease(f, 0.79, 1)
            if value <= 0.01:
                continue
            slit.putpixel((x, oy + dy), round(value * 255))
            rim.putpixel((x, oy + dy + 1), round(value * 218))
            if dy == 0 and f < 0.95:
                alpha = 233 * (1 - ease(f, 0.50, 0.96)) * (1 - ease(t, 0.70, 1.04))
                soil.putpixel((x, oy), round(alpha))

        peak.putpixel((x, oy), round(255 * (1 - ease(f, 0.49, 0.97))))
        if f < 0.6:
            for dy in (-1, 1):
                peak.putpixel((x, oy + dy), round(255 * (1 - ease(f, 0.045, 0.62))))

    result = Image.new("RGBA", CELL)

    def over(mask, color, power):
        if power > 0:
            layer = Image.new("RGBA", CELL, color)
            layer.putalpha(mask.point(lambda value: round(min(255, value * power))))
            result.alpha_composite(layer)

    over(soil.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.3)), "#343133", 0.48 * shadow)
    over(soil, "#191923", 0.95 * shadow)
    over(veins.filter(ImageFilter.GaussianBlur(1.7)), "#d7c9af", 1.29 * seam)
    over(veins.filter(ImageFilter.GaussianBlur(0.62)), "#fff3cc", 0.80 * seam)
    over(veins, tint("c6b89f", "fffdef", 1 - ease(t, 0.34, 0.70)), 1.13)
    over(rim, "#4c4850", 0.82 * shadow * (1 - ease(t, 0.62, 1.05)))
    over(slit.filter(ImageFilter.GaussianBlur(3.4)), "#e6dbc5", 1.28 * seam)
    over(slit.filter(ImageFilter.GaussianBlur(1.29)), "#fff7d9", 1.20 * seam)
    over(slit, tint("dbd3bf", "fffcee", core), seam * 1.2)
    over(peak, tint("fff6de", "ffffff", core), 1 - ease(t, 0.46, 0.78))
    return result


def main():
    sheet = Image.new("RGBA", (8 * CELL[0], 8 * CELL[1]))
    for bank, scale in enumerate((1.0, 1.2)):
        points = list(fractures(scale))
        for i, t in enumerate(TIMES):
            offset = ((i % 8) * CELL[0], (4 * bank + i // 8) * CELL[1])
            sheet.paste(frame(scale, points, t), offset)
    sheet.save(Path(__file__).resolve().parents[1] / "assets/effects/leaping_strike.png", optimize=True)


if __name__ == "__main__":
    main()
