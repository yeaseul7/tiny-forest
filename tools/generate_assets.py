"""32px 원본에서 직접 그린다. 리샘플링은 미리보기의 정수 Nearest 확대뿐이다."""

import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
TILE = 32
PALETTE = {
    "outline": "#3d4941", "shadow": "#5f714c",
    "grass_dark": "#6b844e", "grass_shade": "#7b9258",
    "grass": "#899f62", "grass_light": "#9fb171", "grass_tip": "#b7c183",
    "soil_dark": "#986e4e", "soil_shade": "#b0845c", "soil": "#bf956a",
    "soil_light": "#cea67b", "stone": "#dfbd90",
    "furrow": "#644b3a", "furrow_edge": "#79563d", "tilled": "#906749",
    "ridge": "#a67a50", "ridge_light": "#ba8b5a",
    "hat_dark": "#9c733e", "hat_shade": "#bb914f", "hat": "#dcba72",
    "hat_light": "#f0d797", "ribbon": "#a86448",
    "hair_dark": "#5a4236", "hair": "#79533c", "hair_light": "#986d48",
    "skin_shade": "#c68961", "skin": "#e8b383", "skin_light": "#f5cba0",
    "cheek": "#d98c70", "shirt_shade": "#c7be98", "shirt": "#e6dfbb",
    "shirt_light": "#f7efd4", "denim_dark": "#365c58", "denim": "#4d7c71",
    "denim_light": "#71998a", "button": "#e4bf76", "boot": "#72523e",
    "boot_light": "#a17c53",
    "tool_metal": "#9daaa1", "tool_metal_light": "#d2d8bd",
}
C = {name: color for name, color in PALETTE.items()}
DIRECTIONS = ("down", "left", "right", "up")
NEIGHBORS = ((0, -1, 1), (1, 0, 2), (0, 1, 4), (-1, 0, 8),
             (1, -1, 16), (1, 1, 32), (-1, 1, 64), (-1, -1, 128))


def canvas(color=None, size=(32, 32)):
    return Image.new("RGBA", size, color or (0, 0, 0, 0))


def grass_tuft(draw, x, y, width=7):
    draw.polygon([(x - width, y - 2), (x - 3, y - 1), (x - 3, y - 5),
                  (x, y - 1), (x + 2, y - 4), (x + 2, y - 1),
                  (x + width, y - 3), (x + width - 3, y), (x - 2, y + 1)],
                 fill=C["shadow"])
    draw.line([(x - 4, y - 3), (x - 2, y - 1)], fill=C["grass"])
    draw.point((x + 2, y - 4), fill=C["grass_shade"])


def terrain(kind, variant):
    rng = random.Random(1701 + variant * 101 + (0 if kind == "grass" else 1000))
    image = canvas(C["grass_dark"] if kind == "grass" else C[kind])
    d = ImageDraw.Draw(image)
    if kind == "grass":
        if variant in (1, 3):
            grass_tuft(d, 10 if variant == 1 else 22, 23 if variant == 1 else 12, 5)
        if variant == 2:
            d.line([(14, 12), (17, 13), (19, 12)], fill=C["grass_shade"])
    elif kind == "soil":
        if variant == 1:
            d.line([(20, 19), (22, 19)], fill=C["soil_light"])
        if variant in (2, 3):
            x, y = (9, 20) if variant == 2 else (21, 8)
            for dx, dy, width in [(0, 0, 4), (5, 3, 2), (-4, 2, 1)]:
                px, py = x + dx, y + dy
                d.line((px, py + 1, px + width, py + 1), fill=C["soil_shade"])
                d.line((px, py, px + width - 1, py), fill=C["soil_light"])
            d.point((x + 1, y - 1), fill=C["stone"])
    elif kind == "ridge":
        # 작업 전의 밭흙은 작은 흙덩이와 얕은 자국만 가진다.
        for _ in range(5):
            x, y = rng.randint(3, 26), rng.randint(3, 27)
            d.line((x, y + 1, x + 3, y + 1), fill=C["soil_dark"])
            d.line((x, y, x + 1, y), fill=C["soil_shade"])
    else:
        # 내부는 빈틈 없이 채우고, 1px의 낮은 명암 차로 작업 칸만 표시한다.
        d.line([(0, 0), (31, 0)], fill=C["furrow_edge"])
        d.line([(0, 0), (0, 31)], fill=C["furrow_edge"])
        for row in range(3):
            y = 8 + row * 7 + rng.randint(-1, 1)
            start, end = rng.randint(6, 9), rng.randint(22, 25)
            bend = rng.randint(start + 4, end - 4)
            d.line([(start, y), (bend, y), (bend + 1, y + 1), (end, y + 1)], fill=C["furrow_edge"])
            d.line([(start + 1, y - 1), (bend - 2, y - 1)], fill=C["ridge"])
        for _ in range(9):
            x, y = rng.randint(6, 23), rng.randint(6, 24)
            width = rng.randint(2, 4)
            d.polygon([(x, y), (x + width - 1, y - 1), (x + width, y + 1), (x + 1, y + 2)], fill=C["furrow_edge"])
            d.line([(x, y), (x + width - 1, y - 1)], fill=C["ridge"])
            if rng.random() < 0.45:
                d.point((x + 1, y - 1), fill=C["ridge_light"])
    return image


