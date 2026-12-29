#!/usr/bin/env python3
"""Hello City v0.4.0 procedural audio generator.

Synthesises every in-game sound effect from scratch (pure Python, no external
samples, 100 % original -> license-clean) as 16-bit PCM mono WAV files under
assets/audio/. All loop files are built from exact integer-cycle harmonics so
they loop without a seam. Total size stays well under 1 MB.

Usage: python3 _tools/gen_audio.py
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")


def write_wav(name, samples, sr=SR):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.72 / peak
    data = bytearray()
    for s in samples:
        v = int(max(-1.0, min(1.0, s * scale)) * 32767.0)
        data += struct.pack("<h", v)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(bytes(data))
    print(f"{name}.wav  {len(samples) / sr:.2f}s @ {sr}Hz  {os.path.getsize(path):,} bytes")


def lowpass_noise(rng, n, cutoff=0.15):
    """One-pole low-pass filtered white noise (decaying independent samples)."""
    out = []
    y = 0.0
    for _ in range(n):
        y += cutoff * (rng.uniform(-1.0, 1.0) - y)
        out.append(y)
    return out


def band_noise(rng, n, lo=0.05, hi=0.5):
    """Simple two-pole band-ish noise: low-passed minus slow low-pass."""
    a = lowpass_noise(rng, n, hi)
    b = lowpass_noise(rng, n, lo)
    return [x - y for x, y in zip(a, b)]


def footstep():
    n = int(SR * 0.16)
    rng = random.Random(11)
    nz = band_noise(rng, n, 0.02, 0.22)
    out = []
    for i in range(n):
        t = i / SR
        env = math.exp(-t * 42.0)
        thump = math.sin(2 * math.pi * (95.0 - 40.0 * t) * t) * math.exp(-t * 34.0) * 0.9
        grit = nz[i] * 1.8 * math.exp(-t * 70.0)
        out.append((thump + grit) * env)
    return out


def gunshot():
    n = int(SR * 0.38)
    rng = random.Random(23)
    nz = band_noise(rng, n, 0.03, 0.85)
    out = []
    for i in range(n):
        t = i / SR
        attack = min(1.0, t / 0.002)
        crack = nz[i] * 2.6 * math.exp(-t * 26.0)
        body = math.sin(2 * math.pi * 130.0 * t) * 1.4 * math.exp(-t * 22.0)
        tail = nz[i] * 0.55 * math.exp(-t * 9.0)
        out.append(attack * (crack + body + tail))
    return out


def shutter():
    n = int(SR * 0.17)
    rng = random.Random(37)
    nz = band_noise(rng, n, 0.10, 0.75)
    out = []
    for i in range(n):
        t = i / SR
        s = 0.0
        # first click (mirror up)
        if t < 0.05:
            s += nz[i] * 3.0 * math.exp(-t * 140.0)
        # second click (curtain close) at 0.06 s
        t2 = t - 0.06
        if t2 >= 0.0:
            s += (nz[i] * 2.4 + math.sin(2 * math.pi * 210.0 * t2) * 0.8) * math.exp(-t2 * 120.0)
        out.append(s)
    return out


def engine_loop():
    dur = 1.5
    n = int(SR * dur)
    out = []
    # exact integer cycles over 1.5 s: 50, 100, 150, 200, 250, 300 Hz (and 25.33 Hz throb 38 cycles)
    harm = [(50.0, 1.0), (100.0, 0.55), (150.0, 0.34), (200.0, 0.22), (250.0, 0.14), (300.0, 0.09), (400.0, 0.05)]
    for i in range(n):
        t = i / SR
        ph = 2 * math.pi * t
        v = 0.0
        for f, a in harm:
            v += math.sin(ph * f + 0.15 * math.sin(ph * 50.0)) * a
        # chug: 24 Hz AM (36 cycles) + 26.6667 Hz (40 cycles) mix -> lumpy idle
        am = 0.78 + 0.22 * math.sin(ph * 24.0) + 0.08 * math.sin(ph * 26.6666666667 + 1.3)
        out.append(v * am)
    return out


def heli_loop():
    dur = 1.2
    n = int(SR * dur)
    rng = random.Random(53)
    # periodic "noise": harmonics of 1/1.2 Hz = 0.8333 Hz, in the 170..900 Hz band
    comps = []
    k = int(170 / (1 / dur))
    kmax = int(900 / (1 / dur))
    for kk in range(k, kmax):
        f = kk / dur
        a = 1.0 / (1.0 + (f / 380.0) ** 2)
        comps.append((f, rng.uniform(0, 2 * math.pi), a * rng.uniform(0.5, 1.0)))
    thr = [(55.0, 0.9), (110.0, 0.45), (165.0, 0.2)]   # 55 Hz * 1.2 = 66 cycles
    out = []
    for i in range(n):
        t = i / SR
        ph = 2 * math.pi * t
        nz = 0.0
        for f, p0, a in comps:
            nz += math.sin(ph * f + p0) * a
        nz /= 26.0
        thump = sum(math.sin(ph * f) * a for f, a in thr)
        # rotor blade chop: 16.6667 Hz = 20 cycles per 1.2 s
        chop = 0.55 + 0.45 * math.sin(ph * 16.6666666667)
        out.append((nz * 0.9 + thump * 0.55) * chop)
    return out


def city_ambient():
    sr = 16000
    dur = 4.0
    n = int(sr * dur)
    rng = random.Random(71)
    comps = []
    # harmonics of 0.25 Hz from 32 Hz to 420 Hz -> seamless gentle wind
    for k in range(int(32 / 0.25), int(420 / 0.25)):
        f = k * 0.25
        a = 1.0 / (1.0 + (f / 90.0) ** 2.2)
        comps.append((f, rng.uniform(0, 2 * math.pi), a * rng.uniform(0.4, 1.0)))
    out = []
    for i in range(n):
        t = i / sr
        ph = 2 * math.pi * t
        v = 0.0
        for f, p0, a in comps:
            v += math.sin(ph * f + p0) * a
        # slow swell 0.25 Hz and 0.5 Hz
        swell = 0.72 + 0.18 * math.sin(ph * 0.25) + 0.10 * math.sin(ph * 0.5 + 0.8)
        out.append(v * swell / 18.0)
    return out, sr


def ui_tap():
    n = int(SR * 0.06)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(2 * math.pi * 1250.0 * t) * math.exp(-t * 90.0)
        s += math.sin(2 * math.pi * 1875.0 * t) * 0.35 * math.exp(-t * 130.0)
        out.append(s)
    return out


def door_open():
    """v0.6.0 — car door opens: latch click (clack) + soft hinge creak / air whoosh."""
    dur = 0.34
    n = int(SR * dur)
    rng = random.Random(101)
    nz = band_noise(rng, n, 0.04, 0.55)
    low = lowpass_noise(rng, n, 0.05)
    out = []
    for i in range(n):
        t = i / SR
        s = 0.0
        # latch release click at t=0 (metallic sharp)
        s += (nz[i] * 3.0 + math.sin(2 * math.pi * 1900.0 * t) * 1.1) * math.exp(-t * 150.0)
        # second smaller mechanical tick ~0.07 s (handle travel)
        t2 = t - 0.07
        if t2 >= 0.0:
            s += (nz[i] * 1.8 + math.sin(2 * math.pi * 1250.0 * t2) * 0.7) * math.exp(-t2 * 170.0)
        # hinge swing: soft low whoosh rising then fading over 0.12..0.32 s
        t3 = t - 0.09
        if t3 > 0.0:
            env = math.exp(-t3 * 9.0) * min(1.0, t3 / 0.03)
            creak = math.sin(2 * math.pi * (170.0 + 60.0 * t3) * t3) * 0.35
            s += (low[i] * 5.0 + creak) * env * 0.55
        out.append(s)
    return out


def door_close():
    """v0.6.0 — car door slams shut: heavy low thud (철컥) + latch clunk + body rattle."""
    dur = 0.40
    n = int(SR * dur)
    rng = random.Random(131)
    nz = band_noise(rng, n, 0.02, 0.6)
    low = lowpass_noise(rng, n, 0.035)
    out = []
    for i in range(n):
        t = i / SR
        # heavy thud: pitch-dropping low sine + body noise burst
        thud = math.sin(2 * math.pi * (92.0 - 34.0 * t) * t) * 2.2 * math.exp(-t * 22.0)
        body = low[i] * 9.0 * math.exp(-t * 26.0)
        # metallic latch clunk
        latch = (nz[i] * 1.6 + math.sin(2 * math.pi * 1450.0 * t) * 0.7) * math.exp(-t * 95.0)
        # small window/panel rattle ~0.05 s after the hit
        t2 = t - 0.055
        rattle = 0.0
        if t2 > 0.0:
            rattle = (nz[i] * 1.1 + math.sin(2 * math.pi * 280.0 * t2) * 0.6) * math.exp(-t2 * 55.0) * 0.45
        attack = min(1.0, t / 0.0015)
        out.append(attack * (thud + body + latch + rattle))
    return out


def crash():
    """v0.7.0 — vehicle collision: heavy metal crunch + panel thump + glass/plastic debris tail."""
    dur = 0.55
    n = int(SR * dur)
    rng = random.Random(211)
    nz = band_noise(rng, n, 0.02, 0.75)
    low = lowpass_noise(rng, n, 0.05)
    out = []
    for i in range(n):
        t = i / SR
        attack = min(1.0, t / 0.0012)
        # sub thump of the bodies meeting
        thump = math.sin(2 * math.pi * (78.0 - 30.0 * t) * t) * 2.4 * math.exp(-t * 17.0)
        # crumpling sheet-metal crunch: band noise bursts with a short metallic ring
        crunch = nz[i] * 3.3 * math.exp(-t * 13.0)
        ring = (math.sin(2 * math.pi * 420.0 * t) + 0.6 * math.sin(2 * math.pi * 1130.0 * t + 0.5)) * 0.5 * math.exp(-t * 21.0)
        body = low[i] * 8.0 * math.exp(-t * 16.0)
        # second crunch (parts settling) at 0.09 s
        t2 = t - 0.09
        settle = 0.0
        if t2 > 0.0:
            settle = (nz[i] * 1.8 + math.sin(2 * math.pi * 260.0 * t2) * 0.5) * math.exp(-t2 * 16.0) * 0.55
        out.append(attack * (thump + crunch + ring + body + settle))
    return out


def glass_break():
    """v0.7.0 — window shatter: sharp crack + dense high-frequency tinkle (descending pings)."""
    dur = 0.75
    n = int(SR * dur)
    rng = random.Random(241)
    hi = band_noise(rng, n, 0.22, 0.95)
    out = [0.0] * n
    # initial crack
    for i in range(min(n, int(SR * 0.09))):
        t = i / SR
        out[i] += hi[i] * 4.0 * math.exp(-t * 70.0) + math.sin(2 * math.pi * 3150.0 * t) * 1.2 * math.exp(-t * 120.0)
    # tinkling shards: ~46 random short high pings spread over 0.05..0.65 s
    for k in range(46):
        t0 = rng.uniform(0.04, 0.66)
        f = rng.uniform(2300.0, 7200.0)
        amp = rng.uniform(0.25, 0.9) * (1.0 - t0 * 0.8)
        dec = rng.uniform(38.0, 95.0)
        s0 = int(t0 * SR)
        ln = int(min(0.09, dur - t0) * SR)
        for j in range(max(0, ln)):
            tt = j / SR
            out[s0 + j] += amp * (math.sin(2 * math.pi * f * tt) + 0.4 * math.sin(2 * math.pi * f * 1.51 * tt)) * math.exp(-tt * dec)
    # airy hiss bed
    for i in range(n):
        t = i / SR
        out[i] += hi[i] * 1.4 * math.exp(-t * 9.5) + band_noise(rng, 1, 0.1, 0.5)[0] * 0.0
    return out


def explosion():
    """v0.7.0 — car explosion: sub boom + fiery broadband blast + rumbling debris tail."""
    dur = 2.2
    n = int(SR * dur)
    rng = random.Random(271)
    nz = band_noise(rng, n, 0.015, 0.9)
    deep = lowpass_noise(rng, n, 0.028)
    out = []
    y_rumble = 0.0
    for i in range(n):
        t = i / SR
        attack = min(1.0, t / 0.004)
        # sub boom (pitch drop 72 -> 32 Hz)
        boom = math.sin(2 * math.pi * (72.0 * math.exp(-t * 1.4) + 22.0) * t) * 3.2 * math.exp(-t * 3.6)
        # blast: white-noise fireball with fast onset, long decay
        blast = nz[i] * 4.2 * math.exp(-t * 2.3) * (1.0 - math.exp(-t * 90.0))
        # low rumble tail
        y_rumble += 0.03 * (rng.uniform(-1.0, 1.0) - y_rumble)
        rumble = y_rumble * 26.0 * math.exp(-t * 1.2)
        # crackling debris after 0.25 s
        crackle = 0.0
        if t > 0.22 and rng.random() < 0.02 * math.exp(-t * 1.6):
            crackle = rng.uniform(-1.0, 1.0) * 2.4
        out.append(attack * (boom + blast + deep[i] * 16.0 * math.exp(-t * 2.8) + rumble + crackle))
    return out



def siren():
    """v0.9.0 — police siren wail loop (3.6 s = 2 x 1.8 s wails, 620 <-> 1320 Hz, phase-locked for a seamless loop)."""
    dur = 3.6
    n = int(SR * dur)
    wail = 1.8

    def render(scale):
        out = []
        phase = 0.0
        for i in range(n):
            t = i / SR
            u = (t % wail) / wail
            sweep = u * 2.0 if u < 0.5 else (1.0 - u) * 2.0
            sweep = sweep * sweep * (3.0 - 2.0 * sweep)
            f = (640.0 + 680.0 * sweep) * scale
            phase += 2.0 * math.pi * f / SR
            y = math.sin(phase) + 0.42 * math.sin(2.0 * phase) + 0.20 * math.sin(3.0 * phase)
            env = 0.62 + 0.38 * math.sin(math.pi * u)
            out.append(y * env)
        return out, phase

    # lock the accumulated phase to a whole number of cycles -> no click at the loop seam
    out, total_phase = render(1.0)
    cycles = max(1.0, round(total_phase / (2.0 * math.pi)))
    scale = cycles * 2.0 * math.pi / total_phase
    out, _ = render(scale)
    return out


def main():
    write_wav("footstep", footstep())
    write_wav("gunshot", gunshot())
    write_wav("shutter", shutter())
    write_wav("engine_loop", engine_loop())
    write_wav("heli_loop", heli_loop())
    amb, sr = city_ambient()
    write_wav("city_ambient", amb, sr)
    write_wav("ui_tap", ui_tap())
    write_wav("door_open", door_open())
    write_wav("door_close", door_close())
    write_wav("crash", crash())
    write_wav("glass_break", glass_break())
    write_wav("explosion", explosion())
    write_wav("siren", siren())
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".wav"))
    print(f"TOTAL {total:,} bytes ({total / 1024:.1f} KiB)")


if __name__ == "__main__":
    main()
