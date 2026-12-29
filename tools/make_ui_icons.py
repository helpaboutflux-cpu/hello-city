#!/usr/bin/env python3
"""Hello City v1.0.0 — HUD / driving / smartphone UI icon set generator.

Draws 29 clean vector-style monochrome (white, alpha) icons at 1024 px via Pillow,
then downsamples to 256 x 256 RGBA PNG with LANCZOS -> assets/icons/ui_*.png.
Godot's importer generates mipmapped CompressedTexture2D (.import with mipmaps/generate=true).

No emoji, no external assets: every glyph is drawn here.
Run:  python3 tools/make_ui_icons.py
"""
import math
import os
from PIL import Image, ImageDraw

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "icons")
SIZE = 256
SS = 4                      # supersampling factor (working canvas 1024)
W = SIZE * SS               # 1024


def P(x, y):
    return (x * W, y * W)


def R(v):
    return v * W


def new_mask():
    img = Image.new("L", (W, W), 0)
    return img, ImageDraw.Draw(img)


def save(img, name):
    os.makedirs(OUT_DIR, exist_ok=True)
    out = img.resize((SIZE, SIZE), Image.LANCZOS)
    rgba = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    rgba.putalpha(out)
    rgb = Image.new("RGB", (SIZE, SIZE), (255, 255, 255))
    rgba = Image.merge("RGBA", (*rgb.split(), out))
    path = os.path.join(OUT_DIR, name + ".png")
    rgba.save(path, optimize=True)
    return path


def line(d, pts, w, v=255):
    """Round-capped polyline."""
    p = [P(x, y) for x, y in pts]
    ww = max(1, int(round(R(w))))
    d.line(p, fill=v, width=ww, joint="curve")
    rr = ww / 2.0
    for x, y in p:
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=v)


def circle(d, cx, cy, r, v=255):
    d.ellipse([R(cx - r), R(cy - r), R(cx + r), R(cy + r)], fill=v)


def ring(d, cx, cy, r, w, v=255):
    ww = int(round(R(w)))
    d.ellipse([R(cx - r), R(cy - r), R(cx + r), R(cy + r)], outline=v, width=ww)


def rrect(d, x0, y0, x1, y1, rad, v=255):
    d.rounded_rectangle([R(x0), R(y0), R(x1), R(y1)], radius=R(rad), fill=v)


def rrect_outline(d, x0, y0, x1, y1, rad, w, v=255):
    d.rounded_rectangle([R(x0), R(y0), R(x1), R(y1)], radius=R(rad), outline=v,
                        width=int(round(R(w))))


def poly(d, pts, v=255):
    d.polygon([P(x, y) for x, y in pts], fill=v)


def arc(d, cx, cy, r, a0, a1, w, v=255):
    ww = int(round(R(w)))
    d.arc([R(cx - r), R(cy - r), R(cx + r), R(cy + r)], a0, a1, fill=v, width=ww)


def round_arc(d, cx, cy, r, a0, a1, w, v=255):
    """Arc with round caps (PIL arc has square ends)."""
    arc(d, cx, cy, r, a0, a1, w, v)
    for a in (a0, a1):
        ang = math.radians(a)
        circle(d, cx + math.cos(ang) * r, cy + math.sin(ang) * r, w / 2.0 - 0.002, v)


def chevron(d, cx, cy, w, h, wd, direction="up", v=255):
    """direction up/down/left/right; cx,cy = tip-ish center."""
    if direction == "up":
        pts = [(cx - w / 2, cy + h / 2), (cx, cy - h / 2), (cx + w / 2, cy + h / 2)]
    elif direction == "down":
        pts = [(cx - w / 2, cy - h / 2), (cx, cy + h / 2), (cx + w / 2, cy - h / 2)]
    elif direction == "left":
        pts = [(cx + h / 2, cy - w / 2), (cx - h / 2, cy), (cx + h / 2, cy + w / 2)]
    else:
        pts = [(cx - h / 2, cy - w / 2), (cx + h / 2, cy), (cx - h / 2, cy + w / 2)]
    line(d, pts, wd, v)


# ---------------------------------------------------------------------------
# Walk / on-foot
# ---------------------------------------------------------------------------