def tilled_tile(variant, neighbors):
    image = terrain("tilled", variant)
    d = ImageDraw.Draw(image)
    # 이웃 밭이 없는 바깥 변에만 두꺼운 윤곽과 광원을 넣는다.
    if not neighbors & 1:
        d.line([(0, 0), (31, 0)], fill=C["furrow"])
        d.line([(1, 1), (30, 1)], fill=C["ridge"])
    if not neighbors & 8:
        d.line([(0, 0), (0, 31)], fill=C["furrow"])
        d.line([(1, 1), (1, 30)], fill=C["ridge"])
    if not neighbors & 4:
        d.line([(0, 30), (31, 30)], fill=C["furrow_edge"])
        d.line([(0, 31), (31, 31)], fill=C["furrow"])
    if not neighbors & 2:
        d.line([(30, 0), (30, 31)], fill=C["furrow_edge"])
        d.line([(31, 0), (31, 31)], fill=C["furrow"])
    return image


def normalize(mask):
    for diagonal, sides in [(16, 3), (32, 6), (64, 12), (128, 9)]:
        if mask & sides != sides:
            mask &= ~diagonal
    return mask


def corner_cut(x, y):
    return x + y + min(x, y) // 2 < 16


def grass_mask(mask):
    image = Image.new("L", (32, 32))
    for y in range(32):
        for x in range(32):
            # 반 칸 길이로 사선을 이어 계단 모양을 줄인다.
            cx, cy = min(x, 31 - x), min(y, 31 - y)
            horizontal = 8 if x < 16 else 2
            vertical = 1 if y < 16 else 4
            inside = mask & (horizontal | vertical) or not corner_cut(cx, cy)
            image.putpixel((x, y), 255 if inside else 0)
    return image


def grass_corner_tips():
    image = canvas()
    d = ImageDraw.Draw(image)
    for y in range(32):
        for x in range(32):
            if corner_cut(min(x, 31 - x), min(y, 31 - y)):
                d.point((x, y), fill=C["grass_dark"])
    return image


def transition(mask):
    image = terrain("soil", 0)
    grass = terrain("grass", 0)
    coverage = grass_mask(mask)
    d = ImageDraw.Draw(image)
    for y in range(32):
        for x in range(32):
            if coverage.getpixel((x, y)):
                color = grass.getpixel((x, y))
                # 좌상단은 하이라이트, 우하단은 풀뿌리와 흙에 드리운 그림자다.
                above = y > 0 and not coverage.getpixel((x, y - 1))
                left = x > 0 and not coverage.getpixel((x - 1, y))
                below = y < 31 and not coverage.getpixel((x, y + 1))
                right = x < 31 and not coverage.getpixel((x + 1, y))
                if above or left:
                    color = C["grass_light"]
                if below or right:
                    color = C["grass_dark"]
                d.point((x, y), fill=color)
            elif y > 0 and coverage.getpixel((x, y - 1)):
                d.point((x, y), fill=C["soil_dark"])
    # 뿌리가 경계에서 조금 안쪽에 붙은 곳에만 풀과 작은 꽃을 모은다.
    rng = random.Random(734 + mask)
    def near_soil(x, y):
        for dx, dy, bit in NEIGHBORS[:4]:
            px, py = x + 8 * dx, y + 8 * dy
            if 0 <= px < 32 and 0 <= py < 32:
                if not coverage.getpixel((px, py)):
                    return True
            elif not mask & bit:
                return True
        return False

    roots = [(x, y) for y in range(7, 30) for x in range(6, 27)
             if coverage.getpixel((x, y)) and near_soil(x, y)]
    rng.shuffle(roots)
    for _ in range(1 + rng.randrange(2)):
        if not roots:
            break
        x, y = roots.pop()
        grass_tuft(d, x, y, rng.randint(4, 6))
        if rng.randrange(6) == 0:
            d.line((x + 1, y - 2, x + 1, y - 6), fill=C["shadow"])
            d.line((x, y - 6, x + 2, y - 6), fill=C["button"])
            d.point((x + 1, y - 7), fill=C["hat_light"])
        roots = [(px, py) for px, py in roots if abs(px - x) + abs(py - y) > 9]
    return image


