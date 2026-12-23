from PIL import Image, ImageDraw
import math
import os

INDIGO = (60, 79, 214, 255)
PURPLE = (138, 126, 224, 255)
ORANGE = (227, 154, 85, 255)


def stamp_arc(draw, cx, cy, radius, width, start_deg, sweep_deg, color):
    steps = max(int(abs(sweep_deg) * 4), 32)
    r = width / 2.0
    for i in range(steps + 1):
        a = math.radians(start_deg + sweep_deg * i / steps)
        x = cx + radius * math.cos(a)
        y = cy + radius * math.sin(a)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def draw_logo(size=1024, mono=None):
    scale = size / 1024.0
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    indigo = mono or INDIGO
    purple = mono or PURPLE
    orange = mono or ORANGE

    def S(v):
        return v * scale

    cx = cy = S(512)
    # Outer financial cycle, open at the top-right for growth.
    stamp_arc(d, cx, cy, S(286), S(100), 312, 292, indigo)
    # Rising insight curve, not a closed letterform.
    stamp_arc(d, cx, cy, S(158), S(58), 118, 118, purple)
    # Ledger balance bar.
    d.rounded_rectangle((S(356), S(492), S(668), S(532)), radius=S(20), fill=indigo)
    # Warm accent continuing the cycle through the opening.
    stamp_arc(d, cx, cy, S(286), S(100), 292, 28, orange)
    return img


def save_preview(img, name, bg):
    canvas = Image.new("RGBA", img.size, bg)
    canvas.alpha_composite(img)
    path = os.path.join(os.environ["TEMP"], name)
    canvas.save(path)
    print(path)


if __name__ == "__main__":
    logo = draw_logo()
    save_preview(logo, "logo_final_white.png", (255, 255, 255, 255))
    save_preview(logo, "logo_final_dark.png", (18, 20, 26, 255))
    save_preview(draw_logo(32), "logo_final_32.png", (255, 255, 255, 255))
    save_preview(draw_logo(48), "logo_final_48.png", (255, 255, 255, 255))