def icon_jump():
    img, d = new_mask()
    # upward arrow
    line(d, [(0.50, 0.66), (0.50, 0.24)], 0.105)
    line(d, [(0.28, 0.44), (0.50, 0.20), (0.72, 0.44)], 0.105)
    # spring-loaded ground arc
    round_arc(d, 0.5, 0.74, 0.30, 35, 145, 0.085)
    line(d, [(0.18, 0.86), (0.82, 0.86)], 0.075)
    return img


def icon_sprint():
    img, d = new_mask()
    # speed lines
    line(d, [(0.14, 0.34), (0.46, 0.34)], 0.075)
    line(d, [(0.10, 0.50), (0.40, 0.50)], 0.075)
    line(d, [(0.16, 0.66), (0.46, 0.66)], 0.075)
    # double forward chevron
    line(d, [(0.50, 0.26), (0.72, 0.50), (0.50, 0.74)], 0.105)
    line(d, [(0.70, 0.26), (0.92, 0.50), (0.70, 0.74)], 0.105)
    return img


def icon_crosshair():
    img, d = new_mask()
    ring(d, 0.5, 0.5, 0.33, 0.085)
    circle(d, 0.5, 0.5, 0.055)
    for a in (0, 90, 180, 270):
        ang = math.radians(a)
        c, s = math.cos(ang), math.sin(ang)
        line(d, [(0.5 + c * 0.40, 0.5 + s * 0.40), (0.5 + c * 0.47, 0.5 + s * 0.47)], 0.095)
    return img


def icon_enter_door():
    img, d = new_mask()
    # door frame (opening on the left)
    rrect_outline(d, 0.48, 0.14, 0.88, 0.88, 0.04, 0.08)
    circle(d, 0.77, 0.53, 0.05)
    # arrow going in
    line(d, [(0.12, 0.54), (0.46, 0.54)], 0.10)
    line(d, [(0.33, 0.38), (0.48, 0.54), (0.33, 0.70)], 0.10)
    return img


def _car_side(d, cx=0.5, cy=0.72, sc=1.0, v=255):
    """Filled side-view car silhouette (white body, cut wheels/windows)."""
    # body
    rrect(d, cx - 0.40 * sc, cy - 0.14 * sc, cx + 0.40 * sc, cy + 0.10 * sc, 0.08 * sc, v)
    # cabin
    poly(d, [(cx - 0.26 * sc, cy - 0.14 * sc), (cx - 0.17 * sc, cy - 0.32 * sc),
             (cx + 0.15 * sc, cy - 0.32 * sc), (cx + 0.27 * sc, cy - 0.14 * sc)], v)
    # cut windows
    poly(d, [(cx - 0.20 * sc, cy - 0.16 * sc), (cx - 0.13 * sc, cy - 0.28 * sc),
             (cx - 0.01 * sc, cy - 0.28 * sc), (cx - 0.01 * sc, cy - 0.16 * sc)], 0)
    poly(d, [(cx + 0.04 * sc, cy - 0.16 * sc), (cx + 0.04 * sc, cy - 0.28 * sc),
             (cx + 0.12 * sc, cy - 0.28 * sc), (cx + 0.21 * sc, cy - 0.16 * sc)], 0)
    # wheels (cut ring + hub)
    for wx in (cx - 0.25 * sc, cx + 0.25 * sc):
        circle(d, wx, cy + 0.12 * sc, 0.115 * sc, 0)
        circle(d, wx, cy + 0.12 * sc, 0.075 * sc, v)
        circle(d, wx, cy + 0.12 * sc, 0.030 * sc, 0)


def icon_car_enter():
    img, d = new_mask()
    _car_side(d, 0.5, 0.76, 0.95)
    # arrow down into the car
    line(d, [(0.5, 0.08), (0.5, 0.34)], 0.095)
    line(d, [(0.36, 0.22), (0.5, 0.37), (0.64, 0.22)], 0.095)
    return img


def icon_car_exit():
    img, d = new_mask()
    _car_side(d, 0.5, 0.78, 0.95)
    # arrow up out of the car
    line(d, [(0.5, 0.39), (0.5, 0.13)], 0.095)
    line(d, [(0.36, 0.25), (0.5, 0.10), (0.64, 0.25)], 0.095)
    return img


