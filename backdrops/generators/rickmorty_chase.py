#!/usr/bin/env python3
"""Rick & Morty running scene: Morty chases Rick toward a portal.

Stylized ORIGINAL characters (shapes only -- not show art). Rendered at 2x and
downscaled by ffmpeg (lanczos) for anti-aliased edges, with outlines, faces,
ground shadows, a glowing portal and a nebula sky. Seamless loop.

Pipe raw RGB24 frames to ffmpeg; see generators/README.md for the encode line.
"""
import sys
import math
import random

SS = 2  # supersample factor (ffmpeg downscales to W/SS x H/SS)
W, H = 640 * SS, 320 * SS
FPS = 24
FRAMES = 48
TWO_PI = 2.0 * math.pi
OW = 3 * SS  # outline thickness
random.seed(7)

WHITE = (242, 246, 246)
INK = (22, 22, 28)


def clampc(v):
    return 0 if v < 0 else (255 if v > 255 else int(v))


def scale_col(c, d):
    return (clampc(c[0] * d), clampc(c[1] * d), clampc(c[2] * d))


def set_px(buf, x, y, col):
    if 0 <= x < W and 0 <= y < H:
        j = (y * W + x) * 3
        buf[j] = col[0]
        buf[j + 1] = col[1]
        buf[j + 2] = col[2]


def add_px(buf, x, y, col):
    if 0 <= x < W and 0 <= y < H:
        j = (y * W + x) * 3
        buf[j] = clampc(buf[j] + col[0])
        buf[j + 1] = clampc(buf[j + 1] + col[1])
        buf[j + 2] = clampc(buf[j + 2] + col[2])


def disk(buf, cx, cy, r, col):
    r = max(1.0, r)
    r2 = r * r
    for y in range(max(0, int(cy - r)), min(H, int(cy + r) + 1)):
        dy = y - cy
        base = y * W
        for x in range(max(0, int(cx - r)), min(W, int(cx + r) + 1)):
            dx = x - cx
            if dx * dx + dy * dy <= r2:
                j = (base + x) * 3
                buf[j] = col[0]
                buf[j + 1] = col[1]
                buf[j + 2] = col[2]


def fill_ellipse(buf, ecx, ecy, a, b, col):
    a = max(1.0, a)
    b = max(1.0, b)
    a2 = a * a
    b2 = b * b
    for y in range(max(0, int(ecy - b)), min(H, int(ecy + b) + 1)):
        dyt = (y - ecy) ** 2 / b2
        base = y * W
        for x in range(max(0, int(ecx - a)), min(W, int(ecx + a) + 1)):
            if (x - ecx) ** 2 / a2 + dyt <= 1.0:
                j = (base + x) * 3
                buf[j] = col[0]
                buf[j + 1] = col[1]
                buf[j + 2] = col[2]


def oell(buf, ecx, ecy, a, b, col, ow=OW):
    fill_ellipse(buf, ecx, ecy, a + ow, b + ow, INK)
    fill_ellipse(buf, ecx, ecy, a, b, col)


def fill_rect(buf, x0, y0, x1, y1, col):
    for y in range(max(0, int(y0)), min(H, int(y1))):
        base = y * W
        for x in range(max(0, int(x0)), min(W, int(x1))):
            j = (base + x) * 3
            buf[j] = col[0]
            buf[j + 1] = col[1]
            buf[j + 2] = col[2]


def _line(buf, x0, y0, x1, y1, w, col):
    dist = math.hypot(x1 - x0, y1 - y0)
    n = max(2, int(dist / max(1.0, w * 0.35)))
    r = w * 0.5
    for k in range(n + 1):
        t = k / n
        disk(buf, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r, col)


def tline(buf, x0, y0, x1, y1, w, col, outline=True):
    if outline:
        _line(buf, x0, y0, x1, y1, w + 2 * OW, INK)
    _line(buf, x0, y0, x1, y1, w, col)


RICK = {
    'hair': (190, 220, 230), 'skin': (231, 199, 175), 'torso': (240, 242, 244),
    'arm': (240, 242, 244), 'pants': (118, 94, 72), 'shoe': (56, 56, 64),
}
MORTY = {
    'hair': (122, 88, 56), 'skin': (231, 199, 175), 'torso': (244, 208, 74),
    'arm': (231, 199, 175), 'pants': (72, 112, 172), 'shoe': (240, 242, 242),
}


def draw_eye(buf, cx, cy, r, look):
    oell(buf, cx, cy, r, r * 1.08, WHITE, ow=max(2, OW - 1))
    disk(buf, cx + look * r * 0.45, cy + r * 0.1, r * 0.42, INK)


