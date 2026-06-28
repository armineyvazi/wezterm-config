#!/usr/bin/env python3
"""Rotating Rust-style gear logo with an 'R'. Raw RGB24 frames to stdout."""
import sys
import math

W, H = 460, 288
FPS = 16
FRAMES = 48
cx, cy = W / 2.0, H / 2.0
MAXR = min(W, H) * 0.44
TEETH = 9
TWO_PI = 2.0 * math.pi

BODY = MAXR * 0.74
HUB = MAXR * 0.40
TOOTH_OUT = MAXR

OR = (222, 93, 51)
OR_DK = (150, 55, 28)
INK = (32, 16, 12)

RAD = [0.0] * (W * H)
ANG = [0.0] * (W * H)
for y in range(H):
    for x in range(W):
        dx = x - cx
        dy = y - cy
        i = y * W + x
        RAD[i] = math.hypot(dx, dy)
        ANG[i] = math.atan2(dy, dx)

R_GLYPH = [
    "XXXX.",
    "X...X",
    "X...X",
    "XXXX.",
    "X.X..",
    "X..X.",
    "X...X",
]

out = sys.stdout.buffer
floor = math.floor

for f in range(FRAMES):
    rot = TWO_PI * f / FRAMES
    buf = bytearray(W * H * 3)

    for i in range(W * H):
        r = RAD[i]
        if r > TOOTH_OUT + 2:
            continue
        th = ANG[i]
        frac = (th - rot) * TEETH / TWO_PI
        tf = frac - floor(frac)
        outer = BODY + (TOOTH_OUT - BODY) * (1.0 if tf < 0.5 else 0.0)
        if r > outer:
            continue
        if r < HUB * 0.30:
            continue
        shade = 0.72 + 0.28 * (1.0 - r / TOOTH_OUT)
        edge = (r > outer - 3.0) or (TEETH and (tf < 0.5) and (abs(tf - 0.25) > 0.22) and r > BODY)
        col = OR_DK if edge else OR
        j = i * 3
        buf[j] = int(col[0] * shade)
        buf[j + 1] = int(col[1] * shade)
        buf[j + 2] = int(col[2] * shade)

    s = max(4, int(MAXR * 0.11))
    gx0 = cx - 2.5 * s
    gy0 = cy - 3.5 * s
    for gy, row in enumerate(R_GLYPH):
        for gx, ch in enumerate(row):
            if ch != 'X':
                continue
            px0 = int(gx0 + gx * s)
            py0 = int(gy0 + gy * s)
            for yy in range(py0, py0 + s):
                if yy < 0 or yy >= H:
                    continue
                base = yy * W
                for xx in range(px0, px0 + s):
                    if xx < 0 or xx >= W:
                        continue
                    j = (base + xx) * 3
                    buf[j] = INK[0]
                    buf[j + 1] = INK[1]
                    buf[j + 2] = INK[2]

    out.write(bytes(buf))

out.flush()
