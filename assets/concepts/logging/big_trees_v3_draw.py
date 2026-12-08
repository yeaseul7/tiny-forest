"""큰 나무 시안 v3: 기존 woodland_trees 팔레트·광원·외곽선 방식을 따른 코드 픽셀 원화."""
import sys, math, random
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
import png, view

W, H = 96, 112
T = (0, 0, 0, 0)
def C(*c): return tuple(c) + (255,)
OUT = C(25, 40, 26)
SH = [C(28, 34, 21), C(32, 41, 21), C(32, 47, 25), C(34, 54, 27)]   # 깊은 그늘
# 잎 명암 단계 (어둠 → 밝음)
LEAF = [C(32, 47, 25), C(48, 74, 31), C(74, 105, 36), C(103, 131, 39),
        C(129, 154, 42), C(160, 177, 46), C(223, 224, 61)]
BOUT = C(53, 31, 20)
BR = {'d2': C(71, 39, 24), 'd1': C(96, 49, 29), 'm2': C(106, 65, 33), 'm': C(149, 76, 40), 'l': C(182, 117, 55)}
BROWNS = set(BR.values()) | {BOUT}


class Noise:
    def __init__(self, seed, cell):
        self.r = random.Random(seed); self.c = cell; self.g = {}
    def _v(self, i, j):
        if (i, j) not in self.g:
            self.g[(i, j)] = self.r.random()
        return self.g[(i, j)]
    def __call__(self, x, y):
        fx, fy = x / self.c, y / self.c
        i, j = math.floor(fx), math.floor(fy); u, v = fx - i, fy - j
        u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v)
        a = self._v(i, j) * (1 - u) + self._v(i + 1, j) * u
        b = self._v(i, j + 1) * (1 - u) + self._v(i + 1, j + 1) * u
        return a * (1 - v) + b * v


def blank():
    return [[T] * W for _ in range(H)]


def put(img, x, y, c):
    if 0 <= x < W and 0 <= y < H:
        img[y][x] = c


# ---------------- 줄기 ----------------
def trunk(img, seed, cx_bottom, cx_top, top, base, half_bot, half_top):
    rnd = random.Random(seed)
    grooves = [(rnd.uniform(0.18, 0.82), rnd.randint(top, base - 4), rnd.randint(3, 6)) for _ in range(9)]
    for y in range(top, base + 1):
        t = (y - top) / (base - top)
        cx = cx_top + (cx_bottom - cx_top) * t
        half = half_top + (half_bot - half_top) * t
        if t > 0.8:
            half += ((t - 0.8) / 0.2) ** 2 * 5
        L, R = int(round(cx - half)), int(round(cx + half))
        for x in range(L, R + 1):
            u = (x - L) / max(1, R - L)
            w = 0.05 * math.sin(y * 0.45 + seed) + 0.03 * math.sin(y * 1.3 + seed * 2)
            uu = u + w
            if uu < 0.09: c = BR['m']
            elif uu < 0.36: c = BR['l']
            elif uu < 0.45: c = BR['m']
            elif uu < 0.53: c = BR['l']
            elif uu < 0.68: c = BR['m']
            elif uu < 0.84: c = BR['d1']
            else: c = BR['d2']
            for (gu, gy, gl) in grooves:
                if gy <= y < gy + gl and abs(u - gu) < 0.5 / max(1, R - L):
                    c = BR['d1'] if c in (BR['l'], BR['m']) else BR['d2']
            put(img, x, y, c)


def bez(p0, p1, p2, t):
    a = (1 - t) ** 2; b = 2 * (1 - t) * t; c = t * t
    return (a * p0[0] + b * p1[0] + c * p2[0], a * p0[1] + b * p1[1] + c * p2[1])


def limb(img, p0, p1, p2, w0, w1, light_side=-1):
    """뿌리·가지 한 갈래: 위쪽(또는 왼쪽) 밝게, 아래쪽 어둡게."""
    steps = 80
    for s in range(steps + 1):
        t = s / steps
        x, y = bez(p0, p1, p2, t)
        r = w0 + (w1 - w0) * t
        for yy in range(int(y - r - 1), int(y + r + 2)):
            for xx in range(int(x - r - 1), int(x + r + 2)):
                d = math.hypot(xx + 0.5 - x - 0.5, yy + 0.5 - y - 0.5)
                if d > r:
                    continue
                ry = (yy - y) / max(r, 0.6)
                rx = (xx - x) / max(r, 0.6)
                k = ry if light_side == -1 else rx
                if k < -0.35: c = BR['l']
                elif k < 0.3: c = BR['m']
                else: c = BR['d1']
                put(img, xx, yy, c)


