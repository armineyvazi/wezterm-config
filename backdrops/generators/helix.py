#!/usr/bin/env python3
"""Rotating DNA double helix. Rendered 2x; ffmpeg downscales to 420x360."""
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 840, 720
FRAMES = 60
cv = Canvas(W, H)
cx = W / 2
amp = W * 0.26
CYAN = (90, 220, 235)
MAG = (235, 110, 200)
RUNG = (185, 205, 215)
STEP = 7

tpl = Canvas(W, H)
for y in range(H):
    g = (0.5 - abs(y / H - 0.5)) * 2.0
    tpl.rect(0, y, W, y + 1, (int(8 + 8 * g), 9, int(16 + 18 * g)))
TEMPLATE = bytes(tpl.buf)

out = sys.stdout.buffer
for f in range(FRAMES):
    cv.load(TEMPLATE)
    ph = TWO_PI * f / FRAMES
    y = 0
    while y < H:
        ang = y * 0.05 + ph
        x1 = cx + amp * math.sin(ang)
        x2 = cx + amp * math.sin(ang + math.pi)
        zr = (math.cos(ang) + math.cos(ang + math.pi)) * 0.5
        cv.line(x1, y, x2, y, 2.4, scale_col(RUNG, 0.28 + 0.4 * (zr * 0.5 + 0.5)))
        y += STEP * 3
    y = 0
    while y < H:
        ang = y * 0.05 + ph
        for off, col in ((0.0, CYAN), (math.pi, MAG)):
            a = ang + off
            x = cx + amp * math.sin(a)
            depth = math.cos(a) * 0.5 + 0.5
            cv.disk(x, y, 2.0 + 3.4 * depth, scale_col(col, 0.4 + 0.6 * depth))
        y += STEP
    out.write(cv.to_bytes())
