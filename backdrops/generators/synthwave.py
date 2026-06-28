#!/usr/bin/env python3
"""Synthwave: retro sun over a scrolling perspective grid. 2x -> 560x320."""
import sys
import os
import math
import random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, lerp_col

W, H = 1120, 640
FRAMES = 48
horizon = int(H * 0.52)
SKYTOP = (38, 10, 62)
SKYHZ = (252, 120, 150)
GROUND = (14, 5, 26)
SUNTOP = (255, 236, 120)
SUNBOT = (250, 90, 150)
GRID = (255, 70, 190)
random.seed(3)


def sky(y):
    return lerp_col(SKYTOP, SKYHZ, y / horizon)


cv = Canvas(W, H)
tpl = Canvas(W, H)
for y in range(horizon):
    tpl.rect(0, y, W, y + 1, sky(y))
tpl.rect(0, horizon, W, H, GROUND)
for _ in range(130):
    y = random.randint(0, horizon - 60)
    x = random.randint(0, W - 1)
    v = random.randint(120, 220)
    tpl.px(x, y, (v, v, v))

# sun with horizontal bands in its lower half
scx, scy = W / 2, horizon
R = H * 0.20
for yy in range(int(scy - R), int(scy + R)):
    dy = yy - scy
    hw2 = R * R - dy * dy
    if hw2 <= 0:
        continue
    hw = math.sqrt(hw2)
    frac = (yy - (scy - R)) / (2 * R)
    gap = (yy > scy - 0.18 * R) and (int(yy) % 16 < 6)
    col = sky(yy) if gap else lerp_col(SUNTOP, SUNBOT, frac)
    tpl.rect(scx - hw, yy, scx + hw, yy + 1, col)

# bright horizon line
tpl.rect(0, horizon - 1, W, horizon + 2, (255, 180, 200))

# static vertical grid lines converging to vanishing point
gx = -W
while gx < 2 * W:
    tpl.line(scx, horizon, gx, H, 1.6, scale_col(GRID, 0.5))
    gx += W / 12
TEMPLATE = bytes(tpl.buf)

out = sys.stdout.buffer
N = 14
for f in range(FRAMES):
    cv.load(TEMPLATE)
    p = f / FRAMES
    for i in range(N):
        frac = (i + p) / N
        y = horizon + (H - horizon) * frac * frac
        cv.rect(0, y, W, y + 2.4, scale_col(GRID, 0.3 + 0.7 * frac))
    out.write(cv.to_bytes())