def wooden_fence():
    sheet = canvas(size=(64, 64))
    d = ImageDraw.Draw(sheet)
    # 가로 판재 두 장은 살짝 처지고, 나뭇결과 옹이는 한쪽 끝에만 놓는다.
    for y in (2, 9):
        rail = [(0, y), (12, y), (18, y + 1), (32, y + 1), (37, y),
                (47, y), (47, y + 3), (33, y + 4), (15, y + 4), (0, y + 3)]
        d.polygon(rail, fill=C["hair_dark"])
        d.line([(0, y), (12, y), (18, y + 1), (32, y + 1), (38, y), (47, y)], fill=C["soil_light"])
        d.line([(1, y + 1), (12, y + 1), (18, y + 2), (30, y + 2)], fill=C["boot_light"])
    d.line((22, 4, 25, 4), fill=C["boot"])
    # 세로 판재는 위에서 본 좁은 윗면과 오른쪽 그늘로 두께를 낸다.
    d.rectangle((1, 16, 4, 63), fill=C["hair_dark"])
    d.line((1, 16, 1, 63), fill=C["soil_light"])
    d.line((2, 16, 2, 63), fill=C["boot_light"])
    d.line((5, 16, 5, 63), fill=C["soil_shade"])
    # 기둥 16×24의 발 기준점은 (6, 20)이다.
    d.ellipse((15, 37, 26, 40), fill=C["soil_dark"])
    d.polygon([(14, 20), (18, 18), (22, 20), (21, 37), (18, 39), (14, 37)], fill=C["hair_dark"])
    d.polygon([(15, 22), (18, 23), (18, 37), (15, 36)], fill=C["boot_light"])
    d.line((16, 24, 16, 33), fill=C["soil_light"])
    d.line((20, 22, 20, 35), fill=C["boot"])
    d.polygon([(15, 20), (18, 19), (21, 20), (18, 22)], fill=C["hat"])
    d.point((17, 20), fill=C["hat_light"])
    d.point((17, 26), fill=C["outline"])
    return sheet


def woodland_tree(variant):
    image = canvas(size=(96, 112))
    d = ImageDraw.Draw(image)
    rng = random.Random(912 + variant)
    d.ellipse((21, 94, 85, 106), fill=C["shadow"])
    d.ellipse((34, 95, 69, 103), fill=C["outline"])
    # 줄기 밑둥은 넓게 갈라지고 왼쪽으로 드러난 나무껍질만 밝게 받는다.
    trunk = [(33, 64), (44, 72), (53, 59), (61, 61), (55, 78), (56, 91),
             (60, 98), (65, 101), (61, 103), (52, 100), (47, 106), (44, 105),
             (44, 101), (34, 104), (30, 103), (36, 97), (40, 89), (40, 78), (31, 69)]
    d.polygon(trunk, fill=C["outline"])
    d.polygon([(35, 67), (45, 74), (56, 62), (52, 79), (54, 93), (60, 100),
               (51, 97), (46, 103), (46, 98), (34, 102), (41, 93), (42, 76)], fill=C["boot"])
    d.polygon([(43, 77), (49, 74), (46, 89), (46, 95), (37, 100), (42, 92)], fill=C["boot_light"])
    d.line([(45, 79), (44, 87), (44, 91), (40, 96)], fill=C["soil_light"])
    d.line([(51, 78), (49, 86), (51, 93)], fill=C["hair_dark"], width=2)
    # 불규칙한 잎 덩어리를 겹쳐 수관 바깥은 짙게, 위·왼쪽 면은 따뜻하게 잡는다.
    masses = [(25, 52, 20, 17), (70, 52, 21, 18), (47, 62, 26, 16),
              (18, 43, 15, 16), (74, 38, 16, 16), (57, 49, 21, 17),
              (34, 46, 21, 18), (26, 29, 16, 14), (61, 25, 19, 15),
              (44, 30, 18, 15), (45, 16, 17, 12)]
    lobe = [(-9, -2), (-7, -6), (-4, -7), (-2, -10), (2, -10), (4, -8),
            (7, -7), (8, -4), (10, -1), (9, 3), (7, 4), (7, 6), (4, 8),
            (2, 7), (0, 10), (-3, 9), (-4, 7), (-7, 7), (-9, 4), (-8, 2), (-10, 1)]
    for i, (cx, cy, rx, ry) in enumerate(masses):
        cx += rng.randint(-2, 2)
        cy += rng.randint(-2, 2)
        rx += rng.randint(-2, 1)
        shape = [(x + rng.choice((0, 0, 1)), y) for x, y in lobe]

        def patch(dx, dy, width, height, color):
            d.polygon([(cx + dx + round(x * width / 10), cy + dy + round(y * height / 10))
                       for x, y in shape], fill=C[color])

        patch(0, 0, rx, ry, "outline")
        patch(0, -1, rx - 1, ry - 1, "denim_dark")
        patch(-1, -3, rx - 2, ry - 3, "denim" if i < 5 else "shadow")
        patch(-3, -4, rx - 5, ry - 5, "grass_dark" if i < 5 else "grass_shade")
        for j in range(4):
            lx = cx + (j - 2) * (rx - 4) // 3 + rng.randint(-1, 1)
            ly = cy - ry // 3 + rng.randint(-3, 2)
            d.polygon([(lx - 3, ly + 1), (lx - 2, ly - 1), (lx, ly - 2),
                       (lx + 3, ly - 2), (lx + 1, ly), (lx, ly + 1)],
                      fill=C["grass" if i < 5 else "grass_light"])
            d.line([(lx + 2, ly + 5), (lx + 4, ly + 4), (lx + 5, ly + 2)], fill=C["grass_dark"])
    grass_tuft(d, 32, 103, 6)
    grass_tuft(d, 61, 105, 4)
    return image