# ---------------- 수관 ----------------
def crown(img, clumps, seed, top, bottom):
    rnd = random.Random(seed)
    patch = Noise(seed + 1, 4.0)
    edge = Noise(seed + 2, 1.0)
    # 그늘 바탕: 뭉치 합집합보다 조금 작게
    mask = [[False] * W for _ in range(H)]
    for (cx, cy, rx, ry, br) in clumps:
        for y in range(H):
            for x in range(W):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 0.92:
                    mask[y][x] = True
    for y in range(H):
        for x in range(W):
            if mask[y][x]:
                img[y][x] = SH[1] if y > 52 else SH[2]
    # 큰 뭉치 안에 작은 잎 덩이를 겹쳐 층을 만든다
    layered = []
    for (cx, cy, rx, ry, br) in sorted(clumps, key=lambda c: c[1]):
        layered.append((cx, cy, rx, ry, br))
        if rx >= 10:
            for (ox, oy, sx, sy) in ((-0.38, -0.3, 0.5, 0.5), (0.36, -0.22, 0.48, 0.48), (-0.05, 0.12, 0.55, 0.48)):
                sub_br = None if br is None else br + 0.06
                layered.append((cx + ox * rx, cy + oy * ry, rx * sx, ry * sy, sub_br))
    clumps = layered
    # 뭉치: 위에서 아래로, 아래 뭉치가 위 뭉치를 덮는다
    for (cx, cy, rx, ry, br) in clumps:
        ph = rnd.random() * 10
        g = br if br is not None else (0.80 - 0.66 * (cy - top) / (bottom - top) - 0.28 * (cx - 48) / 48)
        for y in range(int(cy - ry - 3), int(cy + ry + 3)):
            for x in range(int(cx - rx - 3), int(cx + rx + 3)):
                if not (0 <= x < W and 0 <= y < H):
                    continue
                nx, ny = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                ang = math.atan2(ny, nx)
                # 잎 끝이 삐죽한 가장자리: 각도 방향 굴곡 + 잔물결
                bump = 0.07 * math.sin(ang * 5 + ph) + 0.11 * abs(math.sin(ang * (6 + int(max(rx, ry) / 4)) + ph * 2)) - 0.05 + (edge(x, y) - 0.5) * 0.06
                d = math.hypot(nx, ny) / (1 + bump)
                if d > 1:
                    continue
                lam = -0.6 * nx - 0.8 * ny
                v = g + 0.40 * lam + (patch(x + ph * 7, y) - 0.5) * 0.2
                # 뭉치 아랫면은 그늘로 떨어진다
                if ny > 0.25:
                    v -= 0.55 * (ny - 0.25) * (0.4 + d)
                if d > 0.86 and ny > 0.0:
                    v -= 0.18
                i = int(math.floor(v * len(LEAF)))
                i = max(0, min(len(LEAF) - 1, i))
                img[y][x] = LEAF[i]


def cleanup(img):
    for _ in range(2):
        src = [r[:] for r in img]
        for y in range(H):
            for x in range(W):
                nb = [src[yy][xx] for yy, xx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)) if 0 <= yy < H and 0 <= xx < W]
                filled = [c for c in nb if c[3]]
                if src[y][x][3] and len(filled) <= 1:
                    img[y][x] = T
                elif not src[y][x][3] and len(filled) >= 3:
                    img[y][x] = max(filled, key=filled.count)
        # 단일 픽셀 색 얼룩 정리 (같은 색 이웃이 없으면 다수 색으로)
        src = [r[:] for r in img]
        for y in range(1, H - 1):
            for x in range(1, W - 1):
                c = src[y][x]
                if not c[3]:
                    continue
                nb = [src[y-1][x], src[y+1][x], src[y][x-1], src[y][x+1]]
                if c not in nb:
                    best = max(set(nb), key=nb.count)
                    if nb.count(best) >= 3 and best[3]:
                        img[y][x] = best


def fill_holes(img):
    seen = set(); st = [(0, 0)]
    while st:
        x, y = st.pop()
        if (x, y) in seen or not (0 <= x < W and 0 <= y < H) or img[y][x][3]:
            continue
        seen.add((x, y)); st += [(x+1, y), (x-1, y), (x, y+1), (x, y-1)]
    for y in range(H):
        for x in range(W):
            if not img[y][x][3] and (x, y) not in seen:
                img[y][x] = SH[0]


