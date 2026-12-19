"""Builds the NeoRuler app icons from the logo image.

Usage: python tool/make_icons.py <logo image> .   (run from neoruler_app/)

- Finds the dark rounded square on the light background, crops it,
  makes it square and replaces the background with transparency
  (anti-aliased rounded corners).
- Writes assets/logo.png (1024 px), windows/runner/resources/app_icon.ico
  and the Android mipmap ic_launcher.png files.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
PAD = 0.03  # transparent margin around the rounded square


def dark_bbox(img: Image.Image, thr: int = 100):
    g = img.convert("L")
    mask = g.point(lambda v: 255 if v < thr else 0)
    return mask.getbbox(), g


def corner_radius(gray: Image.Image, box) -> float:
    """Estimates the corner radius from where the dark shape starts on the top row."""
    left, top, right, _ = box
    y = top + 1
    for x in range(left, right):
        if gray.getpixel((x, y)) < 100:
            return (x - left) / (right - left)  # as a fraction of the width
    return 0.2


def build(src: Path) -> Image.Image:
    raw = Image.open(src).convert("RGBA")
    # Transparent margins would read as black: flatten onto white first.
    white = Image.new("RGBA", raw.size, (255, 255, 255, 255))
    white.alpha_composite(raw)
    img = white.convert("RGB")
    box, gray = dark_bbox(img)
    r_frac = corner_radius(gray, box)
    shape = img.crop(box)
    side = int(SIZE * (1 - 2 * PAD))
    shape = shape.resize((side, side), Image.LANCZOS)

    # Anti-aliased rounded-square mask (drawn 4x, then scaled down).
    ss = 4
    m = Image.new("L", (side * ss, side * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (0, 0, side * ss - 1, side * ss - 1), radius=r_frac * side * ss, fill=255)
    m = m.resize((side, side), Image.LANCZOS)
    # Shrink the mask by ~1px so no light background fringe survives at the edge.
    shape = shape.convert("RGBA")
    shape.putalpha(m)

    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    off = (SIZE - side) // 2
    out.alpha_composite(shape, (off, off))
    return out


def main():
    src, app = Path(sys.argv[1]), Path(sys.argv[2])
    logo = build(src)

    (app / "assets").mkdir(exist_ok=True)
    logo.save(app / "assets" / "logo.png")

    ico = app / "windows" / "runner" / "resources" / "app_icon.ico"
    logo.save(ico, sizes=[(s, s) for s in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)])

    for folder, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        p = app / "android" / "app" / "src" / "main" / "res" / f"mipmap-{folder}" / "ic_launcher.png"
        logo.resize((px, px), Image.LANCZOS).save(p)

    print("written:", app / "assets" / "logo.png", ico, "+ 5 Android mipmaps")


if __name__ == "__main__":
    main()
