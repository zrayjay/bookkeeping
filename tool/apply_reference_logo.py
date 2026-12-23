"""Build brand assets from the user-provided logo image."""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "icons")
SOURCE = os.path.join(ROOT, "assets", "icons", "source", "logo-reference.png")
CROP = (168, 176, 1086, 1094)
ICON_BG = (246, 247, 252, 255)


def load_master_square() -> Image.Image:
    src = Image.open(SOURCE).convert("RGBA")
    icon = src.crop(CROP)
    # Fill the pre-rounded corner leftovers so platform masks can crop cleanly.
    filled = Image.new("RGBA", icon.size, ICON_BG)
    filled.alpha_composite(icon)
    px = filled.load()
    w, h = filled.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 240 or (r < 30 and g < 30 and b < 30):
                # Sample inward toward the icon body.
                sx = min(max(x, 24), w - 25)
                sy = min(max(y, 24), h - 25)
                px[x, y] = filled.getpixel((sx, sy))
    return filled


def resize(img: Image.Image, size: int) -> Image.Image:
    return img.resize((size, size), Image.Resampling.LANCZOS)


def save_png(img: Image.Image, path: str, rgb: bool = False) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out = img.convert("RGB") if rgb else img
    out.save(path, format="PNG")


def write_svg(path: str, image_name: str = "logo.png") -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    svg = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 1024 1024">
  <image width="1024" height="1024" href="{image_name}" xlink:href="{image_name}"/>
</svg>
"""
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(svg)


def monochrome(img: Image.Image) -> Image.Image:
    gray = ImageOps.grayscale(img.convert("RGB"))
    tinted = ImageOps.colorize(gray, black="#1D2A8A", white="#F4F6FF")
    return tinted.convert("RGBA")


def font(size: int):
    for candidate in (r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\arial.ttf"):
        if os.path.exists(candidate):
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def presentation(master: Image.Image) -> Image.Image:
    board = Image.new("RGB", (1600, 1100), (247, 248, 252))
    draw = ImageDraw.Draw(board)
    title = font(36)
    label = font(20)
    small = font(16)
    draw.text((64, 40), "Brand system", fill=(16, 24, 40), font=title)

    light = Image.new("RGB", (420, 420), (255, 255, 255))
    mark = resize(master, 340)
    light.paste(mark.convert("RGB"), (40, 40))
    board.paste(light, (64, 120))
    draw.text((64, 552), "Primary logo on white", fill=(71, 84, 103), font=label)

    dark = Image.new("RGB", (420, 420), (18, 20, 26))
    dark.paste(mark.convert("RGB"), (40, 40))
    board.paste(dark, (520, 120))
    draw.text((520, 552), "Logo on dark", fill=(71, 84, 103), font=label)

    icon = resize(master, 420)
    board.paste(icon.convert("RGB"), (976, 120))
    draw.text((976, 552), "App icon preview", fill=(71, 84, 103), font=label)

    draw.text((64, 620), "Small sizes", fill=(16, 24, 40), font=label)
    x = 64
    for size in (32, 48, 72, 96):
        tile = Image.new("RGB", (112, 112), (255, 255, 255))
        scaled = resize(master, size).convert("RGB")
        tile.paste(scaled, ((112 - size) // 2, (112 - size) // 2))
        board.paste(tile, (x, 660))
        draw.text((x, 780), f"{size}px", fill=(71, 84, 103), font=small)
        x += 132

    draw.text((640, 620), "Brand colors", fill=(16, 24, 40), font=label)
    swatches = [
        ("Indigo", (79, 110, 247)),
        ("Soft purple", (168, 176, 232)),
        ("Warm orange", (245, 176, 66)),
        ("Light blue", (232, 236, 250)),
    ]
    x = 640
    for name, color in swatches:
        draw.rounded_rectangle((x, 660, x + 140, 760), radius=18, fill=color)
        draw.text((x, 772), name, fill=(71, 84, 103), font=small)
        x += 160

    draw.text((64, 840), "Monochrome", fill=(16, 24, 40), font=label)
    mono = resize(monochrome(master), 180).convert("RGB")
    board.paste(mono, (64, 880))
    return board


def main() -> None:
    master = load_master_square()
    master_1024 = resize(master, 1024)
    master_2048 = resize(master, 2048)

    save_png(master_1024, os.path.join(OUT, "master", "logo.png"))
    save_png(master_2048, os.path.join(OUT, "master", "logo-2048.png"))
    write_svg(os.path.join(OUT, "master", "logo.svg"))
    write_svg(os.path.join(OUT, "master", "logo-monochrome.svg"), "logo-monochrome.png")

    save_png(master_1024, os.path.join(OUT, "ios", "app-icon-1024.png"), rgb=True)

    background = Image.new("RGBA", (432, 432), ICON_BG)
    foreground = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    symbol = resize(master, 300)
    foreground.alpha_composite(symbol, ((432 - 300) // 2, (432 - 300) // 2))
    save_png(foreground, os.path.join(OUT, "android", "foreground.png"))
    save_png(background, os.path.join(OUT, "android", "background.png"), rgb=True)
    save_png(resize(master, 512), os.path.join(OUT, "android", "play-store-icon-512.png"), rgb=True)
    save_png(
        foreground,
        os.path.join(ROOT, "android", "app", "src", "main", "res", "drawable", "ic_launcher_foreground.png"),
    )

    for size in (1024, 512, 432, 192, 180, 152, 120, 96, 72, 48, 32):
        save_png(resize(master, size), os.path.join(OUT, "sizes", f"icon-{size}.png"), rgb=True)

    light = Image.new("RGBA", (1024, 1024), (255, 255, 255, 255))
    light.alpha_composite(resize(master, 820), (102, 102))
    save_png(light, os.path.join(OUT, "brand", "logo-light.png"), rgb=True)

    dark = Image.new("RGBA", (1024, 1024), (18, 20, 26, 255))
    dark.alpha_composite(resize(master, 820), (102, 102))
    save_png(dark, os.path.join(OUT, "brand", "logo-dark.png"), rgb=True)

    mono_1024 = resize(monochrome(master), 1024)
    save_png(mono_1024, os.path.join(OUT, "brand", "logo-monochrome.png"))
    save_png(mono_1024, os.path.join(OUT, "master", "logo-monochrome.png"))
    save_png(presentation(master), os.path.join(OUT, "brand", "presentation.png"), rgb=True)

    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for folder, size in android_sizes.items():
        save_png(resize(master, size), os.path.join(res, folder, "ic_launcher.png"), rgb=True)

    print("generated from reference", master.size)


if __name__ == "__main__":
    main()
