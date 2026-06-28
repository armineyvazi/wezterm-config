#!/usr/bin/env python3
"""Generate raw RGB24 frames of a Matrix digital-rain animation to stdout.

Designed to be piped into ffmpeg for GIF encoding. No third-party deps.
"""
import sys
import random

random.seed(1337)

CELL_W, CELL_H = 10, 14
COLS, ROWS = 96, 42
W, H = COLS * CELL_W, ROWS * CELL_H
FPS = 14
SECONDS = 8
FRAMES = FPS * SECONDS

GLYPHS = []
for _ in range(28):
    pts = [(gx, gy) for gy in range(7) for gx in range(5) if random.random() < 0.55]
    GLYPHS.append(pts)


class Column:
    __slots__ = ("y", "speed", "trail")

    def __init__(self):
        self.reset(initial=True)

    def reset(self, initial=False):
        self.speed = random.uniform(0.20, 0.85)
        self.trail = random.randint(7, 24)
        self.y = random.uniform(-ROWS, ROWS) if initial else -random.uniform(0, ROWS * 0.4)


cols = [Column() for _ in range(COLS)]


def draw_glyph(buf, cx, cy, pat, r, g, b):
    x0 = cx * CELL_W
    y0 = cy * CELL_H
    for (gx, gy) in pat:
        for oy in range(2):
            py = y0 + gy * 2 + oy
            if py < 0 or py >= H:
                continue
            base = (py * W + x0 + gx * 2) * 3
            for ox in range(2):
                idx = base + ox * 3
                buf[idx] = r
                buf[idx + 1] = g
                buf[idx + 2] = b


out = sys.stdout.buffer
ng = len(GLYPHS)

for f in range(FRAMES):
    buf = bytearray(W * H * 3)
    for c, col in enumerate(cols):
        head = int(col.y)
        trail = col.trail
        for k in range(trail + 1):
            row = head - k
            if row < 0 or row >= ROWS:
                continue
            if k == 0:
                r, g, b = 200, 255, 205
                pat = GLYPHS[random.randrange(ng)]
            else:
                inten = 1.0 - (k / (trail + 1))
                g = int(40 + 200 * inten)
                r = int(g * 0.12)
                b = int(g * 0.22)
                pat = GLYPHS[(c * 7 + row * 13) % ng]
            draw_glyph(buf, c, row, pat, r, g, b)
        col.y += col.speed
        if (col.y - col.trail) > ROWS:
            col.reset()
    out.write(bytes(buf))

out.flush()