def draw_runner(buf, px, base_y, s, phase, pal, style):
    a = TWO_PI * phase
    bob = -abs(math.sin(a)) * 4.0 * s / 1.5
    hipx = px
    hipy = base_y - 30 * s + bob
    shx = px + 2 * s
    shy = hipy - 26 * s
    headcx = shx + 3 * s
    headcy = shy - 12 * s
    headr = 9.5 * s
    sin = math.sin
    cos = math.cos

    # ground shadow
    fill_ellipse(buf, px + 2 * s, base_y + 1 * s, 16 * s, 3.2 * s, (14, 15, 26))

    # legs (back leg darker), then front leg
    for legphase, dk in ((a + math.pi, 0.74), (a, 1.0)):
        th = 0.58 * sin(legphase)
        bend = 1.0 * (0.5 - 0.5 * cos(legphase))
        sh = th - bend
        Lth = 15 * s
        Lsh = 15 * s
        kx = hipx + sin(th) * Lth
        ky = hipy + cos(th) * Lth
        fx = kx + sin(sh) * Lsh
        fy = ky + cos(sh) * Lsh
        legcol = scale_col(pal['pants'], dk)
        tline(buf, hipx, hipy, kx, ky, 5.5 * s, legcol)
        tline(buf, kx, ky, fx, fy, 4.8 * s, legcol)
        oell(buf, fx + 1.5 * s, fy + 0.5 * s, 4.4 * s, 2.4 * s, scale_col(pal['shoe'], dk), ow=max(2, OW - 1))

    # torso
    tline(buf, hipx, hipy, shx, shy, 12 * s, pal['torso'])
    if style == 'rick':
        oell(buf, (hipx + shx) / 2, hipy - 4 * s, 8 * s, 11 * s, pal['torso'])

    # back arm (darker), then front arm
    for armphase, dk in ((a, 0.74), (a + math.pi, 1.0)):
        ua = 0.6 * sin(armphase) + 0.15
        Lua = 11 * s
        Lfa = 10 * s
        ex = shx + sin(ua) * Lua
        ey = shy + cos(ua) * Lua
        fb = ua + 1.15
        hx = ex + sin(fb) * Lfa
        hy = ey + cos(fb) * Lfa
        armcol = scale_col(pal['arm'], dk)
        tline(buf, shx, shy, ex, ey, 4.8 * s, armcol)
        tline(buf, ex, ey, hx, hy, 4.2 * s, armcol)
        oell(buf, hx, hy, 2.8 * s, 2.8 * s, scale_col(pal['skin'], dk), ow=max(2, OW - 1))

    # head
    oell(buf, headcx, headcy, headr, headr * 1.06, pal['skin'])
    fill_ellipse(buf, headcx + headr * 0.92, headcy + 1 * s, 2.6 * s, 2.1 * s, pal['skin'])  # nose

    look = 1.0  # looking forward (toward portal)
    if style == 'rick':
        draw_eye(buf, headcx + headr * 0.50, headcy - 2.2 * s, 2.4 * s, look)
        draw_eye(buf, headcx - headr * 0.05, headcy - 2.4 * s, 2.1 * s, look)
        fill_rect(buf, headcx - headr * 0.2, headcy - 5.0 * s, headcx + headr * 0.95, headcy - 3.6 * s, INK)  # unibrow
        fill_ellipse(buf, headcx + headr * 0.45, headcy + 4.2 * s, 3.2 * s, 1.4 * s, (120, 60, 60))          # mouth
        # big pale-blue spiky hair
        fill_ellipse(buf, headcx - 1 * s, headcy - headr * 0.78, headr * 1.34, headr * 1.02, pal['hair'])
        for k in range(-3, 4):
            bx = headcx + k * headr * 0.38
            by = headcy - headr * 0.62
            tip_h = headr * (1.05 + 0.4 * (k % 2))
            tline(buf, bx, by, bx + k * 0.7 * s, by - tip_h, 2.6 * s, pal['hair'], outline=False)
    else:
        draw_eye(buf, headcx + headr * 0.48, headcy - 2.0 * s, 2.3 * s, look)
        draw_eye(buf, headcx - headr * 0.08, headcy - 2.2 * s, 2.0 * s, look)
        fill_ellipse(buf, headcx + headr * 0.42, headcy + 4.0 * s, 2.6 * s, 1.2 * s, (120, 60, 60))  # mouth
        # brown rounded hair cap
        fill_ellipse(buf, headcx - 0.5 * s, headcy - headr * 0.52, headr * 1.08, headr * 0.82, pal['hair'])
        fill_ellipse(buf, headcx - headr * 0.72, headcy - headr * 0.12, headr * 0.48, headr * 0.52, pal['hair'])


