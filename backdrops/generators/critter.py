#!/usr/bin/env python3
"""A curious big-eyed critter (Baby-Yoda vibe): ears twitch, eyes dart, blinks.
2x -> 480x300."""
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 960, 600
FRAMES = 60
cv = Canvas(W, H)

SKIN = (170, 188, 150)
SKIN_DK = (120, 138, 104)
ROBE = (150, 130, 95)
ROBE_DK = (110, 94, 66)
INK = (20, 22, 24)

tpl = Canvas(W, H)
for y in range(H):
    t = y / H
    tpl.rect(0, y, W, y + 1, (int(14 + 8 * t), int(20 + 10 * t), int(22 + 10 * t)))
TEMPLATE = bytes(tpl.buf)

out = sys.stdout.buffer
for f in range(FRAMES):
    cv.load(TEMPLATE)
    t = f / FRAMES
    bob = math.sin(TWO_PI * t) * 8
    cx = W / 2
    cy = H * 0.47 + bob
    hr = 150

    # robe (body) below the head
    cv.oell(cx, cy + hr * 1.05, hr * 1.15, hr * 0.85, ROBE, ow=4)
    cv.ell(cx, cy + hr * 1.05, hr * 0.55, hr * 0.7, ROBE_DK)

    # ears (twitch)
    tw = 0.18 * math.sin(TWO_PI * t * 2)
    for sgn in (-1, 1):
        bx = cx + sgn * hr * 0.78
        by = cy - hr * 0.1
        tipx = cx + sgn * hr * (1.95 + 0.1 * math.cos(t))
        tipy = cy - hr * (0.55 + tw * sgn)
        cv.tline(bx, by, tipx, tipy, hr * 0.32, SKIN, ow=4)
        cv.line(bx, by, (bx + tipx) / 2, (by + tipy) / 2, hr * 0.12, SKIN_DK)

    # head
    cv.oell(cx, cy, hr, hr * 1.02, SKIN, ow=4)

    # eyes (big, dark, curious -> shine darts around); blink occasionally
    blink = (f % FRAMES) in (30, 31)
    lx = 0.16 * math.sin(TWO_PI * t)
    ly = 0.10 * math.sin(2 * TWO_PI * t)
    for sgn in (-1, 1):
        ex = cx + sgn * hr * 0.42
        ey = cy + hr * 0.05
        if blink:
            cv.line(ex - hr * 0.22, ey, ex + hr * 0.22, ey, hr * 0.07, SKIN_DK)
        else:
            cv.oell(ex, ey, hr * 0.27, hr * 0.30, INK, ow=3)
            cv.disk(ex + hr * lx + hr * 0.06, ey + hr * ly - hr * 0.08, hr * 0.07, (235, 240, 235))

    # nose + mouth
    cv.disk(cx, cy + hr * 0.34, hr * 0.05, SKIN_DK)
    cv.line(cx - hr * 0.12, cy + hr * 0.5, cx + hr * 0.12, cy + hr * 0.5, hr * 0.035, SKIN_DK)

    out.write(cv.to_bytes())
