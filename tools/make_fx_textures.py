#!/usr/bin/env python3
"""Hello City v0.7.0 — small procedural FX textures (100 % original, no external assets):
  * assets/textures/blob_shadow.png   — soft radial contact-shadow decal (RGBA, white with radial alpha)
  * assets/textures/glass_crack.png   — spider-web cracked-glass chart for broken vehicle windows

Usage: python3 tools/make_fx_textures.py
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "assets", "textures")


def blob_shadow(size: int = 128) -> None:
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    cx = cy = (size - 1) * 0.5
    r = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / (size * 0.5)
    # smooth falloff: solid core to ~0.45, soft feather to the edge
    a = np.clip(1.0 - r, 0.0, 1.0)
    a = a * a * (3.0 - 2.0 * a)          # smoothstep
    a = np.power(a, 1.35)
    alpha = (np.clip(a, 0.0, 1.0) * 255.0).astype(np.uint8)
    rgba = np.zeros((size, size, 4), dtype=np.uint8)
    rgba[..., :3] = 255                    # white RGB, tinted in material albedo_color
    rgba[..., 3] = alpha
    Image.fromarray(rgba, "RGBA").save(os.path.join(TEX, "blob_shadow.png"))
    print("blob_shadow.png")


def glass_crack(size: int = 256) -> None:
    rng = random.Random(7007)
    # pale shattered-glass base with dark spider-web fracture lines + bright fracture edges
    base = Image.new("RGBA", (size, size), (198, 214, 222, 242))
    d = ImageDraw.Draw(base)
    # subtle fracture facets (triangular shards, slightly different grey-blue tones)
    cx = cy = size * 0.5
    n_rays = 13
    pts = []
    for i in range(n_rays):
        ang = (i / n_rays) * math.tau + rng.uniform(-0.12, 0.12)
        rad = size * rng.uniform(0.42, 0.62) * (1.0 if i % 2 == 0 else 0.78)
        pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
    for i in range(n_rays):
        p0 = (cx, cy)
        p1 = pts[i]
        p2 = pts[(i + 1) % n_rays]
        tone = rng.randint(176, 228)
        d.polygon([p0, p1, p2], fill=(tone, tone + 10, tone + 18, 244))
    # concentric ring fractures
    for frac in (0.22, 0.40, 0.58):
        poly = []
        for i in range(n_rays):
            ang = (i / n_rays) * math.tau
            rr = size * frac * rng.uniform(0.86, 1.12)
            poly.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr))
        d.polygon(poly, outline=(96, 118, 130, 255))
    img = base.filter(ImageFilter.GaussianBlur(0.6))
    d2 = ImageDraw.Draw(img)
    # radial cracks from the impact centre
    for i in range(n_rays):
        px, py = cx + rng.uniform(-6, 6), cy + rng.uniform(-6, 6)
        for step in range(5):
            ex = px + (pts[i][0] - px) * 0.3 + rng.uniform(-9, 9)
            ey = py + (pts[i][1] - py) * 0.3 + rng.uniform(-9, 9)
            d2.line([(px, py), (ex, ey)], fill=(70, 88, 100, 255), width=2)
            d2.line([(px + 1, py + 1), (ex + 1, ey + 1)], fill=(236, 244, 248, 230), width=1)
            px, py = ex, ey
            if not (0 <= px < size and 0 <= py < size):
                break
    # ring cracks
    for frac in (0.18, 0.34, 0.5):
        prev = None
        for i in range(n_rays * 2 + 1):
            ang = (i / n_rays) * math.pi + rng.uniform(-0.08, 0.08)
            rr = size * frac * rng.uniform(0.85, 1.15)
            pt = (cx + math.cos(ang) * rr, cy + math.sin(ang) * rr)
            if prev is not None:
                d2.line([prev, pt], fill=(84, 102, 114, 255), width=2)
                d2.line([(prev[0] + 1, prev[1]), (pt[0] + 1, pt[1])], fill=(240, 248, 252, 220), width=1)
            prev = pt
    img.save(os.path.join(TEX, "glass_crack.png"))
    print("glass_crack.png")


if __name__ == "__main__":
    blob_shadow()
    glass_crack()
