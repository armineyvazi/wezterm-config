#!/usr/bin/env python3
"""Neural network with signals pulsing along edges. 2x -> 520x300."""
import sys
import os
import math
import random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 1040, 600
FRAMES = 48
random.seed(5)
cv = Canvas(W, H)

LAYERS = [4, 6, 7, 5]
NODE_C = (110, 235, 200)
EDGE_C = (40, 70, 80)
PULSE_C = (180, 255, 230)

nodes = []  # per layer: list of (x, y)
nx0, nx1 = W * 0.12, W * 0.88
for li, n in enumerate(LAYERS):
    x = nx0 + (nx1 - nx0) * (li / (len(LAYERS) - 1))
    col = []
    for i in range(n):
        y = H * (0.16 + 0.68 * (i / (n - 1 if n > 1 else 1)))
        col.append((x, y))
    nodes.append(col)

edges = []  # (x0,y0,x1,y1, phase, speed)
for li in range(len(LAYERS) - 1):
    for (x0, y0) in nodes[li]:
        for (x1, y1) in nodes[li + 1]:
            edges.append((x0, y0, x1, y1, random.random(), random.choice([1, 1, 2])))

tpl = Canvas(W, H)
tpl.clear((8, 10, 14))
for (x0, y0, x1, y1, ph, sp) in edges:
    tpl.line(x0, y0, x1, y1, 1.4, EDGE_C)
TEMPLATE = bytes(tpl.buf)

out = sys.stdout.buffer
for f in range(FRAMES):
    cv.load(TEMPLATE)
    t = f / FRAMES
    # traveling pulses
    for (x0, y0, x1, y1, ph, sp) in edges:
        p = ((t * sp) + ph) % 1.0
        cv.disk(x0 + (x1 - x0) * p, y0 + (y1 - y0) * p, 2.6, PULSE_C)
    # nodes (glow pulsing)
    for li, col in enumerate(nodes):
        for k, (x, y) in enumerate(col):
            glow = 0.55 + 0.45 * math.sin(TWO_PI * (t * 2 + (li * 0.2 + k * 0.12)))
            cv.disk_add(x, y, 16, scale_col((30, 90, 80), glow))
            cv.disk(x, y, 7, scale_col(NODE_C, 0.6 + 0.5 * glow))
            cv.disk(x, y, 3.2, (235, 255, 250))
    out.write(cv.to_bytes())
