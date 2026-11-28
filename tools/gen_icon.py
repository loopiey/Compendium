#!/usr/bin/env python3
"""Draw the addon's icon: a navy tome with gold fittings and a four-point guiding star. No letters, so it reads at
16 px and stays right if the addon is renamed.

    python tools/gen_icon.py

Writes Media/Icon.tga (addon list, 64), Media/Minimap.tga (minimap button, 64), Media/Logo.png (CurseForge, 512,
on a dark tile) and tools/cache/icon_preview.png (every size on dark and light, for checking by eye).
Small sizes use a simpler drawing (no inner frame, no spine bands, a bigger star, a thicker outline).
Needs Pillow. Not shipped with the addon.
"""
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "Media")

INK = (11, 15, 24, 255)          # outline
NAVY_TOP = (42, 79, 134)
NAVY_BOTTOM = (24, 47, 86)
SPINE = (18, 37, 70, 255)
GOLD = (224, 180, 76, 255)       # theme accent #e0b44c
GOLD_HI = (242, 207, 122, 255)   # theme accentHi #f2cf7a
GOLD_DARK = (23, 19, 10, 255)    # theme onAccent #17130a
PAGES = (234, 223, 195, 255)
PAGE_LINE = (196, 182, 146, 255)
TILE = (18, 21, 27, 255)         # theme page #12151b
TILE_EDGE = (42, 48, 58, 255)    # theme border #2a303a


def star(cx, cy, r_out, r_in, rot=0.0, wide=1.0):
    """four points; wide < 1 makes the side points shorter (a compass star)"""
    pts = []
    for i in range(8):
        a = rot + math.pi / 2 - i * math.pi / 4
        r = (r_out if i % 4 == 0 else r_out * wide) if i % 2 == 0 else r_in
        pts.append((cx + r * math.cos(a), cy - r * math.sin(a)))
    return pts


def grow(pts, cx, cy, d):
    """push a polygon's points away from (cx, cy) by d (an outline for a star)"""
    out = []
    for x, y in pts:
        dx, dy = x - cx, y - cy
        l = math.hypot(dx, dy) or 1
        out.append((x + dx / l * d, y + dy / l * d))
    return out


