from __future__ import annotations

import math
from collections import deque
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
PREVIEW = ROOT / "build" / "icon_preview"
BACKUP = ROOT / "build" / "icon_backup"


def sat_val(r: int, g: int, b: int) -> tuple[float, int]:
    mx = max(r, g, b)
    mn = min(r, g, b)
    sat = 0.0 if mx == 0 else (mx - mn) / mx
    return sat, mx


def neighbors(x: int, y: int):
    yield x - 1, y
    yield x + 1, y
    yield x, y - 1
    yield x, y + 1


def connected_components(mask: list[list[bool]], min_size: int = 12):
    h = len(mask)
    w = len(mask[0])
    seen = [[False] * w for _ in range(h)]
    comps: list[list[tuple[int, int]]] = []
    for y in range(h):
        for x in range(w):
            if seen[y][x] or not mask[y][x]:
                continue
            q = deque([(x, y)])
            seen[y][x] = True
            pts: list[tuple[int, int]] = []
            while q:
                cx, cy = q.popleft()
                pts.append((cx, cy))
                for nx, ny in neighbors(cx, cy):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and mask[ny][nx]:
                        seen[ny][nx] = True
                        q.append((nx, ny))
            if len(pts) >= min_size:
                comps.append(pts)
    comps.sort(key=len, reverse=True)
    return comps


