"""生成单人祝福的像素风图标（32x32 逻辑像素，放大 4 倍 = 128x128 PNG）。"""
import os
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icons", "solo")
S = 32
K = 4

BG = (34, 29, 58)
EDGE = (74, 66, 112)
GOLD = (242, 193, 78)
GOLD_D = (176, 132, 42)
WHITE = (242, 246, 255)
WHITE_D = (190, 196, 214)
BLUE = (127, 182, 255)
BLUE_D = (58, 96, 158)
RED = (255, 143, 127)
RED_D = (176, 74, 62)
GREEN = (143, 230, 176)
GREEN_D = (60, 140, 96)
PURPLE = (181, 140, 255)
PURPLE_D = (108, 78, 168)
GRAY = (154, 160, 181)
GRAY_D = (96, 101, 122)
BROWN = (201, 138, 75)
BROWN_D = (140, 90, 44)
DARK = (24, 21, 40)


def new_tile():
    img = Image.new("RGB", (S, S), BG)
    px = img.load()
    # 边框
    for i in range(S):
        px[i, 0] = EDGE
        px[i, 1] = EDGE
        px[i, S - 1] = EDGE
        px[i, S - 2] = EDGE
        px[0, i] = EDGE
        px[1, i] = EDGE
        px[S - 1, i] = EDGE
        px[S - 2, i] = EDGE
    # 内阴影（右下）
    for i in range(2, S - 2):
        px[i, S - 3] = (26, 22, 44)
    return img


def rect(px, x, y, w, h, c):
    for i in range(x, x + w):
        for j in range(y, y + h):
            if 0 <= i < S and 0 <= j < S:
                px[i, j] = c


def frame(px, x, y, w, h, fill, border):
    rect(px, x, y, w, h, border)
    rect(px, x + 1, y + 1, w - 2, h - 2, fill)


def disc(px, cx, cy, r, c):
    for i in range(S):
        for j in range(S):
            if (i - cx) ** 2 + (j - cy) ** 2 <= r * r:
                px[i, j] = c


def ring(px, cx, cy, r, c, thick=1):
    for i in range(S):
        for j in range(S):
            d = ((i - cx) ** 2 + (j - cy) ** 2) ** 0.5
            if r - thick <= d <= r:
                px[i, j] = c


def line(px, x0, y0, x1, y1, c, thick=1):
    dx, dy = abs(x1 - x0), abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx - dy
    x, y = x0, y0
    while True:
        for ox in range(thick):
            for oy in range(thick):
                if 0 <= x + ox < S and 0 <= y + oy < S:
                    px[x + ox, y + oy] = c
        if x == x1 and y == y1:
            break
        e2 = 2 * err
        if e2 > -dy:
            err -= dy
            x += sx
        if e2 < dx:
            err += dx
            y += sy


def poly(px, points, c):
    # 扫描线填充
    ys = [p[1] for p in points]
    for y in range(int(min(ys)), int(max(ys)) + 1):
        xs = []
        for i in range(len(points)):
            x1, y1 = points[i]
            x2, y2 = points[(i + 1) % len(points)]
            if y1 == y2:
                continue
            if min(y1, y2) <= y < max(y1, y2):
                xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
        xs.sort()
        for k in range(0, len(xs) - 1, 2):
            for x in range(int(xs[k]), int(xs[k + 1]) + 1):
                if 0 <= x < S and 0 <= y < S:
                    px[x, y] = c


def star(px, cx, cy, outer, inner, c):
    import math
    pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = outer if i % 2 == 0 else inner
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    poly(px, pts, c)


def heart(px, cx, cy, c):
    disc(px, cx - 4, cy - 2, 5, c)
    disc(px, cx + 4, cy - 2, 5, c)
    poly(px, [(cx - 8, cy), (cx + 8, cy), (cx, cy + 10)], c)


