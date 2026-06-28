"""Tiny software-rasterizer shared by the backdrop generators.

A Canvas wraps an RGB24 framebuffer (bytearray) and offers a handful of
drawing primitives. Generators render frame-by-frame and write
`canvas.to_bytes()` to stdout, which is piped into ffmpeg. Pure stdlib.
"""
import math

INK = (22, 22, 28)


def clampc(v):
    return 0 if v < 0 else (255 if v > 255 else int(v))


def scale_col(c, d):
    return (clampc(c[0] * d), clampc(c[1] * d), clampc(c[2] * d))


def lerp_col(a, b, t):
    return (clampc(a[0] + (b[0] - a[0]) * t),
            clampc(a[1] + (b[1] - a[1]) * t),
            clampc(a[2] + (b[2] - a[2]) * t))


class Canvas:
    def __init__(self, w, h):
        self.W = w
        self.H = h
        self.buf = bytearray(w * h * 3)

    def clear(self, col=(0, 0, 0)):
        self.buf[:] = bytes(col) * (self.W * self.H)

    def load(self, template):
        self.buf[:] = template

    def to_bytes(self):
        return bytes(self.buf)

    def px(self, x, y, col):
        x = int(x)
        y = int(y)
        if 0 <= x < self.W and 0 <= y < self.H:
            j = (y * self.W + x) * 3
            self.buf[j] = col[0]
            self.buf[j + 1] = col[1]
            self.buf[j + 2] = col[2]

    def add(self, x, y, col):
        x = int(x)
        y = int(y)
        if 0 <= x < self.W and 0 <= y < self.H:
            j = (y * self.W + x) * 3
            b = self.buf
            b[j] = clampc(b[j] + col[0])
            b[j + 1] = clampc(b[j + 1] + col[1])
            b[j + 2] = clampc(b[j + 2] + col[2])

    def disk(self, cx, cy, r, col):
        if r < 0.6:
            self.px(cx, cy, col)
            return
        W, H, buf = self.W, self.H, self.buf
        r2 = r * r
        for y in range(max(0, int(cy - r)), min(H, int(cy + r) + 1)):
            dy = y - cy
            row = y * W
            for x in range(max(0, int(cx - r)), min(W, int(cx + r) + 1)):
                dx = x - cx
                if dx * dx + dy * dy <= r2:
                    j = (row + x) * 3
                    buf[j] = col[0]
                    buf[j + 1] = col[1]
                    buf[j + 2] = col[2]

    def disk_add(self, cx, cy, r, col):
        W, H = self.W, self.H
        r2 = r * r
        for y in range(max(0, int(cy - r)), min(H, int(cy + r) + 1)):
            dy = y - cy
            for x in range(max(0, int(cx - r)), min(W, int(cx + r) + 1)):
                dx = x - cx
                d2 = dx * dx + dy * dy
                if d2 <= r2:
                    f = 1.0 - math.sqrt(d2) / r
                    self.add(x, y, (int(col[0] * f), int(col[1] * f), int(col[2] * f)))

    def ell(self, cx, cy, a, b, col):
        a = max(0.6, a)
        b = max(0.6, b)
        a2 = a * a
        b2 = b * b
        W, H, buf = self.W, self.H, self.buf
        for y in range(max(0, int(cy - b)), min(H, int(cy + b) + 1)):
            dyt = (y - cy) ** 2 / b2
            row = y * W
            for x in range(max(0, int(cx - a)), min(W, int(cx + a) + 1)):
                if (x - cx) ** 2 / a2 + dyt <= 1.0:
                    j = (row + x) * 3
                    buf[j] = col[0]
                    buf[j + 1] = col[1]
                    buf[j + 2] = col[2]

    def oell(self, cx, cy, a, b, col, ow=3, ink=INK):
        self.ell(cx, cy, a + ow, b + ow, ink)
        self.ell(cx, cy, a, b, col)

    def rect(self, x0, y0, x1, y1, col):
        W, H, buf = self.W, self.H, self.buf
        if x1 < x0:
            x0, x1 = x1, x0
        if y1 < y0:
            y0, y1 = y1, y0
        for y in range(max(0, int(y0)), min(H, int(y1))):
            row = y * W
            for x in range(max(0, int(x0)), min(W, int(x1))):
                j = (row + x) * 3
                buf[j] = col[0]
                buf[j + 1] = col[1]
                buf[j + 2] = col[2]

    def line(self, x0, y0, x1, y1, w, col):
        dist = math.hypot(x1 - x0, y1 - y0)
        n = max(2, int(dist / max(1.0, w * 0.35)))
        r = w * 0.5
        for k in range(n + 1):
            t = k / n
            self.disk(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r, col)

    def tline(self, x0, y0, x1, y1, w, col, ow=3, ink=INK):
        self.line(x0, y0, x1, y1, w + 2 * ow, ink)
        self.line(x0, y0, x1, y1, w, col)

    def ring(self, cx, cy, r, w, col):
        # thin circle outline of radius r
        steps = max(16, int(TWO_PI * r / 2))
        for i in range(steps):
            ang = TWO_PI * i / steps
            self.disk(cx + r * math.cos(ang), cy + r * math.sin(ang), w * 0.5, col)


TWO_PI = 2.0 * math.pi
