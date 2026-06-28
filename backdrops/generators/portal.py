#!/usr/bin/env python3
"""Rick & Morty style swirling green portal. Raw RGB24 frames to stdout."""
import sys
import math

W, H = 460, 288
FPS = 16
FRAMES = 48
cx, cy = W / 2.0, H / 2.0
MAXR = min(W, H) * 0.46
ARMS = 5
TWO_PI = 2.0 * math.pi

RAD = [0.0] * (W * H)
ANG = [0.0] * (W * H)
for y in range(H):
    for x in range(W):
        dx = x - cx
        dy = y - cy
        i = y * W + x
        RAD[i] = math.hypot(dx, dy)
        ANG[i] = math.atan2(dy, dx)

out = sys.stdout.buffer
sin = math.sin

for f in range(FRAMES):
    phase = TWO_PI * f / FRAMES
    buf = bytearray(W * H * 3)
    for i in range(W * H):
        r = RAD[i]
        if r > MAXR + 14:
            continue
        th = ANG[i]
        if r > MAXR:
            glow = 1.0 - (r - MAXR) / 14.0
            if glow > 0:
                j = i * 3
                buf[j] = int(60 * glow)
                buf[j + 1] = int(220 * glow)
                buf[j + 2] = int(90 * glow)
            continue
        s1 = sin(ARMS * th + r * 0.075 - phase * ARMS)
        s2 = sin(3.0 * th - r * 0.05 + phase * 3.0)
        v = (0.5 + 0.5 * s1) * (0.55 + 0.45 * (0.5 + 0.5 * s2))
        core = (MAXR - r) / MAXR
        bright = v * (0.25 + 0.85 * core)
        if bright > 1.0:
            bright = 1.0
        j = i * 3
        g = int(45 + 205 * bright)
        buf[j] = int(15 + 70 * bright * bright)
        buf[j + 1] = g if g < 256 else 255
        buf[j + 2] = int(35 + 95 * bright)
    out.write(bytes(buf))

out.flush()