def outline(img):
    src = [r[:] for r in img]
    for y in range(H):
        for x in range(W):
            if src[y][x][3]:
                continue
            nb = [src[yy][xx] for yy, xx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)) if 0 <= yy < H and 0 <= xx < W and src[yy][xx][3]]
            if not nb:
                continue
            img[y][x] = BOUT if sum(c in BROWNS for c in nb) * 2 >= len(nb) else OUT


def root_shadow(img):
    """수관 바로 아래 줄기·가지에 그늘."""
    for x in range(W):
        last = None
        for y in range(H):
            c = img[y][x]
            if c in LEAF or c in SH:
                last = y
            elif c in BROWNS and last is not None:
                dy = y - last
                if dy <= 2:
                    img[y][x] = BR['d2']
                elif dy <= 4 and c in (BR['l'], BR['m']):
                    img[y][x] = BR['d1'] if c == BR['m'] else BR['m']


def make(variant):
    img = blank()
    if variant == 0:
        trunk(img, 5, 48, 48, 60, 98, 9, 7)
        roots = [((42, 92), (34, 100), (24, 103), 3.2, 1.0), ((54, 92), (62, 100), (72, 103), 3.2, 1.0),
                 ((45, 96), (41, 102), (35, 105), 2.4, 0.9), ((51, 96), (55, 102), (60, 105), 2.4, 0.9),
                 ((48, 98), (48, 102), (47, 105), 2.2, 1.0)]
        limbs = [((44, 66), (36, 58), (26, 50), 4.0, 1.8), ((52, 66), (60, 58), (70, 50), 4.0, 1.8),
                 ((48, 62), (48, 52), (46, 40), 3.5, 1.8)]
        clumps = [(47, 14, 21, 12, None), (25, 28, 15, 13, None), (70, 27, 17, 13, None),
                  (47, 32, 15, 11, None), (13, 46, 10, 11, None), (83, 45, 11, 11, None),
                  (31, 49, 17, 11, None), (64, 50, 17, 11, None), (36, 63, 7, 5, 0.2), (59, 63, 7, 5, 0.16),
                  (20, 60, 10, 7, 0.20), (76, 61, 11, 7, 0.12)]
        seed = 7
    else:
        trunk(img, 21, 47, 51, 58, 98, 9, 6.5)
        roots = [((41, 92), (33, 100), (23, 103), 3.2, 1.0), ((53, 92), (61, 99), (71, 102), 3.2, 1.0),
                 ((44, 96), (40, 102), (34, 105), 2.4, 0.9), ((50, 96), (54, 102), (59, 105), 2.4, 0.9),
                 ((47, 98), (46, 102), (46, 105), 2.2, 1.0)]
        limbs = [((48, 66), (38, 56), (24, 46), 4.0, 1.8), ((54, 64), (63, 58), (74, 54), 3.6, 1.8),
                 ((51, 62), (54, 48), (58, 34), 3.5, 1.8)]
        clumps = [(36, 13, 17, 11, None), (64, 15, 17, 11, None), (18, 32, 14, 13, None),
                  (49, 31, 15, 12, None), (79, 36, 13, 13, None), (30, 50, 17, 11, None),
                  (65, 53, 16, 10, None), (10, 55, 8, 8, 0.18), (38, 62, 7, 5, 0.2), (60, 64, 6, 4, 0.16), (85, 57, 8, 7, 0.12)]
        seed = 31
    for (a, b, c, w0, w1) in roots:
        limb(img, a, b, c, w0, w1)
    for (a, b, c, w0, w1) in limbs:
        limb(img, a, b, c, w0, w1, light_side=0)
    crown(img, clumps, seed, 2, 70)
    root_shadow(img)
    cleanup(img)
    fill_holes(img)
    outline(img)
    return img


if __name__ == '__main__':
    P = __import__('os').path.dirname(__import__('os').path.abspath(__file__)) + '/'
    a, b = make(0), make(1)
    png.write(P + 'big_trees_v3.png', 192, 112, [a[y] + b[y] for y in range(112)])
    w, h, p = png.read(P + '../../structures/woodland_trees.png')
    o0 = [r[0:96] for r in p]; o1 = [r[96:192] for r in p]
    view.show([o0, o1, a, b], P + 'big_trees_v3_compare.png', k=4)

