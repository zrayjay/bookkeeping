"""Generate the bookkeeping brand assets from one master geometry."""

from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets", "icons")

INDIGO = (60, 79, 214, 255)
PURPLE = (138, 126, 224, 255)
ORANGE = (227, 154, 85, 255)
LIGHT_BLUE = (126, 182, 246, 255)
WHITE = (255, 255, 255, 255)
DARK = (18, 20, 26, 255)
ICON_BG = (245, 247, 255, 255)
HEX = {
    "indigo": "#3C4FD6",
    "purple": "#8A7EE0",
    "orange": "#E39A55",
    "light_blue": "#7EB6F6",
}

# Master geometry on a 1024 canvas.
CX = CY = 512.0
OUTER_R = 340.0
OUTER_W = 112.0
OUTER_START = 338.0
OUTER_SWEEP = 252.0
INNER_R = 186.0
INNER_W = 66.0
INNER_START = 128.0
INNER_SWEEP = 96.0
BAR = (328.0, 488.0, 696.0, 536.0)
BAR_RADIUS = 24.0
ACCENT_START = 262.0
ACCENT_SWEEP = 40.0


def stamp_arc(draw, cx, cy, radius, width, start_deg, sweep_deg, color):
    steps = max(int(abs(sweep_deg) * 5), 36)
    r = width / 2.0
    for i in range(steps + 1):
        angle = math.radians(start_deg + sweep_deg * i / steps)
        x = cx + radius * math.cos(angle)
        y = cy + radius * math.sin(angle)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def draw_logo(size: int, mono=None) -> Image.Image:
    scale = size / 1024.0
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    indigo = mono or INDIGO
    purple = mono or PURPLE
    orange = mono or ORANGE

    def s(value: float) -> float:
        return value * scale

    cx = cy = s(CX)
    stamp_arc(draw, cx, cy, s(OUTER_R), s(OUTER_W), OUTER_START, OUTER_SWEEP, indigo)
    stamp_arc(draw, cx, cy, s(INNER_R), s(INNER_W), INNER_START, INNER_SWEEP, purple)
    draw.rounded_rectangle(
        (s(BAR[0]), s(BAR[1]), s(BAR[2]), s(BAR[3])),
        radius=s(BAR_RADIUS),
        fill=indigo,
    )
    stamp_arc(draw, cx, cy, s(OUTER_R), s(OUTER_W), ACCENT_START, ACCENT_SWEEP, orange)
    return img


def polar(cx, cy, radius, deg):
    angle = math.radians(deg)
    return cx + radius * math.cos(angle), cy + radius * math.sin(angle)


def svg_arc(cx, cy, radius, start_deg, sweep_deg) -> str:
    x1, y1 = polar(cx, cy, radius, start_deg)
    x2, y2 = polar(cx, cy, radius, start_deg + sweep_deg)
    large = 1 if abs(sweep_deg) > 180 else 0
    sweep = 1 if sweep_deg >= 0 else 0
    return f"M {x1:.2f} {y1:.2f} A {radius:.2f} {radius:.2f} 0 {large} {sweep} {x2:.2f} {y2:.2f}"


def write_svg(path: str, mono: str | None = None) -> None:
    indigo = mono or HEX["indigo"]
    purple = mono or HEX["purple"]
    orange = mono or HEX["orange"]
    svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" fill="none">
  <path d="{svg_arc(CX, CY, OUTER_R, OUTER_START, OUTER_SWEEP)}" stroke="{indigo}" stroke-width="{OUTER_W:.0f}" stroke-linecap="round"/>
  <path d="{svg_arc(CX, CY, INNER_R, INNER_START, INNER_SWEEP)}" stroke="{purple}" stroke-width="{INNER_W:.0f}" stroke-linecap="round"/>
  <rect x="{BAR[0]:.0f}" y="{BAR[1]:.0f}" width="{BAR[2] - BAR[0]:.0f}" height="{BAR[3] - BAR[1]:.0f}" rx="{BAR_RADIUS:.0f}" fill="{indigo}"/>
  <path d="{svg_arc(CX, CY, OUTER_R, ACCENT_START, ACCENT_SWEEP)}" stroke="{orange}" stroke-width="{OUTER_W:.0f}" stroke-linecap="round"/>
