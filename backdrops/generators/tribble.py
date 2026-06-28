#!/usr/bin/env python3
"""Fuzzy tribbles wiggling, with a little one budding (multiplying). 2x -> 480x300."""
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 960, 600
FRAMES = 60
cv = Canvas(W, H)

tpl = Canvas(W, H)
for y in range(H):
    t = y / H
    tpl.rect(0, y, W, y + 1, (int(22 + 12 * t), int(15 + 7 * t), int(12 + 5 * t)))
tpl.rect(0, int(H * 0.82), W, H, (32, 23, 18))
TEMPLATE = bytes(tpl.buf)


def tribble(cx, cy, R, fur, phase, t, eyes=True):
    b = math.sin(TWO_PI * t + phase)
    rx = R * (1 + 0.07 * b)
    ry = R * (1 - 0.06 * b)
    N = 80
    for i in range(N):
        ang = TWO_PI * i / N
        a = ang + 0.18 * math.sin(phase + i * 0.5 + TWO_PI * t * 2)
        ca, sa = math.cos(a), math.sin(a)
        ex = cx + ca * rx
        ey = cy + sa * ry
        L = R * (0.20 + 0.12 * abs(math.sin(i * 1.3 + TWO_PI * t)))
        cv.line(ex, ey, cx + ca * (rx + L), cy + sa * (ry + L), 3.0, scale_col(fur, 0.65))
    cv.oell(cx, cy, rx, ry, fur, ow=2)
    cv.ell(cx - rx * 0.32, cy - ry * 0.35, rx * 0.4, ry * 0.3, scale_col(fur, 1.28))
    if eyes:
        for sgn in (-1, 1):
            ex = cx + sgn * rx * 0.28
            ey = cy - ry * 0.12
            cv.disk(ex, ey, R * 0.10, (20, 18, 16))
            cv.disk(ex - R * 0.03, ey - R * 0.03, R * 0.04, (235, 235, 235))


out = sys.stdout.buffer
base = H * 0.60
for f in range(FRAMES):
    cv.load(TEMPLATE)
    t = f / FRAMES
    tribble(W * 0.60, base + 20, 120, (125, 80, 46), 1.7, t)
    tribble(W * 0.33, base, 95, (150, 98, 58), 0.0, t)
    tribble(W * 0.80, base - 8, 80, (172, 126, 82), 3.4, t)
    g = 0.5 - 0.5 * math.cos(TWO_PI * t)  # baby grows then shrinks => seamless
    tribble(W * 0.47, base + 64, 18 + 46 * g, (140, 92, 54), 2.5, t)
    out.write(cv.to_bytes())