def character(direction, state, frame):
    image = canvas()
    d = ImageDraw.Draw(image)
    d.ellipse((8, 27, 24, 30), fill=C["shadow"])
    walking = state == "walk"
    stride = (0, 1, 0, -1)[frame] if walking else 0
    bob = -abs(stride) if walking else (1 if frame == 2 else 0)
    blink = state == "idle" and frame == 1
    side = direction in ("left", "right")
    back = direction == "up"

    def poly(points, color):
        d.polygon([(x, y + bob) for x, y in points], fill=C[color])

    def rect(box, color):
        x0, y0, x1, y1 = box
        d.rectangle((x0, y0 + bob, x1, y1 + bob), fill=C[color])

    # 발의 기준선을 유지하고 몸과 머리에만 걸음에 맞춘 높이 변화를 준다.
    for x, phase in [(11, stride), (18, -stride)]:
        if side:
            x += phase * 2
        end = 27 + phase
        d.rectangle((x, 23 + bob, x + 3, end), fill=C["denim_dark"])
        d.polygon([(x, end - 1), (x + 3, end - 1), (x + 4, end),
                   (x + 4, end + 1), (x - 1, end + 1), (x - 1, end)], fill=C["outline"])
        d.line([(x, end), (x + 2, end)], fill=C["boot_light"])
    poly([(11, 16), (20, 16), (23, 20), (22, 25), (10, 25), (9, 20)], "outline")
    poly([(12, 17), (19, 17), (22, 20), (21, 23), (11, 23), (10, 20)], "shirt")
    rect((11, 18, 13, 21), "shirt_light")
    rect((20, 19, 21, 23), "shirt_shade")
    rect((12, 20, 20, 24), "denim")
    rect((12, 20, 13, 23), "denim_light")
    rect((19, 21, 20, 24), "denim_dark")
    for x in ((16,) if side else (13, 18)):
        rect((x, 17, x + 1, 21), "denim_dark" if back else "denim")
        if not back:
            rect((x, 20, x, 20), "button")
    rect((15, 22, 17, 23), "denim_dark" if back else "denim_light")

    # 옆모습은 팔 하나와 측면 솔기로 몸의 방향을 드러낸다.
    if side:
        rect((12, 20, 14, 24), "denim")
        rect((18, 18, 19, 24), "denim_dark")
    arms = [(15 if direction == "left" else 17, -stride)] if side else [(8, -stride), (21, stride)]
    for x, phase in arms:
        rect((x, 18 + phase, x + 2, 21 + phase), "shirt_shade" if x > 16 else "shirt")
        rect((x, 22 + phase, x + 2, 23 + phase), "skin_shade" if x > 16 else "skin")
        rect((x, 21 + phase, x, 22 + phase), "skin_light")

    # 옆모습의 코와 머리카락을 따로 그려 광원까지 좌우 반전되지 않게 한다.
    poly([(10, 8), (21, 8), (23, 11), (23, 15), (20, 18), (12, 18), (9, 15), (9, 11)], "hair_dark")
    if back:
        poly([(10, 10), (22, 10), (22, 14), (20, 17), (12, 17), (10, 15)], "hair")
        rect((11, 11, 12, 14), "hair_light")
        rect((14, 17, 18, 18), "skin_shade")
        rect((20, 13, 21, 16), "hair_dark")
    else:
        poly([(11, 10), (21, 10), (22, 12), (21, 16), (19, 18), (13, 18), (10, 15)], "skin")
        rect((11, 11, 12, 14), "skin_light")
        rect((20, 13, 21, 16), "skin_shade")
        if side:
            right = direction == "right"
            nose = 23 if right else 8
            rect((nose, 14, nose + 1, 15), "skin")
            hair_x = 10 if right else 19
            rect((hair_x, 10, hair_x + 2, 15), "hair")
            rect((hair_x, 10, hair_x, 13), "hair_light")
            eye = 20 if right else 11
            rect((eye, 13 if not blink else 14, eye, 14), "outline")
            rect((eye - 1 if right else eye + 1, 15, eye if right else eye + 2, 15), "cheek")
        else:
            rect((10, 10, 12, 12), "hair")
            rect((20, 10, 21, 12), "hair_dark")
            for x in (13, 19):
                rect((x, 13 if not blink else 14, x, 14), "outline")
            rect((11, 15, 12, 15), "cheek")
            rect((20, 15, 21, 15), "cheek")
            rect((16, 16, 17, 16), "skin_shade")
        rect((14, 18, 17, 19), "ribbon")

    # 밀짚모자에 계단형 곡선, 짜임, 띠와 우하단 두께를 표현한다.
    poly([(12, 3), (19, 3), (22, 5), (23, 8), (27, 9), (28, 11), (25, 12),
          (8, 12), (5, 11), (6, 9), (9, 8), (10, 5)], "hat_dark")
    poly([(11, 5), (13, 4), (19, 4), (21, 6), (22, 9), (10, 9)], "hat")
    rect((12, 5, 18, 5), "hat_light")
    rect((11, 6, 12, 7), "hat_light")
    rect((20, 7, 21, 9), "hat_shade")
    rect((10, 8, 21, 9), "ribbon")
    poly([(8, 9), (23, 9), (26, 10), (26, 11), (23, 11), (9, 11), (7, 11), (7, 10)], "hat")
    rect((8, 10, 14, 10), "hat_light")
    rect((22, 11, 25, 11), "hat_shade")
    for x, y in [(15, 6), (18, 7), (16, 11), (20, 10), (10, 11)]:
        rect((x, y, x, y), "hat_shade")
    if back:
        rect((18, 10, 20, 11), "ribbon")
        rect((19, 12, 20, 13), "ribbon")
    return image


