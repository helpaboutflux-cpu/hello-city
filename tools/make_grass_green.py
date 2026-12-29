#!/usr/bin/env python3
"""Hello City v0.7.0 — fresh emerald grass recolour (real-device feedback 6058: "잔디를 초록색으로").

The CC0 Poly Haven `leafy_grass` albedo (originally baked dry savanna grass, mean sRGB 151/131/89 —
yellow-brown) is hue-shifted to a vivid spring-green turf while keeping every blade's luminance detail.
Source: _dl/ph/leafy_grass_diff_1k.jpg (Poly Haven CC0) -> assets/textures/grass-albedo.jpg

Usage: python3 tools/make_grass_green.py
"""
import colorsys
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_CANDIDATES = [
    os.path.join(ROOT, "_dl", "ph", "leafy_grass_diff_1k.jpg"),
    os.path.join(ROOT, "assets", "textures", "grass-albedo-dry-source.jpg"),
]
DST = os.path.join(ROOT, "assets", "textures", "grass-albedo.jpg")


def rgb_to_hsv(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mx = a.max(-1)
    mn = a.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    mask = d > 1e-6
    rm = mask & (mx == r)
    gm = mask & (mx == g) & ~rm
    bm = mask & (mx == b) & ~rm & ~gm
    h[rm] = ((g - b)[rm] / d[rm]) % 6.0
    h[gm] = ((b - r)[gm] / d[gm]) + 2.0
    h[bm] = ((r - g)[bm] / d[bm]) + 4.0
    h /= 6.0
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0.0)
    return h, s, mx


def hsv_to_rgb(h, s, v):
    i = np.floor(h * 6.0)
    f = h * 6.0 - i
    p = v * (1.0 - s)
    q = v * (1.0 - f * s)
    t = v * (1.0 - (1.0 - f) * s)
    i = i.astype(np.int32) % 6
    r = np.choose(i, [v, q, p, p, t, v])
    g = np.choose(i, [t, v, v, q, p, p])
    b = np.choose(i, [p, p, t, v, v, q])
    return np.stack([r, g, b], axis=-1)


def main():
    src = None
    for c in SRC_CANDIDATES:
        if os.path.exists(c):
            src = c
            break
    if src is None:
        raise SystemExit("dry grass source image not found")
    # always start from the original dry Poly Haven texture if we have it
    img = np.asarray(Image.open(src).convert("RGB")).astype(np.float32) / 255.0
    h, s, v = rgb_to_hsv(img)
    # dry grass hue sits around 0.09-0.14 (yellow-orange). Map into fresh turf green 0.26-0.34:
    # keep some natural variation (sunnier yellow-green highlights, deeper green shadows)
    h2 = np.clip(0.300 + (h - 0.115) * 0.42, 0.245, 0.355)
    # slightly cool/emerald-leaning shadows
    h2 = np.where(v < 0.38, np.clip(h2 + 0.015, 0.24, 0.36), h2)
    s2 = np.clip(s * 0.95 + 0.30, 0.0, 0.86)
    v2 = np.clip(v * 1.02 + 0.035, 0.0, 1.0)
    out = hsv_to_rgb(h2, s2, v2)
    out8 = (np.clip(out, 0, 1) * 255.0 + 0.5).astype(np.uint8)
    Image.fromarray(out8).save(DST, quality=92, subsampling=0)
    mean = out8.reshape(-1, 3).mean(0)
    print(f"wrote {DST} from {os.path.basename(src)}  mean sRGB = ({mean[0]:.0f}, {mean[1]:.0f}, {mean[2]:.0f})")


if __name__ == "__main__":
    main()
