#!/usr/bin/env python3
"""Chess board with a queen sliding a file (strategy loop). 2x -> 420x420."""
import sys
import os
import math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _gfx import Canvas, scale_col, TWO_PI

W, H = 840, 840
SQ = W / 8
FRAMES = 48
LIGHT = (236, 224, 198)
DARK = (98, 118, 88)
WP = (240, 238, 230)
BP = (44, 46, 54)
INK = (18, 18, 24)
MOVE = (120, 220, 120)
cv = Canvas(W, H)

tpl = Canvas(W, H)
for r in range(8):
    for c in range(8):
        tpl.rect(c * SQ, r * SQ, (c + 1) * SQ, (r + 1) * SQ, LIGHT if (r + c) % 2 == 0 else DARK)
TEMPLATE = bytes(tpl.buf)


def orect(x0, y0, x1, y1, col, ow=3):
    cv.rect(x0 - ow, y0 - ow, x1 + ow, y1 + ow, INK)
    cv.rect(x0, y0, x1, y1, col)


def base(cx, by, w, col):
    cv.oell(cx, by - 0.05 * SQ, w, w * 0.32, col, ow=3)


def pawn(cx, by, col):
    base(cx, by, 0.26 * SQ, col)
    cv.tline(cx, by - 0.10 * SQ, cx, by - 0.36 * SQ, 0.16 * SQ, col, ow=3)
    cv.oell(cx, by - 0.46 * SQ, 0.16 * SQ, 0.16 * SQ, col, ow=3)


def rook(cx, by, col):
    base(cx, by, 0.30 * SQ, col)
    orect(cx - 0.20 * SQ, by - 0.46 * SQ, cx + 0.20 * SQ, by - 0.12 * SQ, col)
    orect(cx - 0.26 * SQ, by - 0.56 * SQ, cx + 0.26 * SQ, by - 0.46 * SQ, col)
    for dx in (-0.20, 0.0, 0.20):
        orect(cx + dx * SQ - 0.05 * SQ, by - 0.64 * SQ, cx + dx * SQ + 0.05 * SQ, by - 0.56 * SQ, col)


def bishop(cx, by, col):
    base(cx, by, 0.28 * SQ, col)
    cv.oell(cx, by - 0.30 * SQ, 0.16 * SQ, 0.26 * SQ, col, ow=3)
    cv.oell(cx, by - 0.56 * SQ, 0.10 * SQ, 0.12 * SQ, col, ow=3)
    cv.disk(cx, by - 0.66 * SQ, 0.05 * SQ, col)


def king(cx, by, col):
    base(cx, by, 0.30 * SQ, col)
    cv.tline(cx, by - 0.12 * SQ, cx, by - 0.50 * SQ, 0.20 * SQ, col, ow=3)
    cv.oell(cx, by - 0.54 * SQ, 0.16 * SQ, 0.14 * SQ, col, ow=3)
    orect(cx - 0.045 * SQ, by - 0.78 * SQ, cx + 0.045 * SQ, by - 0.58 * SQ, col)
    orect(cx - 0.12 * SQ, by - 0.72 * SQ, cx + 0.12 * SQ, by - 0.64 * SQ, col)


def queen(cx, by, col):
    base(cx, by, 0.30 * SQ, col)
    cv.tline(cx, by - 0.12 * SQ, cx, by - 0.46 * SQ, 0.20 * SQ, col, ow=3)
    cv.oell(cx, by - 0.52 * SQ, 0.20 * SQ, 0.10 * SQ, col, ow=3)
    for dx in (-0.16, -0.08, 0.0, 0.08, 0.16):
        cv.disk(cx + dx * SQ, by - 0.62 * SQ, 0.045 * SQ, col)


def cxby(c, r):
    return (c + 0.5) * SQ, (r + 1) * SQ - 0.08 * SQ


# static position (col, row, piece, side)
STATIC = [
    (0, 7, rook, WP), (2, 7, bishop, WP), (4, 7, king, WP),
    (1, 6, pawn, WP), (5, 6, pawn, WP),
    (0, 0, rook, BP), (4, 0, king, BP), (4, 1, pawn, BP),
]

out = sys.stdout.buffer
for f in range(FRAMES):
    cv.load(TEMPLATE)
    t = f / FRAMES
    tw = abs(((t * 2) % 2) - 1)  # 0 -> 1 -> 0 (seamless)
    q_row = 7 - 4 * tw           # slides file d from row7 to row3
    q_col = 3

    # move-indicator dots on the file
    pulse = 0.5 + 0.5 * math.sin(TWO_PI * t * 2)
    for r in range(3, 8):
        dx, dy = cxby(q_col, r)
        cv.disk(dx, dy - 0.35 * SQ, 0.08 * SQ, scale_col(MOVE, 0.4 + 0.6 * pulse))

    for (c, r, fn, side) in STATIC:
        x, y = cxby(c, r)
        fn(x, y, side)

    qx, qy = cxby(q_col, q_row)
    cv.disk(qx, qy - 0.3 * SQ, 0.42 * SQ, scale_col(MOVE, 0.25))  # selection glow
    queen(qx, qy, WP)
    out.write(cv.to_bytes())
