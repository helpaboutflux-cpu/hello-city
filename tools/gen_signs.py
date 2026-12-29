#!/usr/bin/env python3
"""Hello City v0.5.0 — build-time Korean building sign textures.

Every sign is a flat, high-contrast PNG (no neon, realistic modern palette) carrying
Korean gothic text baked from Pretendard-Bold (the same OFL font the HUD uses), so the
signs render identically on every Android device without relying on system fonts.
The in-game sign helper (`world_builder.gd::_add_sign`) turns these textures into thin
double-sided panels and drives a soft night-time backlight (emission 0 by day → ~1.1 at night).

Run:  python3 tools/gen_signs.py
Output: assets/textures/signs/<key>.png
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
FONT_BOLD = os.path.join(ROOT, "assets", "fonts", "Pretendard-Bold.otf")
# v0.6.0 — bold display face for all signs & mall banners: Pretendard Black (900) + ExtraBold (800) sub-line
FONT_BLACK = os.path.join(ROOT, "assets", "fonts", "Pretendard-Black.otf")
FONT_XBOLD = os.path.join(ROOT, "assets", "fonts", "Pretendard-ExtraBold.otf")
OUT_DIR = os.path.join(ROOT, "assets", "textures", "signs")
os.makedirs(OUT_DIR, exist_ok=True)


def hexcol(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


# key, main, sub, bg, fg, accent, icon, aspect (w / h)
SIGNS = [
    ("police", "경찰서", "POLICE", "#1E3A5F", "#FFFFFF", "#C9D6E3", "shield", 5.0),
    ("fire", "소방서 119", "FIRE & RESCUE", "#8E1B1B", "#FFFFFF", "#E7B34C", "flame", 5.0),
    ("hospital", "HELLO 병원", "HOSPITAL", "#F3F7F4", "#14532D", "#C62828", "cross", 5.0),
    ("emergency", "응급실", "EMERGENCY", "#B91C1C", "#FFFFFF", "#FFFFFF", "cross", 4.2),
    ("cityhall", "HELLO CITY 시청", "CITY HALL", "#263238", "#F3E7C9", "#D9B45B", "columns", 5.2),
    ("museum", "박물관", "MUSEUM", "#F4EEDD", "#4A3320", "#8A6A3B", "temple", 5.0),
    ("library", "도서관", "LIBRARY", "#174A59", "#FFFFFF", "#BFE3E8", "book", 5.0),
    ("hotel", "호텔", "HOTEL", "#1E2A44", "#F0E4CC", "#D9B45B", "bed", 5.0),
    ("school", "학교", "SCHOOL", "#2F4858", "#FFFFFF", "#F0C24B", "book", 5.0),
    ("cinema", "시네마", "CINEMA", "#2B1D2E", "#F4E3C1", "#D9A441", "ticket", 5.0),
    ("convenience", "편의점", "24H STORE", "#1F6E3A", "#FFFFFF", "#CDE8D3", "basket", 5.0),
    ("cafe", "카페", "CAFE", "#4E342E", "#F5E9DC", "#D7A86E", "cup", 5.0),
    ("mart", "마트", "SUPERMARKET", "#92400E", "#FFF7E6", "#F3C77B", "cart", 5.0),
    ("restaurant", "레스토랑", "RESTAURANT", "#7F1D1D", "#FBEFE3", "#E9C27A", "plate", 5.0),
    ("shop", "상가", "SHOP", "#334155", "#FFFFFF", "#CBD5E1", "bag", 4.5),
    ("apt_gate", "HELLO 아파트", "HELLO APARTMENT", "#124A34", "#F7E9C9", "#D9B45B", "towers", 7.2),
    ("dong101", "101동", "HELLO APT", "#0F4C5C", "#FFFFFF", "#E7C873", "none", 4.2),
    ("dong102", "102동", "HELLO APT", "#0F4C5C", "#FFFFFF", "#E7C873", "none", 4.2),
    ("dong103", "103동", "HELLO APT", "#0F4C5C", "#FFFFFF", "#E7C873", "none", 4.2),
    ("dong104", "104동", "HELLO APT", "#0F4C5C", "#FFFFFF", "#E7C873", "none", 4.2),
    ("community", "커뮤니티 센터", "COMMUNITY CENTER", "#5D4037", "#FBF1E3", "#D7A86E", "house", 5.4),
    # v0.6.0 — Korean street direction signs (thin blue road panels: 시청 → · 병원 → …)
    ("dir_city", "시청 →", "CITY HALL", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    ("dir_hospital", "병원 →", "HOSPITAL", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    ("dir_fire", "소방서 →", "FIRE STATION", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    ("dir_beach", "해변 →", "BEACH · PIER", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    ("dir_apt", "아파트 →", "APARTMENT", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    ("dir_police", "경찰서 →", "POLICE", "#15598F", "#FFFFFF", "#DCEBFA", "none", 3.4),
    # v0.6.0 — HELLO MALL main logo (wide) — visible on the front of the new wide box mall
    ("mall_logo", "HELLO MALL", "SHOPPING · DINING · CINEMA", "#23272E", "#FFFFFF", "#E8B25A", "bag", 5.2),
    # v0.8.0 — interior lobby / exhibition / model-house signs (one per enterable space)
    ("in_hospital", "응급의료센터", "EMERGENCY · RECEPTION", "#F3F7F4", "#14532D", "#C62828", "cross", 4.6),
    ("in_mall", "HELLO MALL 아트리움", "ATRIUM · FOOD COURT", "#23272E", "#FFFFFF", "#E8B25A", "bag", 5.0),
    ("in_museum", "HELLO 뮤지엄 전시홀", "EXHIBITION HALL", "#F4EEDD", "#4A3320", "#8A6A3B", "temple", 5.0),
    ("in_apt", "101동 로비", "APT LOBBY", "#0F4C5C", "#FFFFFF", "#E7C873", "none", 4.2),
    ("in_model", "101동 모델하우스", "MODEL HOUSE · 84㎡", "#124A34", "#F7E9C9", "#D9B45B", "house", 5.0),
    # v1.0.1 — Central Park cafe (PARK CAFE · 파크 카페)
    ("park_cafe", "PARK CAFE", "파크 카페 · 커피 & 베이커리", "#F7EFDC", "#1F4D2E", "#C98A3C", "cup", 5.0),
]

# v0.6.0 — vertical department-store advertising posters on the mall facade (rendered by render_banner)
MALL_BANNERS = [
    ("mall_ad1", ["FASHION", "BEAUTY"], "HELLO MALL", "#1F2937", "#F5F1E8", "#E8B25A"),
    ("mall_ad2", ["FOOD COURT", "CAFE"], "HELLO MALL", "#7A2E1E", "#FFF4E6", "#F0B45A"),
    ("mall_ad3", ["CINEMA", "LOUNGE"], "HELLO MALL", "#1E2340", "#F3EFE0", "#D7B46A"),
    ("mall_ad4", ["HELLO", "GRAND OPEN"], "HELLO MALL · 2026", "#E8B25A", "#1F2329", "#1F2329"),
]


def draw_icon(d, icon, cx, cy, s, fg, accent, bg):
    """Simple flat pictograms in a square of half-size s centred at (cx, cy)."""
    w = max(2, int(s * 0.10))
    if icon == "shield":
        pts = [(cx - s * 0.62, cy - s * 0.78), (cx + s * 0.62, cy - s * 0.78),
               (cx + s * 0.62, cy + s * 0.05), (cx, cy + s * 0.88), (cx - s * 0.62, cy + s * 0.05)]
        d.polygon(pts, fill=fg)
        pts2 = [(cx - s * 0.44, cy - s * 0.58), (cx + s * 0.44, cy - s * 0.58),
                (cx + s * 0.44, cy - s * 0.02), (cx, cy + s * 0.60), (cx - s * 0.44, cy - s * 0.02)]
        d.polygon(pts2, fill=bg)
        d.polygon([(cx, cy - s * 0.44), (cx + s * 0.10, cy - s * 0.12), (cx + s * 0.42, cy - s * 0.12),
                   (cx + s * 0.16, cy + s * 0.08), (cx + s * 0.26, cy + s * 0.40), (cx, cy + s * 0.22),
                   (cx - s * 0.26, cy + s * 0.40), (cx - s * 0.16, cy + s * 0.08), (cx - s * 0.42, cy - s * 0.12),
                   (cx - s * 0.10, cy - s * 0.12)], fill=fg)
    elif icon == "flame":
        pts = [(cx, cy - s * 0.92), (cx + s * 0.34, cy - s * 0.30), (cx + s * 0.60, cy + s * 0.02),
               (cx + s * 0.52, cy + s * 0.56), (cx, cy + s * 0.88), (cx - s * 0.52, cy + s * 0.56),
               (cx - s * 0.60, cy + s * 0.02), (cx - s * 0.26, cy - s * 0.22), (cx - s * 0.16, cy - s * 0.56)]
        d.polygon(pts, fill=fg)
        inner = [(cx, cy - s * 0.10), (cx + s * 0.30, cy + s * 0.36), (cx, cy + s * 0.78), (cx - s * 0.30, cy + s * 0.36)]
        d.polygon(inner, fill=accent)
    elif icon == "cross":
        a = s * 0.24
        b = s * 0.82
        d.rounded_rectangle([cx - a, cy - b, cx + a, cy + b], radius=int(a * 0.28), fill=fg)
        d.rounded_rectangle([cx - b, cy - a, cx + b, cy + a], radius=int(a * 0.28), fill=fg)
    elif icon == "columns":
        d.polygon([(cx - s * 0.88, cy - s * 0.42), (cx, cy - s * 0.95), (cx + s * 0.88, cy - s * 0.42)], fill=accent)
        d.rectangle([cx - s * 0.82, cy - s * 0.40, cx + s * 0.82, cy - s * 0.22], fill=fg)
        for i in range(4):
            x = cx - s * 0.66 + i * s * 0.44
            d.rectangle([x - s * 0.09, cy - s * 0.20, x + s * 0.09, cy + s * 0.56], fill=fg)
        d.rectangle([cx - s * 0.88, cy + s * 0.56, cx + s * 0.88, cy + s * 0.80], fill=fg)
    elif icon == "bag":
        d.rounded_rectangle([cx - s * 0.66, cy - s * 0.26, cx + s * 0.66, cy + s * 0.82], radius=int(s * 0.10), fill=fg)
        d.arc([cx - s * 0.38, cy - s * 0.86, cx + s * 0.38, cy + s * 0.30], 180, 360, fill=fg, width=int(s * 0.14))
        d.rectangle([cx - s * 0.06, cy - s * 0.10, cx + s * 0.06, cy + s * 0.34], fill=bg)
    elif icon == "temple":
        d.polygon([(cx - s * 0.92, cy - s * 0.36), (cx, cy - s * 0.92), (cx + s * 0.92, cy - s * 0.36)], fill=fg)
        d.rectangle([cx - s * 0.86, cy - s * 0.34, cx + s * 0.86, cy - s * 0.16], fill=fg)
        for i in range(3):
            x = cx - s * 0.56 + i * s * 0.56
            d.rectangle([x - s * 0.12, cy - s * 0.12, x + s * 0.12, cy + s * 0.62], fill=accent)
        d.rectangle([cx - s * 0.88, cy + s * 0.62, cx + s * 0.88, cy + s * 0.84], fill=fg)
    elif icon == "book":
        d.polygon([(cx, cy - s * 0.30), (cx - s * 0.88, cy - s * 0.56), (cx - s * 0.88, cy + s * 0.50), (cx, cy + s * 0.76)], fill=fg)
        d.polygon([(cx, cy - s * 0.30), (cx + s * 0.88, cy - s * 0.56), (cx + s * 0.88, cy + s * 0.50), (cx, cy + s * 0.76)], fill=accent)
        d.line([(cx, cy - s * 0.30), (cx, cy + s * 0.76)], fill=bg, width=w)
        for i in range(3):
            y = cy - s * 0.18 + i * s * 0.22
            d.line([(cx - s * 0.70, y), (cx - s * 0.14, y + s * 0.13)], fill=bg, width=max(1, w // 2))
            d.line([(cx + s * 0.14, y + s * 0.13), (cx + s * 0.70, y)], fill=bg, width=max(1, w // 2))
    elif icon == "ticket":
        d.rounded_rectangle([cx - s * 0.92, cy - s * 0.52, cx + s * 0.92, cy + s * 0.52], radius=int(s * 0.16), fill=fg)
        for sx in (-1, 1):
            d.ellipse([cx + sx * s * 0.62 - s * 0.16, cy - s * 0.16, cx + sx * s * 0.62 + s * 0.16, cy + s * 0.16], fill=bg)
        for i in range(3):
            x = cx - s * 0.26 + i * s * 0.26
            d.rectangle([x - s * 0.05, cy - s * 0.26, x + s * 0.05, cy + s * 0.26], fill=bg)
    elif icon == "bed":
        d.rectangle([cx - s * 0.86, cy - s * 0.58, cx - s * 0.68, cy + s * 0.10], fill=fg)
        d.rounded_rectangle([cx - s * 0.68, cy - s * 0.06, cx + s * 0.86, cy + s * 0.22], radius=int(s * 0.10), fill=fg)
        d.rounded_rectangle([cx - s * 0.60, cy - s * 0.38, cx - s * 0.18, cy - s * 0.06], radius=int(s * 0.10), fill=accent)
        d.rectangle([cx - s * 0.86, cy + s * 0.22, cx - s * 0.74, cy + s * 0.60], fill=fg)
        d.rectangle([cx + s * 0.74, cy + s * 0.22, cx + s * 0.86, cy + s * 0.60], fill=fg)
        d.line([(cx - s * 0.68, cy + s * 0.22), (cx + s * 0.86, cy + s * 0.22)], fill=fg, width=w)
    elif icon == "basket":
        d.line([(cx - s * 0.70, cy - s * 0.30), (cx - s * 0.40, cy - s * 0.78), (cx + s * 0.40, cy - s * 0.78), (cx + s * 0.70, cy - s * 0.30)], fill=fg, width=int(s * 0.13))
        d.polygon([(cx - s * 0.86, cy - s * 0.30), (cx + s * 0.86, cy - s * 0.30), (cx + s * 0.66, cy + s * 0.70), (cx - s * 0.66, cy + s * 0.70)], fill=fg)
        for i in range(3):
            x = cx - s * 0.34 + i * s * 0.34
            d.rectangle([x - s * 0.06, cy - s * 0.10, x + s * 0.06, cy + s * 0.48], fill=bg)
    elif icon == "cup":
        d.rounded_rectangle([cx - s * 0.62, cy - s * 0.42, cx + s * 0.40, cy + s * 0.62], radius=int(s * 0.14), fill=fg)
        d.arc([cx + s * 0.20, cy - s * 0.22, cx + s * 0.90, cy + s * 0.40], 270, 90, fill=fg, width=int(s * 0.14))
        d.ellipse([cx - s * 0.72, cy + s * 0.56, cx + s * 0.50, cy + s * 0.78], fill=fg)
        for i in range(2):
            x = cx - s * 0.34 + i * s * 0.36
            d.line([(x, cy - s * 0.86), (x + s * 0.10, cy - s * 0.62)], fill=accent, width=max(2, int(s * 0.09)))
    elif icon == "cart":
        d.line([(cx - s * 0.88, cy - s * 0.62), (cx - s * 0.58, cy - s * 0.62), (cx - s * 0.26, cy + s * 0.34), (cx + s * 0.72, cy + s * 0.34)], fill=fg, width=int(s * 0.13))
        d.line([(cx - s * 0.50, cy - s * 0.32), (cx + s * 0.86, cy - s * 0.32), (cx + s * 0.72, cy + s * 0.16)], fill=fg, width=int(s * 0.13))
        d.ellipse([cx - s * 0.28, cy + s * 0.50, cx + s * 0.04, cy + s * 0.82], fill=fg)
        d.ellipse([cx + s * 0.38, cy + s * 0.50, cx + s * 0.70, cy + s * 0.82], fill=fg)
    elif icon == "plate":
        # chef's hat: three puffs + band (reads clearly at small size)
        d.ellipse([cx - s * 0.86, cy - s * 0.82, cx - s * 0.14, cy - s * 0.04], fill=fg)
        d.ellipse([cx - s * 0.44, cy - s * 0.94, cx + s * 0.44, cy - s * 0.02], fill=fg)
        d.ellipse([cx + s * 0.14, cy - s * 0.82, cx + s * 0.86, cy - s * 0.04], fill=fg)
        d.rectangle([cx - s * 0.60, cy - s * 0.16, cx + s * 0.60, cy + s * 0.10], fill=fg)
        d.rectangle([cx - s * 0.60, cy + s * 0.24, cx + s * 0.60, cy + s * 0.80], fill=fg)
        d.rectangle([cx - s * 0.60, cy + s * 0.14, cx + s * 0.60, cy + s * 0.20], fill=bg)
    elif icon == "towers":
        d.rectangle([cx - s * 0.82, cy - s * 0.82, cx - s * 0.16, cy + s * 0.80], fill=fg)
        d.rectangle([cx + s * 0.06, cy - s * 0.52, cx + s * 0.72, cy + s * 0.80], fill=fg)
        for row in range(5):
            for col in range(2):
                x = cx - s * 0.66 + col * s * 0.30
                y = cy - s * 0.62 + row * s * 0.26
                d.rectangle([x, y, x + s * 0.16, y + s * 0.12], fill=bg)
        for row in range(4):
            for col in range(2):
                x = cx + s * 0.18 + col * s * 0.24
                y = cy - s * 0.34 + row * s * 0.26
                d.rectangle([x, y, x + s * 0.13, y + s * 0.12], fill=bg)
        d.rectangle([cx - s * 0.26, cy + s * 0.42, cx - s * 0.04, cy + s * 0.80], fill=bg)
    elif icon == "house":
        d.polygon([(cx - s * 0.86, cy - s * 0.04), (cx, cy - s * 0.86), (cx + s * 0.86, cy - s * 0.04)], fill=fg)
        d.rectangle([cx - s * 0.64, cy - s * 0.06, cx + s * 0.64, cy + s * 0.78], fill=fg)
        d.rectangle([cx - s * 0.18, cy + s * 0.24, cx + s * 0.18, cy + s * 0.78], fill=bg)
        d.rectangle([cx - s * 0.48, cy + s * 0.10, cx - s * 0.20, cy + s * 0.38], fill=accent)
        d.rectangle([cx + s * 0.20, cy + s * 0.10, cx + s * 0.48, cy + s * 0.38], fill=accent)


def render(sign):
    key, main, sub, bg, fg, accent, icon, aspect = sign
    W = 768
    H = int(round(W / aspect))
    bgc, fgc, acc = hexcol(bg), hexcol(fg), hexcol(accent)
    img = Image.new("RGB", (W, H), bgc)
    d = ImageDraw.Draw(img)
    # subtle top/bottom accent band + inset border
    band = max(3, H // 26)
    d.rectangle([0, 0, W, band], fill=acc)
    d.rectangle([0, H - band, W, H], fill=acc)
    d.rectangle([band * 2, band * 2, W - band * 2 - 1, H - band * 2 - 1], outline=acc, width=max(2, band // 2))

    icon_w = 0
    if icon != "none":
        icon_size = H * 0.27
        cx = H * 0.54
        draw_icon(d, icon, cx, H * 0.5, icon_size, fgc, acc, bgc)
        icon_w = int(H * 0.96)

    # fit main text into available width — v0.6.0: Pretendard Black, larger and bolder
    pad = band * 2
    avail_w = W - pad * 2 - icon_w
    size = int(H * 0.70)
    while size > 12:
        font = ImageFont.truetype(FONT_BLACK, size)
        bb = d.textbbox((0, 0), main, font=font)
        if bb[2] - bb[0] <= avail_w:
            break
        size -= 2
    font_main = ImageFont.truetype(FONT_BLACK, size)
    bb = d.textbbox((0, 0), main, font=font_main)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    tx = pad + icon_w + (avail_w - tw) * 0.5 - bb[0]
    ty = (H - th) * 0.5 - bb[1] - (H * 0.05 if sub else 0)
    d.text((tx, ty), main, font=font_main, fill=fgc)

    if sub:
        ssh = max(12, int(H * 0.125))
        font_sub = ImageFont.truetype(FONT_XBOLD, ssh)
        sbb = d.textbbox((0, 0), sub, font=font_sub)
        sw = sbb[2] - sbb[0]
        sx = pad + icon_w + (avail_w - sw) * 0.5 - sbb[0]
        sy = ty + th + bb[1] + H * 0.05
        d.text((sx, sy), sub, font=font_sub, fill=acc)
    img.save(os.path.join(OUT_DIR, key + ".png"), optimize=True)
    return key, W, H


def render_banner(key, lines, foot, bg, fg, accent):
    """v0.6.0 vertical mall poster: 512 x 896, bold display headline stack + footer brand line."""
    W, H = 512, 896
    bgc, fgc, acc = hexcol(bg), hexcol(fg), hexcol(accent)
    img = Image.new("RGB", (W, H), bgc)
    d = ImageDraw.Draw(img)
    # frame
    d.rectangle([0, 0, W, 20], fill=acc)
    d.rectangle([0, H - 20, W, H], fill=acc)
    d.rectangle([22, 42, W - 22, H - 42], outline=acc, width=4)
    # decorative top circle badge
    d.ellipse([W // 2 - 46, 78, W // 2 + 46, 170], outline=acc, width=6)
    d.rectangle([W // 2 - 22, 108, W // 2 + 22, 140], fill=acc)
    y = 210
    sizes = [116, 96, 78]
    for i, line in enumerate(lines):
        size = sizes[min(i, len(sizes) - 1)]
        while size > 20:
            f = ImageFont.truetype(FONT_BLACK if i == 0 else FONT_XBOLD, size)
            bb = d.textbbox((0, 0), line, font=f)
            if bb[2] - bb[0] <= W - 90:
                break
            size -= 2
        f = ImageFont.truetype(FONT_BLACK if i == 0 else FONT_XBOLD, size)
        bb = d.textbbox((0, 0), line, font=f)
        x = (W - (bb[2] - bb[0])) * 0.5 - bb[0]
        col = fgc if i == 0 else acc
        d.text((x, y - bb[1]), line, font=f, fill=col)
        y += (bb[3] - bb[1]) + int(size * 0.30) + 18
    # divider + footer
    d.rectangle([W * 0.25, H - 150, W * 0.75, H - 144], fill=acc)
    ff = ImageFont.truetype(FONT_XBOLD, 30)
    fb = d.textbbox((0, 0), foot, font=ff)
    d.text(((W - (fb[2] - fb[0])) * 0.5 - fb[0], H - 122 - fb[1]), foot, font=ff, fill=fgc)
    img.save(os.path.join(OUT_DIR, key + ".png"), optimize=True)
    return key, W, H


if __name__ == "__main__":
    for s in SIGNS:
        k, w, h = render(s)
        print(f"sign {k:12s} {w}x{h}")
    for b in MALL_BANNERS:
        k, w, h = render_banner(*b)
        print(f"banner {k:11s} {w}x{h}")
    print("total", len(SIGNS) + len(MALL_BANNERS), "->", OUT_DIR)
