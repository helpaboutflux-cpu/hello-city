#!/usr/bin/env python3
"""Hello City v0.8.0 — day sky colour pass (real-device 6068).

The user asked to remove the deep navy zenith from the day sky and keep only a bright, clean
sky-blue ("하늘에 진한 남색은 빼줘 그냥 하늘색으로만").  The Poly Haven kloofendal_48d_partly_cloudy
HDRI has a realistic but very dark navy zenith (linear ~0.065/0.10/0.235), which after ACES +
contrast/saturation lands on the phone as near-black cobalt blue.

This offline tool re-colours ONLY the clear-sky pixels of `assets/textures/hdri/sky_day.hdr` to a
bright light sky-blue gradient (zenith #8FD0FF-ish -> horizon pale blue), keeps every cloud pixel,
cloud shadow gradient and the sun disc untouched, and writes the result back as a standard Radiance
RGBE .hdr (flat, uncompressed scanlines — readable by Godot's HDR importer).

Run: python3 tools/sky_lighten.py
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from hdr_tool import read_hdr  # noqa: E402

SRC = os.path.join(ROOT, "assets", "textures", "hdri", "sky_day.hdr")

# target linear HDR sky gradient (row 0 = zenith, row 256 = horizon, upper hemisphere only)
ZENITH = np.array([0.20, 0.52, 1.36], dtype=np.float32)
MID = np.array([0.30, 0.62, 1.46], dtype=np.float32)
HORIZON = np.array([0.66, 0.84, 1.30], dtype=np.float32)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def write_hdr(path, rgb):
    """Write a float32 (h, w, 3) linear image as flat Radiance RGBE .hdr."""
    h, w, _ = rgb.shape
    v = np.maximum(rgb.max(axis=2), 1e-32)
    m, e = np.frexp(v)                      # v = m * 2^e, m in [0.5, 1)
    scale = m * 256.0 / v
    rgbe = np.zeros((h, w, 4), dtype=np.uint8)
    for c in range(3):
        rgbe[..., c] = np.clip(np.floor(rgb[..., c] * scale), 0, 255).astype(np.uint8)
    rgbe[..., 3] = np.clip(e + 128, 0, 255).astype(np.uint8)
    rgbe[v < 1e-32] = 0
    with open(path, "wb") as f:
        f.write(b"#?RADIANCE\n")
        f.write(b"# Hello City v0.8.0 - light sky-blue gradient, clouds preserved (tools/sky_lighten.py)\n")
        f.write(b"FORMAT=32-bit_rle_rgbe\n\n")
        f.write(b"-Y %d +X %d\n" % (h, w))
        f.write(rgbe.tobytes())


def main():
    rgb = read_hdr(SRC)
    h, w, _ = rgb.shape
    R = rgb[..., 0]
    G = rgb[..., 1]
    B = rgb[..., 2]
    lum = 0.2126 * R + 0.7152 * G + 0.0722 * B
    # clear-sky mask: strongly blue-dominant pixels (clouds are near-neutral white, sun disc very bright)
    blueness = (B - R) / (B + 1e-4)
    mask = smoothstep(0.26, 0.46, blueness)
    # also catch mid-blue sky (B > R and B > G with moderate saturation)
    mask = np.maximum(mask, smoothstep(0.10, 0.30, (B - G) / (B + 1e-4)) * smoothstep(0.02, 0.08, blueness))
    mask *= 1.0 - smoothstep(2.5, 6.0, lum)                 # keep the sun disc / hot cloud edges
    mask *= smoothstep(0.0, 0.03, B)
    # keep white clouds untouched (bright neutral pixels: all three channels high)
    mask *= 1.0 - smoothstep(0.42, 0.70, np.minimum(np.minimum(R, G), B))
    ys = np.arange(h, dtype=np.float32)[:, None]
    t = np.clip(ys[:, 0] / (h * 0.5), 0.0, 1.0)             # 0 zenith .. 1 horizon
    grad = np.zeros((h, 1, 3), dtype=np.float32)
    for c in range(3):
        lo = ZENITH[c] + (MID[c] - ZENITH[c]) * np.clip(t / 0.5, 0.0, 1.0)
        hi = MID[c] + (HORIZON[c] - MID[c]) * np.clip((t - 0.5) / 0.5, 0.0, 1.0)
        grad[:, 0, c] = np.where(t <= 0.5, lo, hi)
    # fade the recolor out below the horizon (ground half stays untouched)
    upper = 1.0 - smoothstep(0.46, 0.52, ys / h)
    m3 = (mask * upper)[..., None]
    # subtle natural variation kept from the original sky brightness structure
    var = np.clip(0.94 + 0.10 * (lum / 0.28), 0.94, 1.06)[..., None]
    target = grad * var
    out = rgb * (1.0 - m3) + target * m3
    out = out.astype(np.float32)
    write_hdr(SRC, out)
    print("sky_day.hdr recoloured: mean=%s -> %s  (max %.2f)" % (rgb.mean(axis=(0, 1)).round(3), out.mean(axis=(0, 1)).round(3), float(out.max())))


if __name__ == "__main__":
    main()