# ---------------------------------------------------------------------------
# Driving
# ---------------------------------------------------------------------------

def icon_steering_wheel():
    img, d = new_mask()
    cx, cy = 0.5, 0.5
    # outer rim
    ring(d, cx, cy, 0.425, 0.105)
    # spokes (3 o'clock, 9 o'clock, 6 o'clock)
    line(d, [(0.16, 0.50), (0.84, 0.50)], 0.105)
    line(d, [(0.50, 0.50), (0.50, 0.86)], 0.115)
    # hub ring + emblem
    circle(d, cx, cy, 0.165)
    circle(d, cx, cy, 0.095, 0)
    circle(d, cx, cy, 0.040)
    return img


def icon_pedal_gas():
    img, d = new_mask()
    # tall aluminium/rubber accelerator pedal
    rrect(d, 0.33, 0.10, 0.67, 0.90, 0.07)
    # grip slots
    for i in range(5):
        y = 0.22 + i * 0.13
        line(d, [(0.40, y), (0.60, y)], 0.042, 0)
    # top / bottom mounting notches
    rrect(d, 0.42, 0.045, 0.58, 0.085, 0.02)
    return img


def icon_pedal_brake():
    img, d = new_mask()
    # wide brake / reverse pedal
    rrect(d, 0.14, 0.26, 0.86, 0.86, 0.08)
    for i in range(3):
        y = 0.40 + i * 0.14
        line(d, [(0.24, y), (0.76, y)], 0.05, 0)
    # bracket top
    rrect(d, 0.30, 0.14, 0.70, 0.24, 0.04)
    return img


def _speaker(d, v=255):
    rrect(d, 0.14, 0.37, 0.34, 0.63, 0.03, v)
    poly(d, [(0.32, 0.37), (0.56, 0.16), (0.56, 0.84), (0.32, 0.63)], v)


def icon_horn():
    img, d = new_mask()
    # megaphone
    poly(d, [(0.20, 0.42), (0.58, 0.24), (0.58, 0.76), (0.20, 0.58)])
    rrect(d, 0.12, 0.40, 0.26, 0.60, 0.04)
    line(d, [(0.34, 0.60), (0.38, 0.78), (0.48, 0.78)], 0.07)
    # sound arcs
    round_arc(d, 0.58, 0.50, 0.18, -52, 52, 0.065)
    round_arc(d, 0.58, 0.50, 0.34, -46, 46, 0.065)
    return img


def icon_headlight():
    img, d = new_mask()
    # lamp dome on the left
    d.pieslice([R(0.16), R(0.22), R(0.72), R(0.78)], 90, 270, fill=255)
    rrect(d, 0.20, 0.30, 0.34, 0.70, 0.05)
    # beams fanning to the right
    line(d, [(0.58, 0.50), (0.90, 0.50)], 0.08)
    line(d, [(0.56, 0.36), (0.86, 0.20)], 0.075)
    line(d, [(0.56, 0.64), (0.86, 0.80)], 0.075)
    return img


# ---------------------------------------------------------------------------
# Common / top bar
# ---------------------------------------------------------------------------

def _sun_core(d, cx=0.5, cy=0.5, r=0.17, ray0=0.28, ray1=0.44, n=8):
    circle(d, cx, cy, r)
    for i in range(n):
        a = TAU * i / n
        c, s = math.cos(a), math.sin(a)
        line(d, [(cx + c * ray0, cy + s * ray0), (cx + c * ray1, cy + s * ray1)], 0.085)


TAU = math.tau


def icon_sun():
    img, d = new_mask()
    _sun_core(d)
    return img


def icon_sunset():
    img, d = new_mask()
    # half sun above horizon
    d.pieslice([R(0.50 - 0.20), R(0.52 - 0.20), R(0.50 + 0.20), R(0.52 + 0.20)], 180, 360, fill=255)
    # rays fanning upward
    for a in (205, 235, 270, 305, 335):
        ang = math.radians(a)
        c, s = math.cos(ang), math.sin(ang)
        line(d, [(0.50 + c * 0.29, 0.52 + s * 0.29), (0.50 + c * 0.43, 0.52 + s * 0.43)], 0.08)
    # horizon
    line(d, [(0.12, 0.72), (0.88, 0.72)], 0.085)
    line(d, [(0.24, 0.86), (0.76, 0.86)], 0.075)
    return img