def tome(u, small):
    """the tome on a transparent u x u canvas"""
    img = Image.new("RGBA", (u, u), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ol = u * (0.045 if small else 0.028)                 # outline width
    x0, y0, x1, y1 = u * 0.19, u * 0.11, u * 0.75, u * 0.85
    px, py = u * 0.045, u * 0.045                        # page block peeks out right and below
    rad = u * 0.05
    spine_w = u * 0.10
    cx, cy = (x0 + spine_w + x1) / 2, (y0 + y1) / 2

    # silhouette: cover, pages and clasp in ink, a little bigger: the outline
    d.rounded_rectangle([x0 - ol, y0 - ol, x1 + px + ol, y1 + py + ol], radius=rad + ol, fill=INK)
    clasp = [x1 - u * 0.03, cy - u * 0.075, x1 + px + u * 0.05, cy + u * 0.075]
    d.rounded_rectangle([clasp[0] - ol, clasp[1] - ol, clasp[2] + ol, clasp[3] + ol], radius=u * 0.03 + ol, fill=INK)

    # pages
    d.rounded_rectangle([x0 + px, y0 + py, x1 + px, y1 + py], radius=rad, fill=PAGES)
    if not small:
        for k in range(1, 4):
            o = k * px / 4
            d.line([x1 + o, y0 + py + rad, x1 + o, y1 + py - rad * 0.5], fill=PAGE_LINE, width=max(1, int(u * 0.006)))
            d.line([x0 + px + rad, y1 + o, x1 + px - rad * 0.5, y1 + o], fill=PAGE_LINE, width=max(1, int(u * 0.006)))

    # cover: a vertical navy gradient, masked to the rounded shape
    grad = Image.new("RGBA", (u, u))
    gd = ImageDraw.Draw(grad)
    for y in range(int(y0), int(y1) + 1):
        t = (y - y0) / max(1, (y1 - y0))
        c = tuple(int(NAVY_TOP[i] + (NAVY_BOTTOM[i] - NAVY_TOP[i]) * t) for i in range(3)) + (255,)
        gd.line([0, y, u, y], fill=c)
    mask = Image.new("L", (u, u), 0)
    ImageDraw.Draw(mask).rounded_rectangle([x0, y0, x1, y1], radius=rad, fill=255)
    img.paste(grad, (0, 0), mask)

    # spine
    smask = Image.new("L", (u, u), 0)
    sd = ImageDraw.Draw(smask)
    sd.rounded_rectangle([x0, y0, x1, y1], radius=rad, fill=255)
    sd.rectangle([x0 + spine_w, 0, u, u], fill=0)
    img.paste(Image.new("RGBA", (u, u), SPINE), (0, 0), smask)
    d.line([x0 + spine_w, y0 + ol * 0.2, x0 + spine_w, y1 - ol * 0.2], fill=INK, width=max(1, int(u * 0.012)))
    if not small:
        for yy in (y0 + u * 0.09, y0 + u * 0.12, y1 - u * 0.12, y1 - u * 0.09):
            d.line([x0 + u * 0.015, yy, x0 + spine_w - u * 0.015, yy], fill=GOLD, width=max(1, int(u * 0.012)))
        # inner frame on the cover
        ins = u * 0.05
        d.rounded_rectangle([x0 + spine_w + ins, y0 + ins, x1 - ins, y1 - ins], radius=u * 0.025,
                            outline=GOLD, width=max(1, int(u * 0.014)))

    # clasp
    d.rounded_rectangle(clasp, radius=u * 0.03, fill=GOLD)
    d.rounded_rectangle([clasp[0] + u * 0.02, clasp[1] + u * 0.02, clasp[2] - u * 0.02, clasp[1] + u * 0.045],
                        radius=u * 0.01, fill=GOLD_HI)

    # the star: ink edge, gold body, a lighter top-left half for light
    r_out, r_in = (u * 0.215, u * 0.07) if small else (u * 0.185, u * 0.055)
    s = star(cx, cy, r_out, r_in, wide=0.8 if small else 0.74)
    d.polygon(grow(s, cx, cy, u * (0.03 if small else 0.018)), fill=GOLD_DARK)
    d.polygon(s, fill=GOLD)
    d.polygon([s[6], s[7], s[0], s[1], s[2], (cx, cy)], fill=GOLD_HI)
    if not small:
        sp = star(cx + u * 0.155, cy - u * 0.2, u * 0.05, u * 0.014)
        d.polygon(grow(sp, cx + u * 0.155, cy - u * 0.2, u * 0.01), fill=GOLD_DARK)
        d.polygon(sp, fill=GOLD_HI)
    return img


def render(size, small, scale=4):
    big = tome(size * scale, small)
    return big.resize((size, size), Image.LANCZOS)


def logo(size=512):
    u = size * 2
    img = Image.new("RGBA", (u, u), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, u - 1, u - 1], radius=u * 0.14, fill=TILE_EDGE)
    d.rounded_rectangle([u * 0.008, u * 0.008, u - 1 - u * 0.008, u - 1 - u * 0.008], radius=u * 0.135, fill=TILE)
    # a soft glow behind the book
    glow = Image.new("RGBA", (u, u), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for k in range(40, 0, -1):
        r = u * 0.42 * k / 40
        a = int(40 * (1 - k / 40))
        gd.ellipse([u / 2 - r, u / 2 - r, u / 2 + r, u / 2 + r], fill=(43, 70, 120, a))
    img.alpha_composite(glow)
    t = tome(int(u * 0.86), False)
    img.alpha_composite(t, (int(u * 0.07), int(u * 0.075)))
    return img.resize((size, size), Image.LANCZOS)


def main():
    icon = render(64, small=True)
    icon.save(os.path.join(MEDIA, "Icon.tga"))
    icon.save(os.path.join(MEDIA, "Minimap.tga"))
    logo().save(os.path.join(MEDIA, "Logo.png"))

    # preview: 16, 20, 32 (small drawing), 64, 128 (both), the logo; on the UI's dark and on light grey
    os.makedirs(os.path.join(HERE, "cache"), exist_ok=True)
    tiles = [render(16, True), render(20, True), render(32, True), render(64, True), render(128, False)]
    w = sum(t.width for t in tiles) + 20 * (len(tiles) + 1) + 256 + 20
    sheet = Image.new("RGBA", (w, 2 * (128 + 40)), (18, 21, 27, 255))
    ImageDraw.Draw(sheet).rectangle([0, 168, w, 336], fill=(214, 214, 214, 255))
    for row in range(2):
        x = 20
        for t in tiles:
            sheet.alpha_composite(t, (x, row * 168 + 20 + (128 - t.height) // 2))
            x += t.width + 20
        sheet.alpha_composite(logo(256).resize((128, 128), Image.LANCZOS), (x, row * 168 + 20))
    sheet.save(os.path.join(HERE, "cache", "icon_preview.png"))
    # the same at 4x, nearest neighbour, to see the small ones' pixels
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).crop((0, 0, 600, 504)).save(
        os.path.join(HERE, "cache", "icon_preview_small.png"))
    logo(512).save(os.path.join(HERE, "cache", "logo_preview.png"))


if __name__ == "__main__":
    main()
