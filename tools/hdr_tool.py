#!/usr/bin/env python3
"""Minimal Radiance RGBE (.hdr) reader + tonemap preview + info (stdlib + numpy).
Used offline to check the CC0 Poly Haven HDRI skies bundled with Hello City v0.7.0 and to
measure the sun azimuth / elevation so the DirectionalLight3D matches the HDRI sun."""
import math
import sys


def read_hdr(path):
    import numpy as np
    with open(path, "rb") as f:
        data = f.read()
    pos = 0
    res = b""
    while True:
        nl = data.index(b"\n", pos)
        line = data[pos:nl]
        pos = nl + 1
        if b"+" in line and (b"-Y" in line or b"+Y" in line):
            res = line
            break
    parts = res.split()
    ys = parts[0].startswith(b"+Y")
    h = int(parts[1])
    w = int(parts[3])
    out = np.zeros((h, w, 4), dtype=np.uint8)
    for y in range(h):
        if w < 8 or w > 32767 or data[pos] != 2 or data[pos + 1] != 2 or (data[pos + 2] << 8 | data[pos + 3]) != w:
            out[y] = np.frombuffer(data, dtype=np.uint8, count=w * 4, offset=pos).reshape(w, 4)
            pos += w * 4
            continue
        pos += 4
        for ch in range(4):
            x = 0
            while x < w:
                c = data[pos]
                pos += 1
                if c > 128:
                    run = c - 128
                    out[y, x:x + run, ch] = data[pos]
                    pos += 1
                    x += run
                else:
                    out[y, x:x + c, ch] = np.frombuffer(data, dtype=np.uint8, count=c, offset=pos)
                    pos += c
                    x += c
    if ys:
        out = out[::-1]
    e = out[..., 3].astype(np.float32)
    scale = np.where(e > 0, np.exp2(e - 136.0), 0.0).astype(np.float32)
    rgb = out[..., :3].astype(np.float32) * scale[..., None]
    return rgb  # (h, w, 3) linear float


def tonemap(rgb, exposure=1.0, gamma=2.2):
    import numpy as np
    x = np.clip(rgb * exposure, 0.0, None)
    # ACES-ish filmic
    a, b, c, d, e = 2.51, 0.03, 2.43, 0.59, 0.14
    y = np.clip((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0)
    srgb = np.where(y <= 0.0031308, y * 12.92, 1.055 * np.power(y, 1.0 / 2.4) - 0.055)
    return (np.clip(srgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def sun_position(rgb, lum_thresh_pct=99.9):
    import numpy as np
    h, w, _ = rgb.shape
    lum = rgb[..., 0] * 0.2126 + rgb[..., 1] * 0.7152 + rgb[..., 2] * 0.0722
    thr = np.percentile(lum, lum_thresh_pct)
    ys, xs = np.where(lum >= thr)
    # circular mean of x
    ang = xs.astype(np.float64) * (2.0 * math.pi / w)
    az = math.atan2(np.sin(ang).mean(), np.cos(ang).mean())
    u = (az % (2.0 * math.pi)) / (2.0 * math.pi)  # 0..1 from left
    v = float(ys.mean()) / h                    # 0 top .. 1 bottom
    elev = 90.0 - v * 180.0
    return u, v, elev, float(lum.max()), float(lum.mean()), float(np.percentile(lum, 99.0))


def main():
    import numpy as np
    from PIL import Image
    exposure = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
    rgb = read_hdr(sys.argv[1])
    h, w, _ = rgb.shape
    u, v, elev, lmax, lmean, lp99 = sun_position(rgb)
    print(f"{sys.argv[1]}: {w}x{h}  mean_lum={lmean:.4f} p99={lp99:.4f} max={lmax:.2f}")
    print(f"  sun pixel u={u:.4f} v={v:.4f}  azimuth_from_left={u*360.0:.1f} deg  elevation={elev:.1f} deg")
    # horizon band mean colours (top third / horizon band / bottom third) in linear and sRGB
    top = rgb[: h // 4].mean(axis=(0, 1))
    hor = rgb[h // 2 - h // 16: h // 2 + h // 16].mean(axis=(0, 1))
    bot = rgb[h - h // 6:].mean(axis=(0, 1))
    def srgb(c):
        c = np.clip(c, 0, 1)
        return tuple(int(round(float(255 * (1.055 * (x ** (1 / 2.4)) - 0.055 if x > 0.0031308 else x * 12.92)))) for x in c)
    print(f"  linear top={top.round(4).tolist()} horizon={hor.round(4).tolist()} bottom={bot.round(4).tolist()}")
    print(f"  sRGB(0..255 clipped) top={srgb(top)} horizon={srgb(hor)} bottom={srgb(bot)}")
    img = tonemap(rgb, exposure)
    Image.fromarray(img).resize((w, h)).save(sys.argv[2])
    print("  preview ->", sys.argv[2])


if __name__ == "__main__":
    main()
