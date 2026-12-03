"""Bake repeatable PBR tiles for Flintscale from hand-shaped detail and Irval samples."""

from io import BytesIO
from math import hypot, pi, sin
from random import Random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps


SIZE = 1024
ATLAS = "assets/Irval_Dragon_Textured_T_Irval_The_Wyven_Albedo_Grey.png"
RESAMPLE = Image.Resampling.BICUBIC


def levels(image, low, high):
    return image.point([round(low + (high - low) * i / 255) for i in range(256)])


def noise(rng, cells, anisotropy=1):
    grid = Image.frombytes("L", (cells, cells * anisotropy),
                           bytes(rng.randrange(256) for _ in range(cells * cells * anisotropy)))
    tile = Image.new("L", (cells * 3, cells * anisotropy * 3))
    for y in range(3):
        for x in range(3):
            tile.paste(grid, (x * cells, y * cells * anisotropy))
    return tile.resize((SIZE * 3, SIZE * 3), RESAMPLE).crop((SIZE, SIZE, SIZE * 2, SIZE * 2))


def seamless_sample(atlas, bounds):
    # Blend opposite edges of an enlarged crop while retaining the unsymmetrical grain.
    patch = ImageOps.autocontrast(atlas.crop(tuple(x * 4 for x in bounds)).convert("L"), cutoff=2)
    patch = patch.resize((SIZE, SIZE), RESAMPLE)
    ramp = Image.linear_gradient("L").resize((SIZE, SIZE)).rotate(90)
    mask = ramp.point([round(255 * min(1, abs(i / 127.5 - 1) ** 4)) for i in range(256)])
    for axis in range(2):
        offset = (SIZE // 2, 0) if axis == 0 else (0, SIZE // 2)
        patch = Image.composite(ImageChops.offset(patch, *offset), patch, mask if axis == 0 else mask.rotate(90))
    return patch


def wrap_blur(image, radius):
    border = round(radius * 4)
    tile = Image.new("L", (SIZE + 2 * border, SIZE + 2 * border))
    for y in (-SIZE, 0, SIZE):
        for x in (-SIZE, 0, SIZE):
            tile.paste(image, (x + border, y + border))
    return tile.filter(ImageFilter.GaussianBlur(radius)).crop((border, border, border + SIZE, border + SIZE))


def clip_cell(polygon, seed, neighbor):
    normal = (neighbor[0] - seed[0], neighbor[1] - seed[1])
    midpoint = ((neighbor[0] + seed[0]) * 0.5, (neighbor[1] + seed[1]) * 0.5)
    clipped = []
    for a, b in zip(polygon, polygon[1:] + polygon[:1]):
        da = (a[0] - midpoint[0]) * normal[0] + (a[1] - midpoint[1]) * normal[1]
        db = (b[0] - midpoint[0]) * normal[0] + (b[1] - midpoint[1]) * normal[1]
        if da <= 0:
            clipped.append(a)
        if (da <= 0) != (db <= 0):
            t = da / (da - db)
            clipped.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return clipped


def scales(rng):
    columns, rows = 14, 19
    seeds = {(x, y): (rng.uniform(-0.29, 0.29), rng.uniform(-0.4, 0.4))
             for y in range(rows) for x in range(columns)}
    tones = {(x, y): rng.randrange(121, 241) for x, y in seeds}

    def seed(x, y):
        jitter = seeds[x % columns, y % rows]
        return x + 0.5 * (y % rows % 2) + jitter[0], y + jitter[1]

    enamel = Image.new("L", (SIZE, SIZE), 42)
    pigment = Image.new("L", (SIZE, SIZE), 49)
    height_draw, color_draw = ImageDraw.Draw(enamel), ImageDraw.Draw(pigment)
    for y in range(-1, rows + 2):
        for x in range(-2, columns + 2):
            center = seed(x, y)
            cx, cy = center
            polygon = [(cx - 2, cy - 2), (cx + 2, cy - 2), (cx + 2, cy + 2), (cx - 2, cy + 2)]
            for dy in range(-2, 3):
                for dx in range(-2, 3):
                    if dx or dy:
                        polygon = clip_cell(polygon, center, seed(x + dx, y + dy))
            tone = tones[x % columns, y % rows]
            # Recess the seams and stack rounded contours for bevels and raised crowns.
            for step in range(13):
                inset = 0.96 - step * 0.051
                points = [((cx + (px - cx) * inset) * SIZE / columns,
                           (cy + (py - cy) * inset - 0.007 * step) * SIZE / rows) for px, py in polygon]
                height_draw.polygon(points, fill=64 + round((91 + tone * 0.26) * sin(pi * 0.5 * (step + 1) / 13)))
                color_draw.polygon(points, fill=round(0.57 * tone + step * 2.7 + 44))
    return wrap_blur(enamel, 1.35), wrap_blur(pigment, 1.5)


def ridges(rng, horn):
    strands = Image.new("L", (SIZE, SIZE), 135)
    draw = ImageDraw.Draw(strands)
    for _ in range(240 if horn else 125):
        x, y = rng.randrange(SIZE), rng.randrange(SIZE)
        width = rng.randrange(1, 5 if horn else 9)
        length = rng.randint(19, 240) if horn else rng.randint(32, 335)
        bend, angle = rng.uniform(5, 31), rng.uniform(0, 2 * pi)
        path = []
        for i in range(12):
            t = i / 11
            offset = sin(angle + t * 2.2) * bend
            path.append((x + offset + t * length * (0.025 if horn else 0.82), y + length * t))
        for iy in (-SIZE, 0, SIZE):
            for ix in (-SIZE, 0, SIZE):
                shifted = [(a + ix, b + iy) for a, b in path]
                draw.line([(a + width, b) for a, b in shifted], fill=169, width=width * 3, joint="curve")
                draw.line(shifted, fill=rng.randint(55, 110), width=width, joint="curve")
    return wrap_blur(strands, 1.2 if horn else 1.9)


def normal_map(height, strength):
    def gradient(dx, dy):
        return ImageChops.subtract(ImageChops.offset(height, -dx, -dy),
                                   ImageChops.offset(height, dx, dy), strength, 128)

    x = gradient(-1, 0)
    y = gradient(0, -1)
    z = Image.frombytes("L", (SIZE, SIZE), bytes(
        128 + round(127 * max(0.0, 1 - (hypot(a - 128, b - 128) / 127) ** 2) ** 0.5)
        for a, b in zip(x.tobytes(), y.tobytes())))
    return Image.merge("RGB", (x, y, z))


def bake_tiles():
    atlas = Image.open(ATLAS)
    rng = Random(48015)
    skin_height, skin_color = scales(rng)
    detail = seamless_sample(atlas, (238, 946, 324, 977))
    fine = noise(rng, 137)
    clouds = noise(rng, 8)
    skin_height = ImageChops.add(skin_height, levels(detail, 10, 66))
    skin_height = Image.blend(skin_height, fine, 0.18)
    skin_color = Image.blend(skin_color, detail, 0.23)
    skin_color = Image.blend(skin_color, clouds, 0.20)
    wing_grain = seamless_sample(atlas, (361, 756, 500, 870))
    wing_cracks = seamless_sample(atlas, (745, 513, 846, 622))
    wing_height = Image.blend(ridges(rng, False), wing_grain, 0.39)
    wing_height = Image.blend(wing_height, wing_cracks, 0.25)
    wing_color = Image.blend(wing_grain, wing_cracks, 0.29)
    wing_color = Image.blend(wing_color, noise(rng, 12, 3), 0.26)
    horn_lines = ridges(rng, True)
    horn_height = Image.blend(horn_lines, noise(rng, 109, 3), 0.21)
    horn_color = Image.blend(horn_lines, noise(rng, 11, 4), 0.49)

    maps = {}
    for name, height, pigment, dark, light, roughness, strength in (
        ("scales", skin_height, skin_color, (59, 78, 79), (255, 255, 239), (146, 232), 0.41),
        ("membrane", wing_height, wing_color, (88, 63, 55), (251, 231, 214), (152, 231), 0.46),
        ("horn", horn_height, horn_color, (83, 75, 64), (249, 241, 215), (144, 231), 0.36),
    ):
        albedo = ImageOps.colorize(pigment, dark, light)
        occlusion = levels(height, 161 if name == "scales" else 199, 255)
        rough = levels(pigment, *reversed(roughness))
        surface = Image.merge("RGB", (occlusion, rough, Image.new("L", (SIZE, SIZE), 0)))
        maps[name] = tuple(encode(image) for image in (albedo, normal_map(height, strength), surface))
    return maps


def encode(image):
    result = BytesIO()
    image.save(result, format="PNG")
    return result.getvalue()