def fill_holes(mask: list[list[bool]]) -> list[list[bool]]:
    h = len(mask)
    w = len(mask[0])
    outside = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if not mask[y][x] and not outside[y][x]:
                outside[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if not mask[y][x] and not outside[y][x]:
                outside[y][x] = True
                q.append((x, y))
    while q:
        x, y = q.popleft()
        for nx, ny in neighbors(x, y):
            if 0 <= nx < w and 0 <= ny < h and not outside[ny][nx] and not mask[ny][nx]:
                outside[ny][nx] = True
                q.append((nx, ny))
    filled = [row[:] for row in mask]
    for y in range(h):
        for x in range(w):
            if not mask[y][x] and not outside[y][x]:
                filled[y][x] = True
    return filled


def erode(mask: list[list[bool]], radius: int) -> list[list[bool]]:
    if radius <= 0:
        return [row[:] for row in mask]
    inv = [[not cell for cell in row] for row in mask]
    grown = dilate(inv, radius)
    return [[not cell for cell in row] for row in grown]


def dilate(mask: list[list[bool]], radius: int) -> list[list[bool]]:
    if radius <= 0:
        return [row[:] for row in mask]
    h = len(mask)
    w = len(mask[0])
    out = [[False] * w for _ in range(h)]
    r2 = radius * radius
    offsets = [
        (dx, dy)
        for dy in range(-radius, radius + 1)
        for dx in range(-radius, radius + 1)
        if dx * dx + dy * dy <= r2
    ]
    for y in range(h):
        for x in range(w):
            if not mask[y][x]:
                continue
            for dx, dy in offsets:
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    out[ny][nx] = True
    return out


def paint(mask: list[list[bool]], pts: list[tuple[int, int]]):
    for x, y in pts:
        mask[y][x] = True


def bbox_of(pts: list[tuple[int, int]]):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def is_orange(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return r >= 180 and 90 <= g <= 210 and b <= 160 and sat >= 0.28 and r > b + 50 and val >= 140


def is_accent(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return sat >= 0.26 and b >= 180 and r <= 190 and b > r + 30 and val >= 140


def is_mono_accent(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return sat >= 0.16 and 120 <= val <= 230 and b > r + 20 and r <= 190


def is_ai_face(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return (
        b >= 210
        and r <= 210
        and sat >= 0.22
        and b > r + 24
        and b > g + 16
        and g <= 220
        and val >= 180
    )


def is_logo_wallet(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return b >= 170 and r <= 175 and sat >= 0.24 and b > r + 40 and val >= 90


def is_mono_wallet(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return val <= 210 and sat >= 0.16 and b >= r and b >= g - 4 and val >= 80


def is_badge_white(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    mn = min(r, g, b)
    return val >= 228 and mn >= 222 and sat <= 0.12


def is_pale_plate(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    mn = min(r, g, b)
    return val >= 175 and sat <= 0.24 and mn < 222


def is_cyan_glow(r, g, b) -> bool:
    sat, val = sat_val(r, g, b)
    return g >= 215 and b >= 220 and g > r + 22 and abs(g - b) <= 24 and sat <= 0.30


def fit_badge_circle(im: Image.Image, bar_pts: list[tuple[int, int]]) -> tuple[float, float, float]:
    px = im.load()
    w, h = im.size
    cx = sum(p[0] for p in bar_pts) / len(bar_pts)
    cy = sum(p[1] for p in bar_pts) / len(bar_pts)
    edge_pts: list[tuple[float, float]] = []
    for i in range(72):
        ang = (2 * math.pi * i) / 72
        dx, dy = math.cos(ang), math.sin(ang)
        last_inside = None
        for step in range(4, int(min(w, h) * 0.28)):
            x = int(round(cx + dx * step))
            y = int(round(cy + dy * step))
            if not (0 <= x < w and 0 <= y < h):
                break
            r, g, b, _ = px[x, y]
            inside = is_badge_white(r, g, b) or is_accent(r, g, b) or is_mono_accent(r, g, b)
            if inside:
                last_inside = (cx + dx * step, cy + dy * step)
            elif last_inside is not None:
                edge_pts.append(last_inside)
                break
    if len(edge_pts) < 16:
        minx, miny, maxx, maxy = bbox_of(bar_pts)
        radius = max(maxx - minx, maxy - miny) * 1.55
        return cx, cy, radius
    # Recenter using edge extents, then take median radius.
    xs = [p[0] for p in edge_pts]
    ys = [p[1] for p in edge_pts]
    cx = (min(xs) + max(xs)) / 2
    cy = (min(ys) + max(ys)) / 2
    radii = sorted(math.hypot(x - cx, y - cy) for x, y in edge_pts)
    radius = radii[len(radii) // 2] + 1.0
    return cx, cy, radius


def disk_mask(w: int, h: int, cx: float, cy: float, radius: float) -> list[list[bool]]:
    mask = [[False] * w for _ in range(h)]
    r2 = radius * radius
    minx = max(0, int(cx - radius - 2))
    maxx = min(w - 1, int(cx + radius + 2))
    miny = max(0, int(cy - radius - 2))
    maxy = min(h - 1, int(cy + radius + 2))
    for y in range(miny, maxy + 1):
        for x in range(minx, maxx + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r2:
                mask[y][x] = True
    return mask


def classify_mask(im: Image.Image, pred) -> list[list[bool]]:
    w, h = im.size
    px = im.load()
    mask = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a >= 16 and pred(r, g, b):
                mask[y][x] = True
    return mask


def extract_mark(src: Path, dest: Path, kind: str, pad_ratio: float = 0.08) -> Image.Image:
    im = Image.open(src).convert("RGBA")
    w, h = im.size
    px = im.load()

    if kind == "ai":
        body_pred = is_ai_face
    elif kind == "mono":
        body_pred = is_mono_wallet
    else:
        body_pred = is_logo_wallet

    body = classify_mask(im, body_pred)
    body_comps = connected_components(body, min_size=80)
    if not body_comps:
        raise RuntimeError(f"no body found in {src}")
    body_mask = [[False] * w for _ in range(h)]
    min_body = max(400, int(w * h * 0.004))
    kept_bodies = [body_comps[0]]
    for pts in body_comps[1:]:
        if len(pts) < min_body:
            continue
        minx, miny, maxx, maxy = bbox_of(pts)
        cy = (miny + maxy) / 2
        # Keep detached upper pieces such as a handle; ignore the pale pedestal.
        if cy < h * 0.55:
            kept_bodies.append(pts)
    for pts in kept_bodies:
        paint(body_mask, pts)
    core_body = fill_holes([row[:] for row in body_mask])
    body_mask = fill_holes(dilate(body_mask, 2))
    solid_body = [row[:] for row in body_mask]

    orange = classify_mask(im, is_orange)
    for pts in connected_components(orange, min_size=20):
        paint(body_mask, pts)

    accent_pred = is_mono_accent if kind == "mono" else is_accent
    accent = classify_mask(im, accent_pred)
    accent_comps = connected_components(accent, min_size=18)
    bar_pts: list[tuple[int, int]] = []
    body_box = bbox_of([pt for pts in kept_bodies for pt in pts])
    max_accent = int(w * h * 0.02)
    for pts in accent_comps:
        if len(pts) > max_accent:
            continue
        minx, miny, maxx, maxy = bbox_of(pts)
        cx = (minx + maxx) / 2
        cy = (miny + maxy) / 2
        # Sparkles sit above the body; badge bars sit on the lower-right badge.
        if cy < body_box[1] + (body_box[3] - body_box[1]) * 0.35 and cx > (body_box[0] + body_box[2]) / 2:
            paint(body_mask, pts)
        elif cy > body_box[1] + (body_box[3] - body_box[1]) * 0.45 and cx > (body_box[0] + body_box[2]) / 2:
            bar_pts.extend(pts)
        elif kind == "ai" and cy > h * 0.55:
            bar_pts.extend(pts)

    if kind == "mono":
        bookmark = classify_mask(
            im,
            lambda r, g, b: sat_val(r, g, b)[0] >= 0.10 and sat_val(r, g, b)[1] <= 236 and b >= r,
        )
        for pts in connected_components(bookmark, min_size=30):
            minx, miny, maxx, maxy = bbox_of(pts)
            cy = (miny + maxy) / 2
            cx = (minx + maxx) / 2
            if cy < body_box[1] + 40 and body_box[0] < cx < body_box[2]:
                paint(body_mask, pts)

    if len(bar_pts) < 20:
        raise RuntimeError(f"badge bars not found in {src}: {len(bar_pts)}")
    cx, cy, radius = fit_badge_circle(im, bar_pts)
    bar_box = bbox_of(bar_pts)
    span = max(bar_box[2] - bar_box[0], bar_box[3] - bar_box[1])
    radius = max(radius, span * 0.88)
    badge = disk_mask(w, h, cx, cy, radius)
    badge_core = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if not badge[y][x]:
                continue
            r, g, b, _ = px[x, y]
            if is_badge_white(r, g, b) or accent_pred(r, g, b) or is_accent(r, g, b):
                badge_core[y][x] = True
    badge_keep = dilate(badge_core, 1)
    for y in range(h):
        for x in range(w):
            if badge[y][x] and badge_keep[y][x]:
                body_mask[y][x] = True

    # Drop plate, glow, badge shadow, and leftover pedestal pixels.
    cleaned = [row[:] for row in body_mask]
    for y in range(h):
        for x in range(w):
            if not cleaned[y][x]:
                continue
            r, g, b, _ = px[x, y]
            sat, val = sat_val(r, g, b)
            in_badge = badge[y][x] and badge_keep[y][x]
            if in_badge:
                if val < 200 and sat < 0.30 and not accent_pred(r, g, b) and not is_badge_white(r, g, b):
                    cleaned[y][x] = False
                continue
            if core_body[y][x]:
                if kind == "ai" and is_cyan_glow(r, g, b):
                    cleaned[y][x] = False
                continue
            pale_leftover = sat <= 0.28 and min(r, g, b) < 215 and val >= 160
            if is_cyan_glow(r, g, b) or ((is_pale_plate(r, g, b) or pale_leftover) and not is_orange(r, g, b) and not body_pred(r, g, b)):
                cleaned[y][x] = False
    if kind == "logo":
        col_bottoms = []
        badge_left = int(cx - radius)
        for x in range(max(0, badge_left)):
            last = None
            for y in range(h):
                r, g, b, _ = px[x, y]
                sat, val = sat_val(r, g, b)
                if is_logo_wallet(r, g, b) and r <= 150 and sat >= 0.35:
                    last = y
            if last is not None:
                col_bottoms.append(last)
        strong_bottom = sorted(col_bottoms)[len(col_bottoms) // 2] if col_bottoms else 0
        for y in range(strong_bottom, h):
            for x in range(w):
                if not cleaned[y][x]:
                    continue
                if badge[y][x] and badge_keep[y][x]:
                    continue
                r, g, b, _ = px[x, y]
                sat, val = sat_val(r, g, b)
                if not (is_logo_wallet(r, g, b) and r <= 140 and sat >= 0.42):
                    cleaned[y][x] = False
    for y in range(h):
        for x in range(w):
            if not cleaned[y][x]:
                continue
            if core_body[y][x] or (badge[y][x] and badge_keep[y][x]):
                continue
            r, g, b, _ = px[x, y]
            sat, val = sat_val(r, g, b)
            if sat <= 0.30 and min(r, g, b) < 220 and not is_orange(r, g, b) and not accent_pred(r, g, b):
                cleaned[y][x] = False
    body_mask = cleaned

    # Keep a 1px anti-aliased fringe from the original artwork.
    fringe = dilate(body_mask, 1)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if body_mask[y][x]:
                opx[x, y] = (r, g, b, 255)
            elif fringe[y][x] and not is_pale_plate(r, g, b) and not is_cyan_glow(r, g, b):
                sat, val = sat_val(r, g, b)
                pale_leftover = sat <= 0.28 and min(r, g, b) < 215 and val >= 160
                if pale_leftover and not core_body[y][x] and not (badge[y][x] and badge_keep[y][x]):
                    continue
                if sat >= 0.16 or is_orange(r, g, b) or accent_pred(r, g, b) or is_badge_white(r, g, b):
                    opx[x, y] = (r, g, b, 170)

    alpha = out.getchannel("A").filter(ImageFilter.GaussianBlur(radius=0.6))
    out.putalpha(alpha)

    # Drop detached crumbs such as leftover pedestal or badge-shadow fragments.
    alpha_mask = [[out.getpixel((x, y))[3] > 24 for x in range(out.size[0])] for y in range(out.size[1])]
    crumbs = connected_components(alpha_mask, min_size=1)
    if crumbs:
        keep = set()
        main = crumbs[0]
        keep.update(main)
        min_keep = max(40, int(out.size[0] * out.size[1] * 0.0015))
        for pts in crumbs[1:]:
            if len(pts) >= min_keep:
                keep.update(pts)
        opx = out.load()
        for y in range(out.size[1]):
            for x in range(out.size[0]):
                if (x, y) not in keep:
                    opx[x, y] = (0, 0, 0, 0)

    bbox = out.getbbox()
    if bbox is None:
        raise RuntimeError(f"empty result for {src}")
    if kind == "logo":
        opx = out.load()
        left, top, right, bottom = bbox
        width = right - left
        height = bottom - top
        for y in range(top, bottom):
            for x in range(left, right):
                r, g, b, a = opx[x, y]
                if a < 16:
                    continue
                sat, val = sat_val(r, g, b)
                pale = sat <= 0.32 and min(r, g, b) < 220 and not is_badge_white(r, g, b)
                if not pale:
                    continue
                near_bottom = y >= top + int(height * 0.93)
                near_right = x >= left + int(width * 0.90)
                if near_bottom or near_right:
                    opx[x, y] = (0, 0, 0, 0)
        bbox = out.getbbox()
        if bbox is None:
            raise RuntimeError(f"empty result for {src}")
    # Keep the original square canvas so the mark stays in its original
    # position and proportions. Tight-cropping then re-padding made the
    # wallet look shorter and wider after later resizes.
    dest.parent.mkdir(parents=True, exist_ok=True)
    out.save(dest)
    print(f"wrote {dest} {out.size} badge=({cx:.1f},{cy:.1f},r={radius:.1f})")
    return out


def to_monochrome(im: Image.Image) -> Image.Image:
    src = im.convert("RGBA")
    out = Image.new("RGBA", src.size, (0, 0, 0, 0))
    spx = src.load()
    opx = out.load()
    w, h = src.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = spx[x, y]
            if a == 0:
                continue
            gray = int(0.30 * r + 0.50 * g + 0.20 * b)
            # Keep a cool gray-blue so the mark still reads as the brand wallet.
            opx[x, y] = (
                min(255, int(gray * 0.78 + 28)),
                min(255, int(gray * 0.82 + 32)),
                min(255, int(gray * 0.92 + 48)),
                a,
            )
    return out


def resize(im: Image.Image, size: int) -> Image.Image:
    src = im.convert("RGBA")
    if src.size[0] == src.size[1]:
        return src.resize((size, size), Image.Resampling.LANCZOS)
    scale = size / max(src.size)
    fitted = src.resize(
        (max(1, round(src.size[0] * scale)), max(1, round(src.size[1] * scale))),
        Image.Resampling.LANCZOS,
    )
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(
        fitted,
        ((size - fitted.size[0]) // 2, (size - fitted.size[1]) // 2),
        fitted,
    )
    return canvas


def save_resized(im: Image.Image, path: Path, size: int):
    path.parent.mkdir(parents=True, exist_ok=True)
    resize(im, size).save(path)
    print(f"wrote {path} {size}")


def composite_on_canvas(im: Image.Image, size: int, color=(243, 246, 251, 255), scale=0.78) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), color)
    mark = resize(im, max(1, int(size * scale)))
    canvas.paste(mark, ((size - mark.size[0]) // 2, (size - mark.size[1]) // 2), mark)
    return canvas.convert("RGB")


def padded_foreground(im: Image.Image, size: int, scale: float = 0.72) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mark = resize(im, max(1, int(size * scale)))
    canvas.paste(mark, ((size - mark.size[0]) // 2, (size - mark.size[1]) // 2), mark)
    return canvas


def backup(path: Path):
    if not path.exists():
        return
    target = BACKUP / path.relative_to(ROOT)
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        target.write_bytes(path.read_bytes())


def apply_assets(assistant: Image.Image, logo: Image.Image, mono: Image.Image):
    targets = [
        ROOT / "assets/icons/ai/assistant.png",
        ROOT / "assets/icons/master/logo.png",
        ROOT / "assets/icons/master/logo-2048.png",
        ROOT / "assets/icons/master/logo-monochrome.png",
        ROOT / "assets/icons/brand/logo-light.png",
        ROOT / "assets/icons/brand/logo-dark.png",
        ROOT / "assets/icons/brand/logo-monochrome.png",
        ROOT / "assets/icons/android/foreground.png",
        ROOT / "assets/icons/android/background.png",
        ROOT / "assets/icons/android/play-store-icon-512.png",
        ROOT / "assets/icons/ios/app-icon-1024.png",
        ROOT / "android/app/src/main/res/drawable-nodpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable-mdpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable-hdpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable-xhdpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable-xxhdpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable-xxxhdpi/splash_logo.png",
        ROOT / "android/app/src/main/res/drawable/ic_launcher_foreground.png",
    ]
    for size in (32, 48, 72, 96, 120, 152, 180, 192, 432, 512, 1024):
        targets.append(ROOT / f"assets/icons/sizes/icon-{size}.png")
    for folder in ("mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi"):
        targets.append(ROOT / f"android/app/src/main/res/{folder}/ic_launcher.png")
    for path in targets:
        backup(path)

    assistant.save(ROOT / "assets/icons/ai/assistant.png")
    logo.save(ROOT / "assets/icons/master/logo.png")
    logo.resize((2048, 2048), Image.Resampling.LANCZOS).save(ROOT / "assets/icons/master/logo-2048.png")
    mono.save(ROOT / "assets/icons/master/logo-monochrome.png")
    logo.save(ROOT / "assets/icons/brand/logo-light.png")
    logo.save(ROOT / "assets/icons/brand/logo-dark.png")
    mono.save(ROOT / "assets/icons/brand/logo-monochrome.png")

    for size in (32, 48, 72, 96, 120, 152, 180, 192, 432, 512, 1024):
        save_resized(logo, ROOT / f"assets/icons/sizes/icon-{size}.png", size)

    # Adaptive icon safe zone is the inner 66/108. Keep the mark inside it
    # so circular launcher masks do not clip or squash the wallet.
    padded_foreground(logo, 432, scale=0.58).save(ROOT / "assets/icons/android/foreground.png")
    Image.new("RGB", (432, 432), (243, 246, 251)).save(ROOT / "assets/icons/android/background.png")
    composite_on_canvas(logo, 512, scale=0.72).save(ROOT / "assets/icons/android/play-store-icon-512.png")
    composite_on_canvas(logo, 1024, scale=0.72).save(ROOT / "assets/icons/ios/app-icon-1024.png")

    # Android 12 splash masks the icon to a circle and draws it at 288dp.
    # Export density buckets from the 2048 master so the mark is downscaled.
    splash_sizes = {
        "drawable-mdpi": 288,
        "drawable-hdpi": 432,
        "drawable-xhdpi": 576,
        "drawable-xxhdpi": 864,
        "drawable-xxxhdpi": 1152,
        "drawable-nodpi": 1152,
    }
    splash_src = logo.resize((2048, 2048), Image.Resampling.LANCZOS)
    for folder, size in splash_sizes.items():
        path = ROOT / f"android/app/src/main/res/{folder}/splash_logo.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        padded_foreground(splash_src, size, scale=0.56).save(path)
        print(f"wrote splash {folder} {size}")
    padded_foreground(logo, 432, scale=0.58).save(
        ROOT / "android/app/src/main/res/drawable/ic_launcher_foreground.png"
    )

    mipmaps = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    foregrounds = {
        "mipmap-mdpi": 108,
        "mipmap-hdpi": 162,
        "mipmap-xhdpi": 216,
        "mipmap-xxhdpi": 324,
        "mipmap-xxxhdpi": 432,
    }
    for folder, size in mipmaps.items():
        composite_on_canvas(logo, size, scale=0.72).save(ROOT / f"android/app/src/main/res/{folder}/ic_launcher.png")
        print(f"wrote launcher {folder}")
    for folder, size in foregrounds.items():
        path = ROOT / f"android/app/src/main/res/{folder}/ic_launcher_foreground.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        padded_foreground(logo, size, scale=0.58).save(path)
        print(f"wrote foreground {folder}")


def main():
    import sys

    PREVIEW.mkdir(parents=True, exist_ok=True)
    assistant = extract_mark(ROOT / "assets/icons/ai/assistant.png", PREVIEW / "assistant.png", "ai", 0.06)
    logo = extract_mark(ROOT / "assets/icons/master/logo.png", PREVIEW / "logo.png", "logo", 0.08)
    mono = to_monochrome(logo)
    mono.save(PREVIEW / "logo-monochrome.png")
    print(f"wrote {PREVIEW / 'logo-monochrome.png'} {mono.size}")

    # Composite previews on canvas and dark so transparency is easy to judge.
    for name, im in (("assistant", assistant), ("logo", logo), ("mono", mono)):
        composite_on_canvas(im, 512, (243, 246, 251, 255), 0.86).save(PREVIEW / f"{name}-on-canvas.png")
        composite_on_canvas(im, 512, (16, 24, 40, 255), 0.86).save(PREVIEW / f"{name}-on-dark.png")

    if "--apply" in sys.argv:
        apply_assets(assistant, logo, mono)


if __name__ == "__main__":
    main()