</svg>
'''
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(svg)


def fit_logo(logo: Image.Image, canvas_size: int, coverage: float) -> Image.Image:
    target = int(canvas_size * coverage)
    return logo.resize((target, target), Image.Resampling.LANCZOS)


def paste_center(canvas: Image.Image, logo: Image.Image) -> None:
    x = (canvas.width - logo.width) // 2
    y = (canvas.height - logo.height) // 2
    canvas.alpha_composite(logo, (x, y))


def app_icon(size: int, background=ICON_BG, coverage=0.82) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), background)
    paste_center(canvas, fit_logo(draw_logo(1024), size, coverage))
    return canvas


def save_png(img: Image.Image, path: str, rgb=False) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out = img.convert("RGB") if rgb else img
    out.save(path, format="PNG")


def font(size: int):
    for candidate in (
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arial.ttf",
    ):
        if os.path.exists(candidate):
            return ImageFont.truetype(candidate, size)
    return ImageFont.load_default()


def presentation() -> Image.Image:
    board = Image.new("RGB", (1600, 1100), (247, 248, 252))
    draw = ImageDraw.Draw(board)
    title = font(36)
    label = font(20)
    small = font(16)
    draw.text((64, 40), "Brand system", fill=(16, 24, 40), font=title)

    # 1. Light
    light = Image.new("RGBA", (420, 420), WHITE)
    paste_center(light, fit_logo(draw_logo(1024), 420, 0.72))
    board.paste(light.convert("RGB"), (64, 120))
    draw.text((64, 552), "Primary logo on white", fill=(71, 84, 103), font=label)

    # 2. Dark
    dark = Image.new("RGBA", (420, 420), DARK)
    paste_center(dark, fit_logo(draw_logo(1024), 420, 0.72))
    board.paste(dark.convert("RGB"), (520, 120))
    draw.text((520, 552), "Logo on dark", fill=(71, 84, 103), font=label)

    # 3. App icon
    icon = app_icon(420, coverage=0.66)
    board.paste(icon.convert("RGB"), (976, 120))
    draw.text((976, 552), "App icon preview", fill=(71, 84, 103), font=label)

    # 4. Small sizes
    draw.text((64, 620), "Small sizes", fill=(16, 24, 40), font=label)
    x = 64
    for size in (32, 48, 72, 96):
        tile = Image.new("RGBA", (112, 112), WHITE)
        mark = draw_logo(size)
        paste_center(tile, mark)
        board.paste(tile.convert("RGB"), (x, 660))
        draw.text((x, 780), f"{size}px", fill=(71, 84, 103), font=small)
        x += 132

    # 5. Colors
    draw.text((640, 620), "Brand colors", fill=(16, 24, 40), font=label)
    swatches = [
        ("Indigo", INDIGO),
        ("Soft purple", PURPLE),
        ("Warm orange", ORANGE),
        ("Light blue", LIGHT_BLUE),
    ]
    x = 640
    for name, color in swatches:
        draw.rounded_rectangle((x, 660, x + 140, 760), radius=18, fill=color[:3])
        draw.text((x, 772), name, fill=(71, 84, 103), font=small)
        x += 160

    # 6. Monochrome
    draw.text((64, 840), "Monochrome", fill=(16, 24, 40), font=label)
    mono_light = Image.new("RGBA", (180, 180), WHITE)
    paste_center(mono_light, fit_logo(draw_logo(1024, mono=INDIGO), 180, 0.74))
    board.paste(mono_light.convert("RGB"), (64, 880))
    mono_dark = Image.new("RGBA", (180, 180), DARK)
    paste_center(mono_dark, fit_logo(draw_logo(1024, mono=WHITE), 180, 0.74))
    board.paste(mono_dark.convert("RGB"), (264, 880))
    return board


def main() -> None:
    master = os.path.join(OUT, "master")
    os.makedirs(master, exist_ok=True)
    write_svg(os.path.join(master, "logo.svg"))
    write_svg(os.path.join(master, "logo-monochrome.svg"), mono=HEX["indigo"])

    logo_1024 = draw_logo(1024)
    save_png(logo_1024, os.path.join(master, "logo.png"))
    save_png(draw_logo(2048), os.path.join(master, "logo-2048.png"))

    save_png(app_icon(1024), os.path.join(OUT, "ios", "app-icon-1024.png"), rgb=True)

    foreground = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    paste_center(foreground, fit_logo(logo_1024, 432, 0.66))
    save_png(foreground, os.path.join(OUT, "android", "foreground.png"))
    save_png(
        foreground,
        os.path.join(ROOT, "android", "app", "src", "main", "res", "drawable", "ic_launcher_foreground.png"),
    )
    save_png(Image.new("RGBA", (432, 432), ICON_BG), os.path.join(OUT, "android", "background.png"), rgb=True)
    save_png(app_icon(512), os.path.join(OUT, "android", "play-store-icon-512.png"), rgb=True)

    sizes = [1024, 512, 432, 192, 180, 152, 120, 96, 72, 48, 32]
    for size in sizes:
        save_png(app_icon(size), os.path.join(OUT, "sizes", f"icon-{size}.png"), rgb=True)

    light = Image.new("RGBA", (1024, 1024), WHITE)
    paste_center(light, fit_logo(logo_1024, 1024, 0.72))
    save_png(light, os.path.join(OUT, "brand", "logo-light.png"), rgb=True)

    dark = Image.new("RGBA", (1024, 1024), DARK)
    paste_center(dark, fit_logo(logo_1024, 1024, 0.72))
    save_png(dark, os.path.join(OUT, "brand", "logo-dark.png"), rgb=True)

    save_png(draw_logo(1024, mono=INDIGO), os.path.join(OUT, "brand", "logo-monochrome.png"))
    save_png(presentation(), os.path.join(OUT, "brand", "presentation.png"), rgb=True)

    # Android launcher fallbacks from the same app icon.
    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for folder, size in android_sizes.items():
        save_png(app_icon(size), os.path.join(res, folder, "ic_launcher.png"), rgb=True)

    print("generated", OUT)


if __name__ == "__main__":
    main()
