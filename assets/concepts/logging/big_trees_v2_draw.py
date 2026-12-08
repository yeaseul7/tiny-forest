import sys, math, random
sys.path.insert(0, '/private/tmp/claude-501/s/024620810728/scratchpad/tree')
import png, view

W, H = 96, 112
T = (0, 0, 0, 0)
OUT = (25, 40, 26, 255)
G = [(32,47,25),(34,54,27),(38,63,30),(48,74,31),(54,83,33),(61,93,35),(69,97,34),
     (74,105,36),(82,113,37),(93,123,38),(103,131,39),(110,139,41),(118,147,42),
     (129,154,42),(140,161,43),(149,170,45),(160,177,46),(181,194,51),(223,224,61)]
G = [c + (255,) for c in G]
B = [(53,31,20),(71,39,24),(96,49,29),(106,65,33),(149,76,40),(182,117,55)]
B = [c + (255,) for c in B]
BOUT = B[0]


def h2(x, y, s):
    n = (x * 374761393 + y * 668265263 + s * 2147483647) & 0xffffffff
    n = (n ^ (n >> 13)) * 1274126177 & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65535.0


def trunk(img, seed, top=62, cx=48, base=102, half_mid=10, lean=0):
    """굵은 줄기 + 펼쳐진 뿌리. 왼쪽 밝고 오른쪽 어둡게."""
    for y in range(top, base + 1):
        t = (y - top) / (base - top)
        half = half_mid - 1.5 * (1 - t)
        if t > 0.72:
            half += ((t - 0.72) / 0.28) ** 2 * 13
        c = cx + lean * (1 - t)
        for x in range(int(c - half - 1), int(c + half + 2)):
            if not (0 <= x < W):
                continue
            u = (x - (c - half)) / (2 * half)
            if u < 0 or u > 1:
                continue
            # 뿌리 사이 틈: 바닥 근처에서 갈라짐
            if t > 0.86:
                k = abs(u - 0.5)
                gap = math.sin(u * math.pi * 4 + 0.6) > 0.55 and k > 0.18
                if gap and y > base - 3:
                    continue
            bark = h2(x // 2, y // 5, seed) < 0.18
            if u < 0.14:
                i = 3
            elif u < 0.42:
                i = 5 if (y + x // 3) % 7 else 4
            elif u < 0.62:
                i = 4
            elif u < 0.82:
                i = 3
            else:
                i = 2
            if bark and 0.2 < u < 0.9:
                i = max(1, i - 2)
            img[y][x] = B[i]


def stroke(img, x0, y0, x1, y1, w0, w1, seed=1):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) * 3 + 1
    for s_ in range(n + 1):
        t = s_ / n
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        r = w0 + (w1 - w0) * t
        for yy in range(int(y - r) - 1, int(y + r) + 2):
            for xx in range(int(x - r) - 1, int(x + r) + 2):
                if 0 <= xx < W and 0 <= yy < H and (xx - x) ** 2 + (yy - y) ** 2 <= r * r:
                    u = (xx - x) / max(r, 0.5)
                    if u < -0.55: i = 4
                    elif u < -0.1: i = 5 if (yy // 3 + xx) % 5 else 4
                    elif u < 0.35: i = 4
                    elif u < 0.7: i = 3
                    else: i = 2
                    if h2(xx, yy // 4, seed) < 0.16 and -0.4 < u < 0.8:
                        i = max(1, i - 2)
                    img[yy][xx] = B[i]


def branch(img, x0, y0, x1, y1, w0, w1):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) * 2 + 1
    for s in range(n + 1):
        t = s / n
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        r = w0 + (w1 - w0) * t
        for yy in range(int(y - r), int(y + r) + 1):
            for xx in range(int(x - r), int(x + r) + 1):
                if 0 <= xx < W and 0 <= yy < H and (xx - x) ** 2 + (yy - y) ** 2 <= r * r:
                    d = xx - x
                    img[yy][xx] = B[4] if d < -r * 0.3 else (B[3] if d < r * 0.4 else B[2])


def lobes_for(clusters, seed):
    rnd = random.Random(seed)
    out = []
    for (cx, cy, rx, ry, n, rr) in clusters:
        for _ in range(n):
            a = rnd.random() * math.tau
            d = rnd.random() ** 0.6
            out.append((cx + math.cos(a) * rx * d, cy + math.sin(a) * ry * d, rr * (0.75 + rnd.random() * 0.45)))
    return out


def crown(img, clusters, seed, top, bottom):
    rnd = random.Random(seed)
    STEP = [1, 3, 5, 7, 9, 11, 13, 15, 16, 17, 18]
    for (cx, cy, rx, ry) in sorted(clusters, key=lambda c: c[1]):
        lobes = []
        for _ in range(int(rx * ry / 4.5)):
            a = rnd.random() * math.tau; d = rnd.random() ** 0.55
            lobes.append((cx + math.cos(a) * (rx - 2) * d, cy + math.sin(a) * (ry - 2) * d, 3.2 + rnd.random() * 1.6))
        for (lx, ly, r) in lobes:
            R = r + 0.5
            for y in range(int(ly - R), int(ly + R) + 2):
                for x in range(int(lx - R), int(lx + R) + 2):
                    if 0 <= x < W and 0 <= y < H and (x - lx) ** 2 + (y - ly) ** 2 <= R * R and not img[y][x][3] or (0 <= x < W and 0 <= y < H and img[y][x] in B and (x - lx) ** 2 + (y - ly) ** 2 <= R * R):
                        img[y][x] = G[3] if y < 40 else (G[2] if y < 58 else G[1])
        g = 0.80 - 0.72 * (cy - top) / (bottom - top) - 0.26 * (cx - 48) / 48
        for (lx, ly, r) in sorted(lobes, key=lambda l: l[1]):
            for y in range(int(ly - r - 1), int(ly + r + 2)):
                for x in range(int(lx - r - 1), int(lx + r + 2)):
                    if not (0 <= x < W and 0 <= y < H):
                        continue
                    dx, dy = x - lx, y - ly
                    d = math.hypot(dx, dy) / r
                    if d > 1:
                        continue
                    cnx, cny = (x - cx) / rx, (y - cy) / ry
                    cd = math.hypot(cnx, cny)
                    lamC = -0.55 * cnx - 0.83 * cny
                    lamL = -0.55 * dx / r - 0.83 * dy / r
                    v = g + 0.38 * lamC + 0.22 * lamL
                    if d > 0.66 and dy / r > 0.1:
                        v -= 0.26
                    if cd > 0.74 and cny > 0.15:
                        v -= 0.32
                    k = int(round(v * (len(STEP) - 1)))
                    k = max(0, min(len(STEP) - 1, k))
                    if k == len(STEP) - 1 and (g < 0.62 or lamC < 0.45):
                        k -= 1
                    img[y][x] = G[STEP[k]]
    return
    for (lx, ly, r) in []:
        g = 0
        for y in range(int(ly - r - 1), int(ly + r + 2)):
            for x in range(int(lx - r - 1), int(lx + r + 2)):
                if not (0 <= x < W and 0 <= y < H):
                    continue
                dx, dy = x - lx, y - ly
                # 잎 뭉치 가장자리를 톱니처럼
                ang = math.atan2(dy, dx)
                rb = r * (1 + 0.09 * math.sin(ang * 7 + lx))
                d = math.hypot(dx, dy) / rb
                if d > 1:
                    continue
                nx, ny = dx / rb, dy / rb
                lam = -0.55 * nx - 0.83 * ny
                v = g + 0.28 * lam
                if d > 0.78 and ny > 0.15:
                    v -= 0.32  # 아래쪽 테두리 그늘
                v += (h2(x // 2, y // 2, seed) - 0.5) * 0.1
                i = int(round(v * (len(G) - 1)))
                i = max(0, min(len(G) - 1, i))
                if i == len(G) - 1 and g < 0.6:
                    i -= 1
                img[y][x] = G[i]


def outline(img):
    src = [row[:] for row in img]
    for y in range(H):
        for x in range(W):
            if src[y][x][3]:
                continue
            nb = [src[yy][xx] for yy, xx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)) if 0 <= yy < H and 0 <= xx < W and src[yy][xx][3]]
            if nb:
                img[y][x] = BOUT if any(c in B for c in nb) else OUT


def cleanup(img):
    for _ in range(2):
        src = [row[:] for row in img]
        for y in range(1, H - 1):
            for x in range(1, W - 1):
                n = sum(1 for yy, xx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)) if src[yy][xx][3])
                if src[y][x][3] and n <= 1:
                    img[y][x] = T
                elif not src[y][x][3] and n >= 3:
                    img[y][x] = src[y][x-1] if src[y][x-1][3] else src[y-1][x]