def shield(px, fill, border, cx=16, top=7, bottom=26, half=9):
    rows = []
    for y in range(top, bottom + 1):
        t = (y - top) / (bottom - top)
        w = int(round(half * (1.0 - t * 0.75)))
        rows.append((y, w))
    for y, w in rows:
        for x in range(cx - w, cx + w + 1):
            if 0 <= x < S:
                px[x, y] = fill
    # 边框
    for y, w in rows:
        for x in (cx - w, cx + w):
            if 0 <= x < S:
                px[x, y] = border
    y_last, w_last = rows[-1]
    for x in range(cx - w_last, cx + w_last + 1):
        if 0 <= x < S:
            px[x, y_last] = border


def card(px, x, y, w, h, fill=WHITE, border=WHITE_D):
    frame(px, x, y, w, h, fill, border)


def arrow_head(px, x, y, dx, dy, c):
    # 简易箭头：朝 dx/dy 的三像素三角
    if dx > 0:
        px[x, y] = c
        px[x - 1, y - 1] = c
        px[x - 1, y + 1] = c
    elif dx < 0:
        px[x, y] = c
        px[x + 1, y - 1] = c
        px[x + 1, y + 1] = c
    elif dy > 0:
        px[x, y] = c
        px[x - 1, y - 1] = c
        px[x + 1, y - 1] = c
    else:
        px[x, y] = c
        px[x - 1, y + 1] = c
        px[x + 1, y + 1] = c


ICONS = {}


def icon(name):
    def deco(fn):
        ICONS[name] = fn
        return fn
    return deco


@icon("supply")
def _(px):
    frame(px, 7, 11, 18, 14, BROWN, BROWN_D)
    for x in range(7, 25):
        px[x, 15] = BROWN_D
    rect(px, 15, 12, 2, 12, GOLD)
    rect(px, 11, 17, 10, 2, GOLD)


@icon("start1")
def _(px):
    card(px, 10, 6, 12, 20)
    rect(px, 12, 8, 8, 2, (200, 205, 220))
    disc(px, 16, 16, 3, GOLD)


@icon("start2")
def _(px):
    card(px, 10, 6, 12, 20)
    rect(px, 12, 8, 8, 2, (200, 205, 220))
    disc(px, 13, 15, 2, GOLD)
    disc(px, 19, 15, 2, GOLD)
    rect(px, 12, 20, 8, 2, GOLD_D)


@icon("start3")
def _(px):
    card(px, 10, 6, 12, 20)
    rect(px, 12, 8, 8, 2, (200, 205, 220))
    disc(px, 13, 14, 2, GOLD)
    disc(px, 19, 14, 2, GOLD)
    disc(px, 16, 20, 2, GOLD)


@icon("hoard")
def _(px):
    frame(px, 6, 18, 20, 7, GOLD, GOLD_D)
    frame(px, 9, 12, 14, 6, GOLD, GOLD_D)
    frame(px, 12, 7, 8, 5, GOLD, GOLD_D)


@icon("reinforce")
def _(px):
    shield(px, BLUE, BLUE_D)
    rect(px, 15, 12, 2, 10, GOLD)
    rect(px, 11, 16, 10, 2, GOLD)


@icon("foresight")
def _(px):
    for i in range(S):
        for j in range(S):
            if ((i - 16) / 11.0) ** 2 + ((j - 16) / 7.0) ** 2 <= 1.0:
                px[i, j] = WHITE
    disc(px, 16, 16, 4, BLUE)
    disc(px, 16, 16, 2, DARK)
    px[14, 14] = WHITE


@icon("recycle")
def _(px):
    ring(px, 16, 16, 9, GREEN, 2)
    rect(px, 14, 5, 5, 5, BG)
    rect(px, 14, 22, 5, 5, BG)
    arrow_head(px, 22, 9, 1, -1, GREEN)
    arrow_head(px, 10, 23, -1, 1, GREEN)


@icon("combo")
def _(px):
    poly(px, [(18, 5), (10, 17), (15, 17), (13, 27), (23, 13), (17, 13)], GOLD)
    poly(px, [(18, 7), (13, 16), (16, 16), (15, 22), (20, 14), (17, 14)], (255, 228, 150))


@icon("precision")
def _(px):
    ring(px, 16, 16, 9, WHITE, 1)
    ring(px, 16, 16, 4, WHITE, 1)
    rect(px, 15, 6, 2, 6, RED)
    rect(px, 15, 20, 2, 6, RED)
    rect(px, 6, 15, 6, 2, RED)
    rect(px, 20, 15, 6, 2, RED)
    disc(px, 16, 16, 1, RED)