def draw_portal(buf, cx, cy, R, t):
    pulse = 1.0 + 0.06 * math.sin(TWO_PI * t)
    R = R * pulse
    R2 = R * R
    sin = math.sin
    atan2 = math.atan2
    for y in range(max(0, int(cy - R - 4)), min(H, int(cy + R + 4) + 1)):
        dy = y - cy
        base = y * W
        for x in range(max(0, int(cx - R - 4)), min(W, int(cx + R + 4) + 1)):
            dx = x - cx
            d2 = dx * dx + dy * dy
            if d2 > R2:
                continue
            r = math.sqrt(d2)
            th = atan2(dy, dx)
            sw = 0.5 + 0.5 * sin(6 * th + r * 0.08 - TWO_PI * t * 3)
            core = 1.0 - r / R
            bright = (0.35 + 0.65 * sw) * (0.4 + 0.7 * core)
            if bright > 1.0:
                bright = 1.0
            j = (base + x) * 3
            buf[j] = clampc(20 + 60 * bright)
            buf[j + 1] = clampc(70 + 185 * bright)
            buf[j + 2] = clampc(35 + 90 * bright)


# ---- static background template (built once) ----
STARS = [(random.randint(0, W - 1), random.randint(0, int(H * 0.76)), random.choice([1, 2]))
         for _ in range(110)]
GROUND_Y = int(H * 0.80)
DASH_D = 64 * SS

template = bytearray(W * H * 3)
for y in range(H):
    if y < GROUND_Y:
        t = y / GROUND_Y
        c = (int(10 + 10 * t), int(11 + 14 * t), int(28 + 26 * t))
    else:
        c = (24, 26, 44)
    row = y * W * 3
    r0, g0, b0 = c
    for x in range(W):
        j = row + x * 3
        template[j] = r0
        template[j + 1] = g0
        template[j + 2] = b0

# soft nebula blobs (purple + teal)
for (bx, by, br, bc) in (
    (W * 0.25, H * 0.30, H * 0.42, (26, 10, 34)),
    (W * 0.72, H * 0.22, H * 0.38, (8, 26, 34)),
):
    br2 = br * br
    for y in range(max(0, int(by - br)), min(GROUND_Y, int(by + br))):
        dy = y - by
        for x in range(max(0, int(bx - br)), min(W, int(bx + br))):
            dx = x - bx
            d2 = dx * dx + dy * dy
            if d2 < br2:
                f = 1.0 - math.sqrt(d2) / br
                add_px(template, x, y, (int(bc[0] * f), int(bc[1] * f), int(bc[2] * f)))

# ground top edge glow into template
for x in range(W):
    set_px(template, x, GROUND_Y, (62, 72, 112))
    set_px(template, x, GROUND_Y + 1, (62, 72, 112))

out = sys.stdout.buffer

for f in range(FRAMES):
    t = f / FRAMES
    buf = bytearray(template)

    # parallax stars (twinkle)
    for (sx, sy, layer) in STARS:
        x = int((sx - t * W * layer) % W)
        tw = 0.6 + 0.4 * math.sin(TWO_PI * (t * 3 + (sx * 0.013)))
        base = (150, 160, 195) if layer == 2 else (95, 105, 135)
        col = (int(base[0] * tw), int(base[1] * tw), int(base[2] * tw))
        set_px(buf, x, sy, col)
        if layer == 2:
            set_px(buf, x + 1, sy, col)
            set_px(buf, x, sy + 1, col)

    # ground dashes (scrolling)
    off = int(t * DASH_D)
    k = -1
    while k * DASH_D - off < W:
        dx = k * DASH_D - off
        fill_rect(buf, dx, GROUND_Y + 16 * SS, dx + 30 * SS, GROUND_Y + 20 * SS, (72, 80, 114))
        k += 1

    # motion streaks
    for sy in (int(H * 0.46), int(H * 0.55), int(H * 0.64)):
        sx = int((W - (t * W * 3) % W))
        for seg in range(0, W, 90 * SS):
            x = (sx + seg) % W
            fill_rect(buf, x, sy, x + 34 * SS, sy + 2 * SS, (66, 110, 130))

    base_y = int(H * 0.86)
    # portal on the right, Rick running toward it, Morty chasing behind
    draw_portal(buf, int(W * 0.86), base_y - 26 * SS, 30 * SS, t)
    draw_runner(buf, int(W * 0.60), base_y, 3.1, t, RICK, 'rick')
    draw_runner(buf, int(W * 0.32), base_y, 2.36, (t + 0.5) % 1.0, MORTY, 'morty')

    out.write(bytes(buf))

out.flush()
