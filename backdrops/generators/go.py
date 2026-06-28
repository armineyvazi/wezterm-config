#!/usr/bin/env python3
"""Cute Go gopher mascot with blinking/darting eyes. Raw RGB24 frames."""
import sys
import math

W, H = 460, 288
FPS = 16
FRAMES = 48
TWO_PI = 2.0 * math.pi

BODY = (125, 211, 233)
OUTLINE = (40, 95, 115)
WHITE = (245, 248, 248)
INK = (28, 30, 32)
TOOTH = (250, 250, 245)
NOSE = (30, 32, 34)

cx0 = W / 2.0


def fill_ellipse(buf, ecx, ecy, a, b, color):
    a2 = a * a
    b2 = b * b
    y0 = max(0, int(ecy - b))
    y1 = min(H - 1, int(ecy + b))
    x_lo = max(0, int(ecx - a))
    x_hi = min(W - 1, int(ecx + a))
    r0, g0, b0 = color
    for y in range(y0, y1 + 1):
        dy = y - ecy
        dyt = dy * dy / b2
        base = y * W
        for x in range(x_lo, x_hi + 1):
            dx = x - ecx
            if dx * dx / a2 + dyt <= 1.0:
                j = (base + x) * 3
                buf[j] = r0
                buf[j + 1] = g0
                buf[j + 2] = b0


def fill_rect(buf, x0, y0, x1, y1, color):
    r0, g0, b0 = color
    for y in range(max(0, int(y0)), min(H, int(y1))):
        base = y * W
        for x in range(max(0, int(x0)), min(W, int(x1))):
            j = (base + x) * 3
            buf[j] = r0
            buf[j + 1] = g0
            buf[j + 2] = b0


def outlined_ellipse(buf, ecx, ecy, a, b, color, ow=3):
    fill_ellipse(buf, ecx, ecy, a + ow, b + ow, OUTLINE)
    fill_ellipse(buf, ecx, ecy, a, b, color)


S = H * 0.40
out = sys.stdout.buffer

for f in range(FRAMES):
    t = f / FRAMES
    bob = math.sin(TWO_PI * t) * 5.0
    cy = H / 2.0 + bob
    buf = bytearray(W * H * 3)

    outlined_ellipse(buf, cx0 - 0.62 * S, cy - 0.92 * S, 0.26 * S, 0.30 * S, BODY)
    outlined_ellipse(buf, cx0 + 0.62 * S, cy - 0.92 * S, 0.26 * S, 0.30 * S, BODY)
    outlined_ellipse(buf, cx0, cy, 0.95 * S, 1.02 * S, BODY)

    eye_dx = 0.34 * S
    eye_y = cy - 0.22 * S
    eye_r = 0.34 * S
    blink = (f % FRAMES) in (22, 23)
    for sgn in (-1, 1):
        ecx = cx0 + sgn * eye_dx
        if blink:
            fill_rect(buf, ecx - eye_r * 0.7, eye_y - 2, ecx + eye_r * 0.7, eye_y + 2, INK)
        else:
            outlined_ellipse(buf, ecx, eye_y, eye_r, eye_r, WHITE, ow=2)
            pupx = 0.11 * S * math.sin(TWO_PI * t)
            pupy = 0.06 * S * math.sin(2 * TWO_PI * t)
            fill_ellipse(buf, ecx + pupx, eye_y + pupy, 0.15 * S, 0.15 * S, INK)

    fill_ellipse(buf, cx0, cy + 0.42 * S, 0.40 * S, 0.27 * S, WHITE)
    fill_ellipse(buf, cx0, cy + 0.27 * S, 0.10 * S, 0.075 * S, NOSE)
    tw = 0.085 * S
    th0 = cy + 0.40 * S
    th1 = cy + 0.60 * S
    fill_rect(buf, cx0 - tw - 2, th0, cx0 - 2, th1, OUTLINE)
    fill_rect(buf, cx0 - tw, th0, cx0 - 3, th1 - 1, TOOTH)
    fill_rect(buf, cx0 + 2, th0, cx0 + tw + 2, th1, OUTLINE)
    fill_rect(buf, cx0 + 3, th0, cx0 + tw + 1, th1 - 1, TOOTH)

    out.write(bytes(buf))

out.flush()