@icon("perfect")
def _(px):
    star(px, 16, 16, 10, 4, GOLD)
    star(px, 16, 16, 5, 2, (255, 228, 150))


@icon("greed")
def _(px):
    disc(px, 16, 16, 9, GOLD_D)
    disc(px, 16, 16, 8, GOLD)
    rect(px, 15, 10, 2, 12, GOLD_D)
    line(px, 12, 13, 16, 17, GOLD_D, 1)
    line(px, 20, 13, 16, 17, GOLD_D, 1)
    rect(px, 12, 21, 8, 2, GOLD_D)


@icon("steady")
def _(px):
    frame(px, 6, 9, 12, 9, GRAY, GRAY_D)
    rect(px, 10, 12, 8, 4, BG)
    frame(px, 14, 15, 12, 9, GRAY, GRAY_D)
    rect(px, 14, 17, 8, 4, BG)


@icon("revenge")
def _(px):
    line(px, 8, 24, 23, 8, WHITE, 2)
    line(px, 24, 24, 9, 8, WHITE, 2)
    rect(px, 6, 22, 4, 4, GOLD)
    rect(px, 22, 22, 4, 4, GOLD)
    disc(px, 16, 16, 2, RED)


@icon("redraw")
def _(px):
    card(px, 6, 9, 12, 16)
    card(px, 14, 12, 12, 16)
    ring(px, 16, 18, 12, GREEN, 2)
    arrow_head(px, 27, 12, 1, -1, GREEN)


@icon("glove")
def _(px):
    rect(px, 9, 12, 14, 12, BLUE)
    rect(px, 9, 12, 3, 12, BLUE_D)
    rect(px, 12, 7, 3, 6, BLUE)
    rect(px, 16, 6, 3, 7, BLUE)
    rect(px, 20, 8, 3, 5, BLUE)
    rect(px, 7, 9, 3, 5, BLUE_D)
    rect(px, 9, 24, 14, 3, BLUE_D)


@icon("wall")
def _(px):
    rect(px, 5, 8, 22, 16, GRAY)
    for row in range(4):
        y = 8 + row * 4
        rect(px, 5, y, 22, 1, GRAY_D)
        off = 0 if row % 2 == 0 else 5
        for x in range(5 + off, 27, 10):
            rect(px, x, y, 1, 4, GRAY_D)


@icon("heal")
def _(px):
    heart(px, 16, 14, RED)
    rect(px, 15, 10, 2, 8, WHITE)
    rect(px, 12, 13, 8, 2, WHITE)


@icon("ace")
def _(px):
    card(px, 9, 6, 14, 21)
    poly(px, [(10, 13), (12, 8), (14, 11), (16, 7), (18, 11), (20, 8), (22, 13)], GOLD)
    rect(px, 10, 14, 12, 2, GOLD)
    rect(px, 15, 18, 2, 5, GOLD_D)


@icon("peek")
def _(px):
    for i in range(S):
        for j in range(S):
            if ((i - 15) / 10.0) ** 2 + ((j - 14) / 6.0) ** 2 <= 1.0:
                px[i, j] = WHITE
    disc(px, 15, 14, 3, BLUE)
    disc(px, 15, 14, 1, DARK)
    card(px, 18, 18, 9, 9)


@icon("shuffle")
def _(px):
    card(px, 5, 8, 11, 15)
    card(px, 16, 11, 11, 15)
    line(px, 8, 20, 22, 8, GOLD, 1)
    arrow_head(px, 23, 7, 1, -1, GOLD)


@icon("calm")
def _(px):
    shield(px, BLUE, BLUE_D)
    ring(px, 16, 15, 6, RED, 1)
    line(px, 12, 19, 20, 11, RED, 1)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in ICONS.items():
        img = new_tile()
        px = img.load()
        fn(px)
        img = img.resize((S * K, S * K), Image.NEAREST)
        img.save(os.path.join(OUT, name + ".png"))
        print("wrote", name)
    print("total", len(ICONS))


if __name__ == "__main__":
    main()
