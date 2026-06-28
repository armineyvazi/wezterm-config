#!/usr/bin/env python3
"""Conway's Game of Life on a toroidal grid. 2x -> 480x300.

Note: Life is not strictly periodic, so the loop is "good enough" rather than
perfectly seamless -- on a busy field the wrap is barely noticeable.
"""
import sys
import os
import random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas

W, H = 960, 600
CELL = 12
COLS, ROWS = W // CELL, H // CELL
FRAMES = 60
WARMUP = 14
random.seed(20)
cv = Canvas(W, H)

ALIVE = (90, 230, 130)
BORN = (200, 255, 200)
BG = (8, 12, 10)
GRID = (16, 24, 20)

grid = [1 if random.random() < 0.22 else 0 for _ in range(COLS * ROWS)]


def step(g):
    ng = [0] * (COLS * ROWS)
    for y in range(ROWS):
        for x in range(COLS):
            n = 0
            for dy in (-1, 0, 1):
                yy = (y + dy) % ROWS
                for dx in (-1, 0, 1):
                    if dx == 0 and dy == 0:
                        continue
                    n += g[yy * COLS + ((x + dx) % COLS)]
            i = y * COLS + x
            ng[i] = 1 if (n == 3 or (g[i] and n == 2)) else 0
    return ng


tpl = Canvas(W, H)
tpl.clear(BG)
for x in range(0, W, CELL):
    tpl.rect(x, 0, x + 1, H, GRID)
for y in range(0, H, CELL):
    tpl.rect(0, y, W, y + 1, GRID)
TEMPLATE = bytes(tpl.buf)

for _ in range(WARMUP):
    grid = step(grid)

out = sys.stdout.buffer
for f in range(FRAMES):
    prev = grid
    grid = step(grid)
    cv.load(TEMPLATE)
    for y in range(ROWS):
        for x in range(COLS):
            i = y * COLS + x
            if grid[i]:
                col = BORN if not prev[i] else ALIVE
                cv.rect(x * CELL + 1, y * CELL + 1, (x + 1) * CELL, (y + 1) * CELL, col)
    out.write(cv.to_bytes())