def icon_moon():
    img, d = new_mask()
    circle(d, 0.48, 0.52, 0.36)
    circle(d, 0.64, 0.40, 0.30, 0)
    # small star
    circle(d, 0.74, 0.28, 0.055)
    circle(d, 0.86, 0.52, 0.035)
    return img


def _gear(d, cx=0.5, cy=0.5, r_out=0.46, r_root=0.34, teeth=8, tooth_w=0.20, hole=0.13):
    circle(d, cx, cy, r_root)
    for i in range(teeth):
        a = TAU * i / teeth
        # tooth as rotated rounded rect approximated by thick radial line
        c, s = math.cos(a), math.sin(a)
        line(d, [(cx + c * r_root * 0.85, cy + s * r_root * 0.85),
                 (cx + c * r_out, cy + s * r_out)], tooth_w)
    circle(d, cx, cy, hole, 0)


def icon_settings():
    img, d = new_mask()
    _gear(d)
    return img


def icon_phone():
    img, d = new_mask()
    rrect_outline(d, 0.28, 0.08, 0.72, 0.92, 0.10, 0.075)
    line(d, [(0.42, 0.20), (0.58, 0.20)], 0.05)
    circle(d, 0.50, 0.80, 0.045)
    return img


def icon_pause():
    img, d = new_mask()
    rrect(d, 0.27, 0.18, 0.43, 0.82, 0.05)
    rrect(d, 0.57, 0.18, 0.73, 0.82, 0.05)
    return img


def icon_sound_on():
    img, d = new_mask()
    _speaker(d)
    round_arc(d, 0.56, 0.50, 0.17, -52, 52, 0.07)
    round_arc(d, 0.56, 0.50, 0.32, -46, 46, 0.07)
    return img


def icon_sound_off():
    img, d = new_mask()
    _speaker(d)
    line(d, [(0.66, 0.38), (0.88, 0.62)], 0.08)
    line(d, [(0.88, 0.38), (0.66, 0.62)], 0.08)
    return img


def icon_close():
    img, d = new_mask()
    line(d, [(0.26, 0.26), (0.74, 0.74)], 0.105)
    line(d, [(0.74, 0.26), (0.26, 0.74)], 0.105)
    return img


def icon_back():
    img, d = new_mask()
    line(d, [(0.62, 0.20), (0.34, 0.50), (0.62, 0.80)], 0.105)
    return img


def icon_home():
    img, d = new_mask()
    poly(d, [(0.50, 0.14), (0.88, 0.48), (0.78, 0.48), (0.78, 0.86), (0.60, 0.86),
             (0.60, 0.64), (0.40, 0.64), (0.40, 0.86), (0.22, 0.86), (0.22, 0.48), (0.12, 0.48)])
    return img


def icon_joystick():
    img, d = new_mask()
    # base
    rrect(d, 0.14, 0.70, 0.86, 0.90, 0.10)
    circle(d, 0.50, 0.80, 0.035, 0)
    # stick (tilted right) + ball
    line(d, [(0.46, 0.72), (0.62, 0.36)], 0.085)
    circle(d, 0.64, 0.28, 0.14)
    return img


# ---------------------------------------------------------------------------
# Smartphone apps
# ---------------------------------------------------------------------------

def icon_app_time():
    img, d = new_mask()
    # sun top-right
    circle(d, 0.68, 0.32, 0.14)
    for a in (0, 45, 90, 135, 180, 225, 270, 315):
        ang = math.radians(a)
        c, s = math.cos(ang), math.sin(ang)
        line(d, [(0.68 + c * 0.21, 0.32 + s * 0.21), (0.68 + c * 0.30, 0.32 + s * 0.30)], 0.055)
    # cloud bottom-left
    circle(d, 0.30, 0.66, 0.14)
    circle(d, 0.46, 0.60, 0.17)
    circle(d, 0.60, 0.68, 0.13)
    rrect(d, 0.22, 0.66, 0.70, 0.80, 0.07)
    return img