def hoe_pose(direction, frame):
    poses = [((30, 28), (39, 18)), ((29, 24), (27, 8)), ((29, 23), (25, 6)),
             ((29, 31), (35, 41)), ((29, 31), (35, 41)), ((30, 28), (40, 26))]
    if direction == "right":
        poses = [((30, 28), (41, 19)), ((29, 24), (27, 8)), ((29, 23), (25, 6)),
                 ((30, 30), (38, 36)), ((30, 30), (38, 36)), ((30, 28), (41, 24))]
    elif direction == "up":
        poses = [((30, 25), (39, 13)), ((29, 22), (27, 7)), ((29, 21), (25, 6)),
                 ((29, 26), (35, 28)), ((29, 26), (35, 28)), ((30, 25), (40, 18))]
    grip, tip = poses[frame]
    if direction == "left":
        grip, tip = (47 - grip[0], grip[1]), (47 - tip[0], tip[1])
    return grip, tip


def draw_hoe(image, grip, tip):
    d = ImageDraw.Draw(image)
    d.line([grip, tip], fill=C["hair_dark"], width=3)
    d.line([(grip[0] - 1, grip[1]), (tip[0] - 1, tip[1])], fill=C["hat_shade"])
    dx, dy = tip[0] - grip[0], tip[1] - grip[1]
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    blade = [(round(tip[0] + nx * n + dx / length * h), round(tip[1] + ny * n + dy / length * h))
             for n, h in [(-4, -1), (4, -1), (4, 2), (-4, 2)]]
    d.polygon(blade, fill=C["outline"])
    ends = [(round(tip[0] + nx * n), round(tip[1] + ny * n)) for n in (-3, 3)]
    d.line(ends, fill=C["tool_metal"], width=2)
    d.line([(x, y - 1) for x, y in ends], fill=C["tool_metal_light"])


def hoe_tool_frame(direction, frame):
    image = canvas(size=(48, 48))
    draw_hoe(image, *hoe_pose(direction, frame))
    return image


def hoe_frame(direction, frame):
    image = canvas(size=(48, 48))
    image.alpha_composite(character(direction, "idle", 2 if frame in (3, 4) else 0), (8, 8))
    d = ImageDraw.Draw(image)
    grip, _ = hoe_pose(direction, frame)
    shoulders = [(20, 28), (29, 28)] if direction != "left" else [(18, 28), (27, 28)]
    for index, shoulder in enumerate(shoulders):
        hand = (grip[0] - 2 + index * 2, grip[1])
        d.line([shoulder, hand], fill=C["outline"], width=4)
        d.line([shoulder, hand], fill=C["shirt"], width=2)
        d.rectangle((hand[0] - 1, hand[1] - 1, hand[0] + 1, hand[1] + 1), fill=C["skin"])
    return image


def hands_frame(direction, frame):
    image = canvas(size=(48, 48))
    image.alpha_composite(character(direction, "idle", 2 if frame in (2, 3, 4) else 0), (8, 8))
    d = ImageDraw.Draw(image)
    reach = (29, 31, 34, 37, 34, 30)[frame]
    center_x = 19 if direction == "left" else (29 if direction == "right" else 24)
    if direction == "up":
        reach -= 6
    for shoulder, hand in [((19, 28), (center_x - 3, reach)), ((29, 28), (center_x + 3, reach))]:
        d.line([shoulder, hand], fill=C["outline"], width=4)
        d.line([shoulder, hand], fill=C["shirt"], width=2)
        d.rectangle((hand[0] - 1, hand[1] - 1, hand[0] + 1, hand[1] + 1), fill=C["skin"])
        d.point((hand[0] - 1, hand[1] - 1), fill=C["skin_light"])
    return image


def write_sprite_frames():
    lines = ['[gd_resource type="SpriteFrames" load_steps=84 format=3]', '',
             '[ext_resource type="Texture2D" path="res://assets/player/farmer.png" id="1"]',
             '[ext_resource type="Texture2D" path="res://assets/player/farmer_hoe.png" id="2"]',
             '[ext_resource type="Texture2D" path="res://assets/player/farmer_hands.png" id="3"]']
    for row in range(4):
        for col in range(8):
            index = row * 8 + col
            lines.extend(['', f'[sub_resource type="AtlasTexture" id="Frame_{index}"]',
                          'atlas = ExtResource("1")', f'region = Rect2({col * 32}, {row * 32}, 32, 32)'])
    for row in range(4):
        for col in range(6):
            lines.extend(['', f'[sub_resource type="AtlasTexture" id="Hoe_{row * 6 + col}"]',
                          'atlas = ExtResource("2")', f'region = Rect2({col * 48}, {row * 48}, 48, 48)'])
    animations = []
    for row in range(4):
        for col in range(6):
            lines.extend(['', f'[sub_resource type="AtlasTexture" id="Hands_{row * 6 + col}"]',
                          'atlas = ExtResource("3")', f'region = Rect2({col * 48}, {row * 48}, 48, 48)'])
    for row, direction in enumerate(DIRECTIONS):
        for state in ("idle", "walk"):
            offset = 0 if state == "idle" else 4
            durations = [1.6, 0.12, 0.8, 0.8] if state == "idle" else [1.0] * 4
            frames = ', '.join('{"duration": %s, "texture": SubResource("Frame_%d")}' % (duration, row * 8 + offset + i)
                               for i, duration in enumerate(durations))
            animations.append('{"frames": [%s], "loop": true, "name": &"%s_%s", "speed": %s}' %
                              (frames, state, direction, 1.0 if state == "idle" else 10.0))
        frames = ', '.join('{"duration": 1.0, "texture": SubResource("Hoe_%d")}' % (row * 6 + i) for i in range(6))
        animations.append('{"frames": [%s], "loop": true, "name": &"hoe_%s", "speed": 8.0}' % (frames, direction))
        frames = ', '.join('{"duration": 1.0, "texture": SubResource("Hands_%d")}' % (row * 6 + i) for i in range(6))
        animations.append('{"frames": [%s], "loop": true, "name": &"hands_%s", "speed": 8.0}' % (frames, direction))
    lines.extend(['', '[resource]', 'animations = [%s]' % ',\n'.join(animations), ''])
    (ASSETS / "player/farmer_frames.tres").write_text('\n'.join(lines))


