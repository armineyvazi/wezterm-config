#!/usr/bin/env python3
"""Solar system: planets orbiting a glowing sun. 2x -> 480x300."""
import sys
import os
import math
import random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 960, 600
FRAMES = 60
cx, cy = W / 2, H / 2
TILT = 0.62  # vertical squash for a tilted-orbit look
random.seed(11)

# (orbit radius, revolutions per loop, planet radius, color)
PLANETS = [
    (95, 5, 8, (130, 175, 255)),
    (160, 3, 12, (235, 150, 90)),
    (230, 2, 10, (170, 225, 150)),
    (310, 1, 16, (200, 170, 240)),
]

cv = Canvas(W, H)
tpl = Canvas(W, H)
tpl.clear((6, 7, 16))
for _ in range(200):
    x = random.randint(0, W - 1)
    y = random.randint(0, H - 1)
    v = random.randint(40, 150)
    tpl.px(x, y, (v, v, int(v * 1.1)))
# faint orbit ellipses
for (R, k, pr, col) in PLANETS:
    n = int(R * 1.2)
    for i in range(n):
        ang = TWO_PI * i / n
        tpl.px(cx + R * math.cos(ang), cy + R * TILT * math.sin(ang), (40, 44, 64))
TEMPLATE = bytes(tpl.buf)

out = sys.stdout.buffer
for f in range(FRAMES):
    cv.load(TEMPLATE)
    t = f / FRAMES
    # sun
    cv.disk_add(cx, cy, 70, (70, 55, 18))
    cv.disk(cx, cy, 30, (255, 235, 130))
    cv.disk(cx, cy, 22, (255, 248, 200))
    # planets (sorted so far ones draw first)
    order = sorted(range(len(PLANETS)), key=lambda i: math.sin(TWO_PI * t * PLANETS[i][1]))
    for i in order:
        R, k, pr, col = PLANETS[i]
        ang = TWO_PI * t * k
        px = cx + R * math.cos(ang)
        py = cy + R * TILT * math.sin(ang)
        depth = (math.sin(ang) * 0.5 + 0.5)
        cv.disk(px, py, pr, scale_col(col, 0.55 + 0.45 * depth))
        cv.disk(px - pr * 0.3, py - pr * 0.3, pr * 0.4, scale_col(col, 0.9 + 0.4 * depth))
        if i == 2:  # a moon
            ma = TWO_PI * t * 8
            cv.disk(px + 22 * math.cos(ma), py + 14 * math.sin(ma), 4, (210, 210, 220))
    out.write(cv.to_bytes())