def icon_app_map():
    img, d = new_mask()
    # folded map (3 panels)
    poly(d, [(0.12, 0.28), (0.37, 0.18), (0.37, 0.72), (0.12, 0.82)])
    poly(d, [(0.42, 0.18), (0.67, 0.28), (0.67, 0.82), (0.42, 0.72)])
    poly(d, [(0.72, 0.28), (0.90, 0.20), (0.90, 0.74), (0.72, 0.82)])
    # cut creases
    line(d, [(0.395, 0.20), (0.395, 0.80)], 0.035, 0)
    line(d, [(0.695, 0.20), (0.695, 0.80)], 0.035, 0)
    # pin hole on center panel
    circle(d, 0.545, 0.42, 0.07, 0)
    poly(d, [(0.475, 0.44), (0.615, 0.44), (0.545, 0.60)], 0)
    return img


def icon_app_garage():
    img, d = new_mask()
    _car_side(d, 0.5, 0.60, 1.15)
    return img


def icon_app_camera():
    img, d = new_mask()
    rrect(d, 0.10, 0.28, 0.90, 0.82, 0.12)
    rrect(d, 0.30, 0.18, 0.58, 0.34, 0.05)
    circle(d, 0.50, 0.55, 0.21, 0)
    circle(d, 0.50, 0.55, 0.12)
    circle(d, 0.76, 0.40, 0.045, 0)
    return img


def icon_app_shield():
    img, d = new_mask()
    poly(d, [(0.50, 0.10), (0.84, 0.22), (0.84, 0.52), (0.50, 0.90), (0.16, 0.52), (0.16, 0.22)])
    # cut check mark
    line(d, [(0.32, 0.50), (0.45, 0.63), (0.70, 0.34)], 0.085, 0)
    return img


def icon_app_settings():
    img, d = new_mask()
    _gear(d)
    return img


ICONS = {
    "ui_jump": icon_jump,
    "ui_sprint": icon_sprint,
    "ui_crosshair": icon_crosshair,
    "ui_enter_door": icon_enter_door,
    "ui_car_enter": icon_car_enter,
    "ui_steering_wheel": icon_steering_wheel,
    "ui_pedal_gas": icon_pedal_gas,
    "ui_pedal_brake": icon_pedal_brake,
    "ui_car_exit": icon_car_exit,
    "ui_horn": icon_horn,
    "ui_headlight": icon_headlight,
    "ui_sun": icon_sun,
    "ui_sunset": icon_sunset,
    "ui_moon": icon_moon,
    "ui_settings": icon_settings,
    "ui_phone": icon_phone,
    "ui_pause": icon_pause,
    "ui_sound_on": icon_sound_on,
    "ui_sound_off": icon_sound_off,
    "ui_close": icon_close,
    "ui_back": icon_back,
    "ui_home": icon_home,
    "ui_joystick": icon_joystick,
    "ui_app_time": icon_app_time,
    "ui_app_map": icon_app_map,
    "ui_app_garage": icon_app_garage,
    "ui_app_camera": icon_app_camera,
    "ui_app_shield": icon_app_shield,
    "ui_app_settings": icon_app_settings,
}


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    made = []
    for name, fn in ICONS.items():
        img = fn()
        made.append(save(img, name))
    print("generated %d icons -> %s" % (len(made), os.path.normpath(OUT_DIR)))
    # contact sheet preview (not used by the game; handy for review)
    cols = 6
    rows = (len(made) + cols - 1) // cols
    cell = 140
    sheet = Image.new("RGB", (cols * cell, rows * cell), (16, 22, 34))
    for i, name in enumerate(ICONS.keys()):
        im = Image.open(os.path.join(OUT_DIR, name + ".png")).resize((96, 96), Image.LANCZOS)
        cx = (i % cols) * cell + 22
        cy = (i // cols) * cell + 22
        sheet.paste(im, (cx, cy), im)
    prev = os.path.join(os.path.dirname(__file__), "..", "_tmp", "ui_icons_preview.png")
    os.makedirs(os.path.dirname(prev), exist_ok=True)
    sheet.save(prev)
    print("preview:", os.path.normpath(prev))


if __name__ == "__main__":
    main()