def dust_frame(frame):
    image = canvas()
    if frame == 5:
        return image
    d = ImageDraw.Draw(image)
    # 뭉게구름 모양이 퍼진 뒤 작은 덩어리로 흩어진다. 반투명 대신 크기를 줄인다.
    puffs = [((15, 22, 2), (19, 22, 2)),
             ((12, 20, 4), (18, 17, 5), (23, 21, 3)),
             ((9, 17, 5), (17, 14, 6), (24, 18, 4)),
             ((7, 13, 3), (17, 10, 4), (26, 15, 3)),
             ((5, 10, 1), (16, 7, 2), (28, 13, 1))][frame]
    for x, y, radius in puffs:
        d.ellipse((x - radius, y - radius + 1, x + radius, y + radius), fill=C["soil_shade"])
        d.ellipse((x - radius, y - radius, x + radius - 1, y + radius - 2), fill=C["soil_light"])
        if radius >= 3:
            d.line([(x - radius + 2, y - radius + 1), (x, y - radius + 1)], fill=C["stone"])
    for x, y, vx, vy in [(14, 22, -2, -3), (19, 23, 2, -4), (17, 23, 1, -3)]:
        px = x + vx * frame
        py = round(y + vy * frame + 0.55 * frame * frame)
        d.rectangle((px, py, px + 1, py + 1), fill=C["soil_dark"])
        d.point((px, py), fill=C["ridge_light"])
    return image


def write_dust_frames():
    lines = ['[gd_resource type="SpriteFrames" load_steps=8 format=3]', '',
             '[ext_resource type="Texture2D" path="res://assets/effects/hoe_dust.png" id="1"]']
    for frame in range(6):
        lines.extend(['', f'[sub_resource type="AtlasTexture" id="Dust_{frame}"]',
                      'atlas = ExtResource("1")', f'region = Rect2({frame * 32}, 0, 32, 32)'])
    frames = ', '.join('{"duration": 1.0, "texture": SubResource("Dust_%d")}' % i for i in range(6))
    lines.extend(['', '[resource]', 'animations = [{"frames": [%s], "loop": false, "name": &"puff", "speed": 14.0}]' % frames, ''])
    (ASSETS / "effects/hoe_dust_frames.tres").write_text('\n'.join(lines))


def item_icon(id):
    image = canvas()
    d = ImageDraw.Draw(image)
    if id == "hoe":
        draw_hoe(image, (8, 27), (23, 8))
    elif id == "lettuce_seed":
        d.polygon([(8, 3), (23, 3), (26, 6), (26, 28), (6, 28), (6, 6)], fill=C["hat_dark"])
        d.rectangle((8, 5, 24, 26), fill=C["shirt"])
        d.rectangle((8, 5, 24, 8), fill=C["ribbon"])
        d.line([(9, 10), (9, 24)], fill=C["shirt_light"])
        d.ellipse((11, 12, 19, 22), fill=C["grass_dark"])
        d.ellipse((16, 11, 22, 20), fill=C["grass_light"])
        d.line([(16, 23), (18, 15)], fill=C["grass_tip"])
        d.line([(12, 25), (20, 25)], fill=C["hat_shade"])
    else:
        d.line([(10, 14), (10, 7), (14, 4), (18, 4), (22, 8), (22, 16)], fill=C["denim_dark"], width=3)
        d.line([(11, 12), (11, 8), (15, 5), (18, 5)], fill=C["denim_light"])
        d.polygon([(21, 18), (27, 11), (29, 11), (29, 14), (24, 23)], fill=C["denim_dark"])
        d.line([(22, 17), (27, 12)], fill=C["denim_light"], width=2)
        d.polygon([(6, 14), (10, 12), (22, 12), (25, 15), (25, 25), (21, 28), (8, 28), (5, 25)], fill=C["denim_dark"])
        d.rectangle((7, 15, 23, 24), fill=C["denim"])
        d.line([(8, 16), (8, 23)], fill=C["denim_light"], width=2)
        d.line([(10, 13), (20, 13)], fill=C["tool_metal_light"])
        d.rectangle((13, 11, 18, 12), fill=C["tool_metal"])
    return image


