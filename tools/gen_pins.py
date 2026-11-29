#!/usr/bin/env python3
"""Draw the map pin textures in Media/Pins (64x64 TGA, 32-bit).

    python tools/gen_pins.py

Pins are dots (circle.tga) and quest marks (quest.tga "!", questEnd.tga "?"): white with a dark outline, so the game
tints the white with the pin's color (SetVertexColor) and the outline stays dark. area.tga is a soft patch for the
"areas" style (many of them run together into a region), glow.tga the soft ring shown on hover.
Needs Pillow. Not shipped with the addon.
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Media", "Pins")
SIZE = 64
SS = 4                       # supersampling
S = SIZE * SS
EDGE = (14, 12, 12, 255)     # outline (#0e0c0c), close to the mockup's dark pin borders
FILL = (255, 255, 255, 255)
LINE = 5 * SS                # outline width


def scaled(points, k, c=S / 2):
    return [(c + (x - c) * k, c + (y - c) * k) for x, y in points]


def polygon_pin(points):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon(points, fill=EDGE)
    # inset: the same polygon, smaller around the middle
    xs = [p[0] for p in points]
    k = (max(xs) - min(xs) - 2 * LINE * 1.3) / (max(xs) - min(xs))
    d.polygon(scaled(points, k), fill=FILL)
    return img


def diamond():
    m, r = S / 2, S * 0.46
    return polygon_pin([(m, m - r), (m + r, m), (m, m + r), (m - r, m)])


def hexagon():
    m, r = S / 2, S * 0.45
    pts = [(m + r * math.cos(math.radians(a)), m + r * 0.9 * math.sin(math.radians(a))) for a in range(0, 360, 60)]
    return polygon_pin(pts)


def circle():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    p = S * 0.06
    d.ellipse([p, p, S - p, S - p], fill=EDGE)
    d.ellipse([p + LINE, p + LINE, S - p - LINE, S - p - LINE], fill=FILL)
    return img


def square():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    p = S * 0.12
    d.rounded_rectangle([p, p, S - p, S - p], radius=S * 0.1, fill=EDGE)
    d.rounded_rectangle([p + LINE, p + LINE, S - p - LINE, S - p - LINE], radius=S * 0.06, fill=FILL)
    return img


def leaf():
    """CSS border-radius: 50% 0 -- the top-left and bottom-right corners are round, the other two square: a circle
    joined with the top-right and bottom-left quarters of the square"""
    def shape(inset):
        m = Image.new("L", (S, S), 0)
        d = ImageDraw.Draw(m)
        p = S * 0.1 + inset
        c = S / 2
        d.ellipse([p, p, S - p, S - p], fill=255)
        d.rectangle([c, p, S - p, c], fill=255)      # top-right quarter
        d.rectangle([p, c, c, S - p], fill=255)      # bottom-left quarter
        return m
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    img.paste(Image.new("RGBA", (S, S), EDGE), (0, 0), shape(0))
    img.paste(Image.new("RGBA", (S, S), FILL), (0, 0), shape(LINE))
    return img


def bang(question=False):
    """quest pins: "!" (starts) and "?" (ends), white with an outline"""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    mask = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask)
    w = S * 0.2
    if not question:
        d.rounded_rectangle([S / 2 - w / 2, S * 0.08, S / 2 + w / 2, S * 0.64], radius=w / 2, fill=255)
        d.ellipse([S / 2 - w / 2, S * 0.72, S / 2 + w / 2, S * 0.72 + w], fill=255)
    else:
        t = S * 0.11
        d.arc([S * 0.26, S * 0.06, S * 0.74, S * 0.5], start=180, end=90, fill=255, width=int(t))
        d.rounded_rectangle([S / 2 - t / 2, S * 0.4, S / 2 + t / 2, S * 0.64], radius=t / 3, fill=255)
        d.ellipse([S / 2 - w / 2, S * 0.72, S / 2 + w / 2, S * 0.72 + w], fill=255)
    edge = mask.filter(ImageFilter.MaxFilter(LINE * 2 + 1 if (LINE * 2 + 1) % 2 else LINE * 2 + 2))
    img.paste(Image.new("RGBA", (S, S), EDGE), (0, 0), edge)
    img.paste(Image.new("RGBA", (S, S), FILL), (0, 0), mask)
    return img


def area():
    """white, opaque in the middle, fading to nothing at the edge"""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    a = Image.new("L", (S, S), 0)
    ImageDraw.Draw(a).ellipse([S * 0.18, S * 0.18, S * 0.82, S * 0.82], fill=235)
    a = a.filter(ImageFilter.GaussianBlur(S * 0.09))
    img.paste(Image.new("RGBA", (S, S), FILL), (0, 0), a)
    return img


def glow():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    a = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(a)
    d.ellipse([S * 0.12, S * 0.12, S * 0.88, S * 0.88], fill=150)
    d.ellipse([S * 0.3, S * 0.3, S * 0.7, S * 0.7], fill=0)
    a = a.filter(ImageFilter.GaussianBlur(S * 0.05))
    img.paste(Image.new("RGBA", (S, S), FILL), (0, 0), a)
    return img


def save(img, name):
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".tga"))


def main():
    os.makedirs(OUT, exist_ok=True)
    save(circle(), "circle")
    save(bang(), "quest")
    save(bang(True), "questEnd")
    save(area(), "area")
    save(glow(), "glow")
    # a preview sheet, tinted, for checking by eye (not shipped)
    colors = {"circle": (226, 86, 74), "area": (226, 86, 74), "quest": (224, 180, 76), "questEnd": (224, 180, 76)}
    sheet = Image.new("RGBA", (SIZE * len(colors) + 8 * (len(colors) + 1), SIZE + 16), (26, 33, 25, 255))
    for i, (name, c) in enumerate(colors.items()):
        im = Image.open(os.path.join(OUT, name + ".tga")).convert("RGBA")
        px = im.load()
        for y in range(SIZE):
            for x in range(SIZE):
                r, g, b, a = px[x, y]
                px[x, y] = (r * c[0] // 255, g * c[1] // 255, b * c[2] // 255, a)
        sheet.alpha_composite(im, (8 + i * (SIZE + 8), 8))
    sheet.save(os.path.join(HERE, "cache", "pins_preview.png"))


if __name__ == "__main__":
    main()