def make(variant):
    img = [[T] * W for _ in range(H)]
    if variant == 0:
        stroke(img, 48, 97, 48, 66, 8.5, 7, 11)
        for (a, b, c, d, w0, w1) in [(43, 92, 27, 103, 3.5, 1), (53, 92, 69, 103, 3.5, 1),
                                     (45, 97, 37, 104, 2.6, 0.8), (51, 97, 59, 104, 2.6, 0.8), (48, 99, 49, 104, 2.5, 1),
                                     (45, 70, 28, 50, 4.5, 2), (51, 70, 69, 48, 4.5, 2), (48, 68, 46, 40, 4, 2)]:
            stroke(img, a, b, c, d, w0, w1, 11)
        clusters = [(48, 15, 20, 12), (24, 32, 15, 13), (72, 31, 16, 13), (46, 36, 16, 12),
                    (17, 52, 11, 10), (79, 52, 11, 10), (36, 54, 16, 11), (62, 55, 16, 11), (48, 66, 14, 7)]
        seed = 3
    else:
        stroke(img, 47, 97, 50, 64, 8.5, 6.5, 29)
        for (a, b, c, d, w0, w1) in [(42, 92, 26, 103, 3.5, 1), (52, 92, 68, 103, 3.5, 1),
                                     (44, 97, 36, 104, 2.6, 0.8), (50, 97, 58, 104, 2.6, 0.8), (47, 99, 46, 104, 2.5, 1),
                                     (48, 70, 26, 46, 4.5, 2), (52, 68, 72, 52, 4, 2), (50, 66, 58, 34, 4, 2)]:
            stroke(img, a, b, c, d, w0, w1, 29)
        clusters = [(38, 14, 17, 11), (66, 18, 16, 11), (20, 36, 15, 13), (50, 34, 16, 12),
                    (78, 40, 13, 12), (30, 56, 16, 10), (64, 59, 16, 9), (14, 58, 9, 8)]
        seed = 17
    crown(img, clusters, seed, 2, 72)
    for x in range(W):
        lastg = None
        for y in range(H):
            if img[y][x] in G:
                lastg = y
            elif img[y][x] in B and lastg is not None and y - lastg <= 5:
                img[y][x] = B[1] if y - lastg <= 2 else B[min(2, B.index(img[y][x]))]
    cleanup(img)
    # 수관 안쪽 구멍 메우기: 바깥에서 닿지 않는 빈칸은 그늘색
    seen = set(); st = [(0, 0)]
    while st:
        x, y = st.pop()
        if (x, y) in seen or not (0 <= x < W and 0 <= y < H) or img[y][x][3]:
            continue
        seen.add((x, y)); st += [(x+1, y), (x-1, y), (x, y+1), (x, y-1)]
    for y in range(H):
        for x in range(W):
            if not img[y][x][3] and (x, y) not in seen:
                img[y][x] = G[1]
    outline(img)
    return img


if __name__ == '__main__':
    P = '/private/tmp/claude-501/s/024620810728/scratchpad/tree/'
    a, b = make(0), make(1)
    png.write(P + 'big_trees_new.png', 192, 112, [a[y] + b[y] for y in range(112)])
    w, h, p = png.read('/Users/ssaong/Documents/personal_dev/tiny-forest/assets/structures/woodland_trees.png')
    o0 = [r[0:96] for r in p]; o1 = [r[96:192] for r in p]
    view.show([o0, o1, a, b], P + 'cmp.png', k=4)