def held_icon(id, direction):
    image = canvas(size=(16, 16))
    d = ImageDraw.Draw(image)
    if id == "hoe":
        tip = (5, 3) if direction == "left" else (10, 3)
        draw_hoe(image, (7, 13), tip)
    elif id == "lettuce_seed":
        d.polygon([(4, 2), (11, 2), (12, 3), (12, 14), (3, 14), (3, 3)], fill=C["hat_dark"])
        d.rectangle((4, 3, 11, 12), fill=C["shirt"])
        d.rectangle((4, 3, 11, 4), fill=C["ribbon"])
        if direction == "up":
            d.line([(6, 7), (9, 7)], fill=C["hat_shade"])
            d.line([(6, 9), (9, 9)], fill=C["hat_shade"])
        else:
            d.ellipse((5, 6, 9, 10), fill=C["grass_dark"])
            d.ellipse((8, 6, 10, 9), fill=C["grass_light"])
    else:
        left = direction == "left"
        d.line([(4, 7), (4, 3), (8, 2), (11, 5), (11, 8)], fill=C["denim_dark"], width=2)
        d.line([(9 if left else 11, 9), (1 if left else 14, 6)], fill=C["denim_dark"], width=3)
        d.polygon([(4, 6), (10, 6), (12, 8), (12, 12), (10, 14), (4, 14), (2, 12), (2, 8)], fill=C["denim_dark"])
        d.rectangle((3, 8, 10, 12), fill=C["denim"])
        d.line([(4, 8), (4, 11)], fill=C["denim_light"])
        d.line([(5, 6), (9, 6)], fill=C["tool_metal_light"])
    return image


