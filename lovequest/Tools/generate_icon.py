#!/usr/bin/env python3
"""Draws the Hinova LoveQuest app icon (original artwork) and writes the asset catalog.

Design: a champagne-gold heart drawn as one continuous line on a burgundy field,
with a four-point "guiding star" inside it (the quest), and a soft warm glow.

Outputs
- LoveQuest/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png (single-size
  catalog entry; Xcode 14+ derives every device size from it)
- Marketing/icon/: the 1024 master, every legacy iPhone/iPad size, and a rounded
  preview for decks and web pages
- AccentColor and LaunchBackground color sets

Usage: python3 Tools/generate_icon.py   (needs Pillow)
"""
import json, math, pathlib
from PIL import Image, ImageDraw, ImageFilter, ImageChops

ROOT = pathlib.Path(__file__).resolve().parent.parent
XC = ROOT / "LoveQuest" / "Resources" / "Assets.xcassets"
MARKETING = ROOT / "Marketing" / "icon"

burgundy = (0x58, 0x1C, 0x35)
deep = (0x2E, 0x0D, 0x1C)
midnight = (0x25, 0x15, 0x2E)
rose = (0xE8, 0x8D, 0xA5)
gold = (0xD4, 0xAF, 0x77)
gold_light = (0xF1, 0xDB, 0xB0)
cream = (0xFF, 0xF5, 0xF0)

SS = 4            # supersampling factor
S = 1024 * SS


def heart(cx, cy, scale, n=1440):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * scale, cy - y * scale))
    return pts


def star(cx, cy, r, waist=0.22, rot=0.0):
    pts = []
    for i in range(8):
        a = rot + i * math.pi / 4 - math.pi / 2
        rr = r if i % 2 == 0 else r * waist
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def draw_icon():
    # Background: radial burgundy, lighter just above centre, deep at the corners.
    small = 256
    bg = Image.new("RGB", (small, small))
    px = bg.load()
    cx, cy = small * 0.5, small * 0.42
    maxd = math.hypot(small * 0.62, small * 0.62)
    for y in range(small):
        for x in range(small):
            t = min(1.0, math.hypot(x - cx, y - cy) / maxd)
            t = t ** 1.15
            px[x, y] = tuple(int(burgundy[i] + (deep[i] - burgundy[i]) * t) for i in range(3))
    img = bg.resize((S, S), Image.BICUBIC).convert("RGBA")

    hc = (S / 2, S / 2 + 30 * SS)
    hs = 23.5 * SS
    line_w = 46 * SS

    # Warm glow behind the heart.
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).polygon(heart(*hc, hs * 0.95), fill=rose + (95,))
    glow = glow.filter(ImageFilter.GaussianBlur(70 * SS))
    img = Image.alpha_composite(img, glow)

    # Gold heart outline with a vertical light-to-gold gradient.
    mask = Image.new("L", (S, S), 0)
    pts = heart(*hc, hs)
    md = ImageDraw.Draw(mask)
    r = line_w / 2
    for (x, y) in pts:  # stamp round dabs along the path for a smooth, even stroke
        md.ellipse([x - r, y - r, x + r, y + r], fill=255)
    grad = Image.new("RGBA", (S, S))
    gpx = Image.new("RGB", (1, 256))
    for y in range(256):
        t = y / 255
        gpx.putpixel((0, y), tuple(int(gold_light[i] + (gold[i] - gold_light[i]) * min(1, t * 1.4)) for i in range(3)))
    grad = gpx.resize((S, S), Image.BICUBIC).convert("RGBA")
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(14 * SS)).point(lambda v: v * 0.45))
    img = Image.alpha_composite(img, ImageChops.offset(shadow, 0, 10 * SS))
    img.paste(grad, (0, 0), mask)

    # Guiding star inside the heart, with a small companion sparkle.
    d = ImageDraw.Draw(img)
    sc = (S / 2, S / 2 + 62 * SS)
    star_glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(star_glow).ellipse([sc[0] - 150 * SS, sc[1] - 150 * SS, sc[0] + 150 * SS, sc[1] + 150 * SS],
                                      fill=gold_light + (70,))
    img = Image.alpha_composite(img, star_glow.filter(ImageFilter.GaussianBlur(50 * SS)))
    d = ImageDraw.Draw(img)
    d.polygon(star(*sc, 128 * SS, waist=0.20), fill=cream)
    d.polygon(star(*sc, 60 * SS, waist=0.30, rot=math.pi / 4), fill=cream)
    d.polygon(star(S * 0.66, S * 0.37, 32 * SS, waist=0.25), fill=gold_light)

    return img.convert("RGB").resize((1024, 1024), Image.LANCZOS)


def rounded_preview(icon, size=512):
    im = icon.resize((size, size), Image.LANCZOS).convert("RGBA")
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 4 * 0.2237), fill=255)
    im.putalpha(m.resize((size, size), Image.LANCZOS))
    return im


def colorset(name, light, dark):
    d = XC / f"{name}.colorset"
    d.mkdir(parents=True, exist_ok=True)
    def comp(c): return {"color": {"color-space": "srgb", "components": {"red": f"0x{c[0]:02X}", "green": f"0x{c[1]:02X}", "blue": f"0x{c[2]:02X}", "alpha": "1.000"}}}
    json.dump({"colors": [{"idiom": "universal", **comp(light)},
                          {"appearances": [{"appearance": "luminosity", "value": "dark"}], "idiom": "universal", **comp(dark)}],
               "info": {"author": "xcode", "version": 1}}, open(d / "Contents.json", "w"), indent=2)


if __name__ == "__main__":
    icon = draw_icon()

    icon_dir = XC / "AppIcon.appiconset"
    icon_dir.mkdir(parents=True, exist_ok=True)
    icon.save(icon_dir / "AppIcon-1024.png", optimize=True)
    json.dump({"images": [{"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
               "info": {"author": "xcode", "version": 1}}, open(icon_dir / "Contents.json", "w"), indent=2)

    # Every pixel size Apple has used for iPhone and iPad icons, for anyone who needs
    # a legacy (multi-size) catalog, a website, or marketing material.
    sizes = {
        "AppStore-1024.png": 1024,
        "iPhone-60@3x.png": 180, "iPhone-60@2x.png": 120,
        "iPad-83.5@2x.png": 167, "iPad-76@2x.png": 152, "iPad-76@1x.png": 76,
        "Spotlight-40@3x.png": 120, "Spotlight-40@2x.png": 80, "Spotlight-40@1x.png": 40,
        "Settings-29@3x.png": 87, "Settings-29@2x.png": 58, "Settings-29@1x.png": 29,
        "Notification-20@3x.png": 60, "Notification-20@2x.png": 40, "Notification-20@1x.png": 20,
    }
    MARKETING.mkdir(parents=True, exist_ok=True)
    for name, px in sizes.items():
        icon.resize((px, px), Image.LANCZOS).save(MARKETING / name, optimize=True)
    rounded_preview(icon).save(MARKETING / "icon-rounded-preview-512.png", optimize=True)

    colorset("AccentColor", burgundy, rose)
    colorset("LaunchBackground", cream, midnight)
    json.dump({"info": {"author": "xcode", "version": 1}}, open(XC / "Contents.json", "w"), indent=2)
    print("icon, marketing sizes and colors written")
