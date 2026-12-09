"""장작 받침대 시안 v2: 승인된 목재(items/wood.png) 팔레트·좌상단 광원·외곽선을 따른 코드 픽셀 원화.

게임 실행·테스트 경로에서 실행하지 않는다. 출력은 같은 폴더의 시안 PNG다.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import png
import view

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 32, 32
T = (0, 0, 0, 0)


def C(*c):
    return tuple(c) + (255,)


# items/wood.png에서 그대로 가져온 9색.
OUT = C(76, 31, 16)
DEEP = C(65, 26, 13)
D2 = C(93, 40, 21)
D1 = C(128, 60, 32)
M2 = C(147, 72, 38)
M = C(177, 92, 48)
L = C(189, 103, 52)
FACE = C(253, 204, 125)
RING = C(240, 171, 93)

CX = 15.5        # 원기둥 중심 x
RX = 11.5        # 가로 반지름
RY = 5.0         # 윗면 세로 반지름
TOP = 12         # 윗면 중심 y
BASE = 25        # 밑면 중심 y


def blank():
    return [[T] * W for _ in range(H)]


def put(img, x, y, c):
    if 0 <= x < W and 0 <= y < H:
        img[y][x] = c


def inside_ellipse(x, y, cy, rx=RX, ry=RY):
    return ((x + 0.5 - CX) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0


def body(img):
    """껍질: 왼쪽이 밝고 오른쪽으로 갈수록 어두워지는 세로 결."""
    for y in range(TOP, BASE + 1):
        for x in range(W):
            if not (abs(x + 0.5 - CX) <= RX):
                continue
            if y > BASE - 0 and not inside_ellipse(x, y, BASE):
                continue
            u = (x + 0.5 - (CX - RX)) / (2 * RX)  # 0 왼쪽 → 1 오른쪽
            wobble = 0.04 * math.sin(y * 0.9 + x * 0.3)
            uu = u + wobble
            if uu < 0.14:
                c = M
            elif uu < 0.34:
                c = L
            elif uu < 0.5:
                c = M
            elif uu < 0.66:
                c = M2
            elif uu < 0.84:
                c = D1
            else:
                c = D2
            put(img, x, y, c)
    # 밑면 곡선 아래 부분
    for y in range(BASE, BASE + 6):
        for x in range(W):
            if inside_ellipse(x, y, BASE) and img[y][x] == T:
                u = (x + 0.5 - (CX - RX)) / (2 * RX)
                put(img, x, y, D1 if u > 0.55 else M2)
    # 껍질의 깊은 홈(세로로 끊기는 짧은 선)
    for gx, gy, gl in [(7, 17, 4), (11, 19, 5), (17, 16, 4), (21, 20, 4), (24, 15, 5), (14, 23, 3)]:
        for y in range(gy, gy + gl):
            if img[y][gx] != T:
                put(img, gx, y, D2 if gx > CX else D1)


def top_face(img):
    """절단면: 밝은 나이테, 중심에서 오른쪽 아래로 갈라진 도끼 자국."""
    for y in range(TOP - 6, TOP + 6):
        for x in range(W):
            if not inside_ellipse(x, y, TOP):
                continue
            dx = (x + 0.5 - CX) / RX
            dy = (y + 0.5 - TOP) / RY
            r = math.hypot(dx, dy)
            c = FACE
            if 0.42 < r < 0.55 or 0.78 < r < 0.86:
                c = RING
            if r < 0.12:
                c = RING
            put(img, x, y, c)
    # 윗면 가장자리의 껍질 두께(아래쪽 테두리)
    for x in range(W):
        for y in range(TOP, TOP + 6):
            if inside_ellipse(x, y, TOP) and not inside_ellipse(x, y, TOP, RX - 1.2, RY - 1.0):
                if y >= TOP:
                    put(img, x, y, M if x < CX else D1)
    # 도끼 자국: 중심 왼쪽 위 → 오른쪽 아래로 갈라진 홈, 윗변은 밝게 깎인 면
    for x, y in [(12, 10), (13, 11), (14, 11), (15, 12), (16, 12), (17, 13), (18, 13), (19, 14), (20, 14), (21, 15)]:
        put(img, x, y, D2)
        put(img, x, y - 1, RING)


def chips(img):
    """받침대 오른쪽 앞에 눕힌 쪼갠 장작 한 조각: 밝은 쪼갠 면 + 어두운 껍질."""
    for x, y, c in [
        (25, 27, FACE), (26, 27, FACE), (27, 27, FACE), (28, 27, RING),
        (24, 28, FACE), (25, 28, RING), (26, 28, FACE), (27, 28, RING), (28, 28, M),
        (24, 29, M), (25, 29, M2), (26, 29, D1), (27, 29, D1), (28, 29, D2),
    ]:
        put(img, x, y, c)


def outline(img):
    src = [row[:] for row in img]
    for y in range(H):
        for x in range(W):
            if src[y][x] != T:
                continue
            for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + ox, y + oy
                if 0 <= nx < W and 0 <= ny < H and src[ny][nx] != T:
                    img[y][x] = OUT
                    break


def draw():
    img = blank()
    body(img)
    top_face(img)
    chips(img)
    outline(img)
    # 밑면 바로 위 오른쪽 그늘 강조
    for x in range(20, 27):
        y = BASE + 2
        if img[y][x] not in (T, OUT):
            img[y][x] = D2
    return img


if __name__ == "__main__":
    art = draw()
    png.write(os.path.join(HERE, "chopping_block_v2.png"), W, H, art)
    refs = [png.read(os.path.join(HERE, "../../", p))[2] for p in (
        "structures/tree_stump.png", "items/wood.png", "items/axe.png", "structures/workbench.png")]
    view.show([art] + refs, os.path.join(HERE, "chopping_block_v2_compare.png"), k=6)