def main():
    for folder in ("terrain", "player", "effects", "items", "previews"):
        (ASSETS / folder).mkdir(parents=True, exist_ok=True)
    terrain_atlas = canvas(size=(128, 96))
    for row, kind in enumerate(("grass", "soil", "tilled")):
        for variant in range(4):
            tile = terrain(kind, variant)
            terrain_atlas.paste(tile, (variant * 32, row * 32))
            if variant == 0:
                tile.save(ASSETS / f"terrain/{kind}.png")
    terrain_atlas.save(ASSETS / "terrain/terrain.png")
    trees = canvas(size=(192, 112))
    for variant in range(2):
        trees.paste(woodland_tree(variant), (variant * 96, 0))
    trees.save(ASSETS / "terrain/woodland_trees.png")
    wooden_fence().save(ASSETS / "terrain/wooden_fence.png")
    # 경작 전 농지는 일반 길과 명도가 다른 흙으로 표시하되 고랑은 넣지 않는다.
    untilled_atlas = canvas(size=(128, 32))
    for variant in range(4):
        untilled_atlas.paste(terrain("ridge", variant), (variant * 32, 0))
    untilled_atlas.save(ASSETS / "terrain/untilled.png")
    tilled_atlas = canvas(size=(256, 32))
    for variant in range(8):
        tilled_atlas.paste(terrain("tilled", variant), (variant * 32, 0))
    tilled_atlas.save(ASSETS / "terrain/tilled_variants.png")
    tilled_connected = canvas(size=(256, 512))
    for neighbors in range(16):
        for variant in range(8):
            tilled_connected.paste(tilled_tile(variant, neighbors), (variant * 32, neighbors * 32))
    tilled_connected.save(ASSETS / "terrain/tilled_connected.png")
    masks = sorted({normalize(mask) for mask in range(256)})
    boundaries = canvas(size=(256, 192))
    for index, mask in enumerate(masks):
        boundaries.paste(transition(mask), ((index % 8) * 32, (index // 8) * 32))
    boundaries.save(ASSETS / "terrain/grass_soil.png")
    grass_corner_tips().save(ASSETS / "terrain/grass_corners.png")
    indices = [masks.index(normalize(mask)) for mask in range(256)]
    (ASSETS / "terrain/transition_layout.gd").write_text(
        '# tools/generate_assets.py가 생성한다. 직접 편집하지 않는다.\n'
        'extends RefCounted\n\nconst INDEX_BY_MASK = [\n' +
        ''.join('    ' + ', '.join(map(str, indices[i:i + 16])) + ',\n' for i in range(0, 256, 16)) + ']\n')
    sheet = canvas(size=(256, 128))
    for row, direction in enumerate(DIRECTIONS):
        for state, offset in (("idle", 0), ("walk", 4)):
            for frame in range(4):
                sheet.paste(character(direction, state, frame), ((offset + frame) * 32, row * 32))
    sheet.save(ASSETS / "player/farmer.png")
    hoe_sheet = canvas(size=(288, 192))
    for row, direction in enumerate(DIRECTIONS):
        for frame in range(6):
            hoe_sheet.paste(hoe_frame(direction, frame), (frame * 48, row * 48))
    hoe_sheet.save(ASSETS / "player/farmer_hoe.png")
    hands_sheet = canvas(size=(288, 192))
    hoe_tools = canvas(size=(288, 192))
    for row, direction in enumerate(DIRECTIONS):
        for frame in range(6):
            hands_sheet.paste(hands_frame(direction, frame), (frame * 48, row * 48))
            hoe_tools.paste(hoe_tool_frame(direction, frame), (frame * 48, row * 48))
    hands_sheet.save(ASSETS / "player/farmer_hands.png")
    hoe_tools.save(ASSETS / "items/hoe_work.png")
    held_sheet = canvas(size=(64, 48))
    for row, id in enumerate(("hoe", "lettuce_seed", "watering_can")):
        item_icon(id).save(ASSETS / f"items/{id}.png")
        for col, direction in enumerate(DIRECTIONS):
            held_sheet.paste(held_icon(id, direction), (col * 16, row * 16))
    held_sheet.save(ASSETS / "items/held_items.png")
    dust_sheet = canvas(size=(192, 32))
    for frame in range(6):
        dust_sheet.paste(dust_frame(frame), (frame * 32, 0))
    dust_sheet.save(ASSETS / "effects/hoe_dust.png")
    write_dust_frames()
    write_sprite_frames()
    manifest = {"tile_size": 32, "light": "upper_left", "palette": PALETTE,
                "terrain_rows": {"grass": 0, "soil": 1, "tilled": 2},
                "tilled_variants": {"count": 8, "columns": 8, "rows": 1},
                "tilled_connected": {"columns": 8, "rows": 16, "neighbor_bits": {"up": 1, "right": 2, "down": 4, "left": 8}},
                "transitions": {str(mask): i for i, mask in enumerate(masks)},
                "neighbors": [list(n) for n in NEIGHBORS], "player_rows": list(DIRECTIONS),
                "player_columns": {"idle": [0, 1, 2, 3], "walk": [4, 5, 6, 7]}}
    manifest["hoe"] = {"frame_size": 48, "columns": 6, "rows": list(DIRECTIONS), "fps": 8}
    manifest["hands"] = {"frame_size": 48, "columns": 6, "rows": list(DIRECTIONS), "fps": 8}
    manifest["items"] = {"icon_size": 32, "held_frame_size": 16, "held_rows": ["hoe", "lettuce_seed", "watering_can"], "directions": list(DIRECTIONS)}
    manifest["hoe_dust"] = {"frame_size": 32, "frames": 6, "fps": 14, "loop": False, "impact_frame": 3}
    (ASSETS / "manifest.json").write_text(json.dumps(manifest, indent=2) + '\n')
    # 원본 셀을 정수 배율로 확대해 검수용 시트도 함께 보관한다.
    sheet.resize((1024, 512), Image.Resampling.NEAREST).save(ASSETS / "previews/farmer_4x.png")
    hoe_sheet.resize((864, 576), Image.Resampling.NEAREST).save(ASSETS / "previews/hoe_3x.png")
    held_sheet.resize((384, 288), Image.Resampling.NEAREST).save(ASSETS / "previews/held_items_6x.png")
    dust_sheet.resize((768, 128), Image.Resampling.NEAREST).save(ASSETS / "previews/dust_4x.png")
    terrain_atlas.resize((512, 384), Image.Resampling.NEAREST).save(ASSETS / "previews/terrain_4x.png")
    tilled_atlas.resize((1024, 128), Image.Resampling.NEAREST).save(ASSETS / "previews/tilled_4x.png")
    boundaries.resize((768, 576), Image.Resampling.NEAREST).save(ASSETS / "previews/boundaries_3x.png")
    animation = []
    for tick in range(32):
        board = canvas(C["grass"], (128, 64))
        for row, state in enumerate(("idle", "walk")):
            frame = tick % 4 if state == "walk" else (1 if tick == 16 else (2 if tick > 20 else 0))
            for col, direction in enumerate(DIRECTIONS):
                board.alpha_composite(character(direction, state, frame), (col * 32, row * 32))
        animation.append(board.convert("RGB").resize((512, 256), Image.Resampling.NEAREST))
    animation[0].save(ASSETS / "previews/animations.gif", save_all=True, append_images=animation[1:],
                      duration=100, loop=0, optimize=False, disposal=2)
    hoe_animation = []
    for frame in range(6):
        board = canvas(C["soil"], (256, 64))
        for index, direction in enumerate(DIRECTIONS):
            origin = (index * 64 + 8, 8)
            if direction == "up":
                board.alpha_composite(hoe_tool_frame(direction, frame), origin)
            board.alpha_composite(hoe_frame(direction, frame), origin)
            if direction != "up":
                board.alpha_composite(hoe_tool_frame(direction, frame), origin)
            if frame >= 3:
                contact = {"down": (35, 41), "left": (12, 41), "right": (38, 36), "up": (35, 28)}[direction]
                board.alpha_composite(dust_frame((frame - 3) * 2), (index * 64 + 8 + contact[0] - 16, 8 + contact[1] - 24))
        hoe_animation.append(board.convert("RGB").resize((768, 192), Image.Resampling.NEAREST))
    hoe_animation[0].save(ASSETS / "previews/hoeing.gif", save_all=True, append_images=hoe_animation[1:],
                          duration=125, loop=0, optimize=False, disposal=2)
    print("Generated: terrain, 32 movement + 48 work body frames, separate item sprites and dust")


if __name__ == "__main__":
    main()
