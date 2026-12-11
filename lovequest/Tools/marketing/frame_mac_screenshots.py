#!/usr/bin/env python3
"""Puts real Mac window captures on 1280x800 (an accepted Mac App Store size; the CI Mac's screen is 1024x768, not Retina) App Store canvases with a caption.

Usage: frame_mac_screenshots.py <captures-dir> <output-dir>
Captures come from UITests/MacScreenshotTests.swift (01-onboarding.png ...). Needs Pillow.
"""
import os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1280, 800
K = W / 2880  # layout below was drawn for 2880 wide
CAPTIONS = {
    "01-onboarding": "Already in love, or just getting closer",
    # 02-library is left out: on the CI Mac one library title (Romantic Truth or Dare) renders blurred in captures.
    "03-card": "Warm prompts that spark real talk",
    "04-date-night": "Spin for an offline date idea",
    "05-journey": "Look back on your moments together",
    # 06-premium is captured for checking only: CI has no App Store connection, so prices don't load there.
}
TOP, BOTTOM = (74, 20, 42), (40, 10, 24)
CREAM, GOLD = (250, 240, 232), (226, 196, 140)


def font(size):
    for path in ("/System/Library/Fonts/Supplemental/Georgia Bold.ttf", "/System/Library/Fonts/NewYork.ttf",
                 "/System/Library/Fonts/SFNS.ttf", "/Library/Fonts/Arial.ttf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"):
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def background():
    bg = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3)))
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse([W * 0.2, H * 0.25, W * 0.8, H * 1.1], fill=60)
    glow = glow.filter(ImageFilter.GaussianBlur(220 * K))
    bg.paste(Image.new("RGB", (W, H), (150, 70, 100)), (0, 0), glow)
    return bg


def frame(src, caption, out):
    win = Image.open(src).convert("RGBA")
    bg = background().convert("RGBA")
    d = ImageDraw.Draw(bg)
    f = font(round(112 * K))
    tw = d.textlength(caption, font=f)
    d.text(((W - tw) / 2, 110 * K), caption, font=f, fill=CREAM)
    d.line([(W / 2 - 90 * K, 270 * K), (W / 2 + 90 * K, 270 * K)], fill=GOLD, width=round(6 * K))
    max_w, max_h = W - round(240 * K), H - round(400 * K)
    scale = min(max_w / win.width, max_h / win.height)
    win = win.resize((round(win.width * scale), round(win.height * scale)), Image.LANCZOS)
    radius = round(28 * K)
    mask = Image.new("L", win.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, win.width - 1, win.height - 1], radius, fill=255)
    x, y = (W - win.width) // 2, round(340 * K) + (max_h - win.height) // 2
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x, y + round(30 * K), x + win.width, y + win.height + round(30 * K)], radius, fill=(0, 0, 0, 140))
    bg.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(40 * K)))
    bg.paste(win, (x, y), mask)
    bg.convert("RGB").save(out, "PNG")
    print(f"{os.path.basename(out)}: window {Image.open(src).size} scaled x{scale:.2f}")


def main():
    src_dir, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    found = 0
    for name, caption in CAPTIONS.items():
        src = os.path.join(src_dir, name + ".png")
        if os.path.exists(src):
            frame(src, caption, os.path.join(out_dir, name + ".png"))
            found += 1
        else:
            print(f"missing capture: {name}")
    if found < 3:
        sys.exit("fewer than 3 captures; the App Store needs at least 1, and the set looks broken")


if __name__ == "__main__":
    main()
