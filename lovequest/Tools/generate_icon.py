#!/usr/bin/env python3
"""Draws the placeholder LoveQuest app icon (original artwork) and writes the asset catalog JSON.
Replace with a designer-made icon before release if desired.
Usage: python3 Tools/generate_icon.py
"""
import json, math, pathlib
from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
XC = ROOT / "LoveQuest" / "Resources" / "Assets.xcassets"
S = 1024

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

burgundy, midnight, rose, gold, cream = (0x58, 0x1C, 0x35), (0x25, 0x15, 0x2E), (0xE8, 0x8D, 0xA5), (0xD4, 0xAF, 0x77), (0xFF, 0xF5, 0xF0)
img = Image.new("RGB", (S, S))
px = img.load()
for y in range(S):
    for x in range(S):
        px[x, y] = lerp(burgundy, midnight, (x + y) / (2 * S))

def heart(cx, cy, scale):
    pts = []
    for i in range(720):
        t = 2 * math.pi * i / 720
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * scale, cy - y * scale))
    return pts

glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).polygon(heart(S / 2, S / 2 + 20, 24), fill=rose + (150,))
glow = glow.filter(ImageFilter.GaussianBlur(40))
img.paste(glow, (0, 0), glow)
d = ImageDraw.Draw(img)
d.polygon(heart(S / 2, S / 2 + 20, 22), fill=rose)
d.line(heart(S / 2, S / 2 + 20, 22) + [heart(S / 2, S / 2 + 20, 22)[0]], fill=gold, width=14)
# small sparkle
cx, cy, r = S * 0.70, S * 0.30, 46
d.polygon([(cx, cy - r), (cx + r * 0.25, cy - r * 0.25), (cx + r, cy), (cx + r * 0.25, cy + r * 0.25),
           (cx, cy + r), (cx - r * 0.25, cy + r * 0.25), (cx - r, cy), (cx - r * 0.25, cy - r * 0.25)], fill=cream)

icon_dir = XC / "AppIcon.appiconset"
icon_dir.mkdir(parents=True, exist_ok=True)
img.save(icon_dir / "AppIcon-1024.png")
json.dump({"images": [{"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
           "info": {"author": "xcode", "version": 1}}, open(icon_dir / "Contents.json", "w"), indent=2)

def colorset(name, light, dark):
    d = XC / f"{name}.colorset"
    d.mkdir(parents=True, exist_ok=True)
    def comp(c): return {"color": {"color-space": "srgb", "components": {"red": f"0x{c[0]:02X}", "green": f"0x{c[1]:02X}", "blue": f"0x{c[2]:02X}", "alpha": "1.000"}}}
    json.dump({"colors": [{"idiom": "universal", **comp(light)},
                          {"appearances": [{"appearance": "luminosity", "value": "dark"}], "idiom": "universal", **comp(dark)}],
               "info": {"author": "xcode", "version": 1}}, open(d / "Contents.json", "w"), indent=2)

colorset("AccentColor", burgundy, rose)
colorset("LaunchBackground", cream, midnight)
json.dump({"info": {"author": "xcode", "version": 1}}, open(XC / "Contents.json", "w"), indent=2)
print("icon and colors written")
