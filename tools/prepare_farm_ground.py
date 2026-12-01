"""승인된 환경·흙 원화에서 지형 텍스처와 연결 마스크를 분리해 시트에 배치한다."""
from pathlib import Path
import re

from PIL import Image, ImageChops, ImageColor, ImageFilter, ImageOps

ASSETS = Path(__file__).resolve().parents[1] / "assets"
TERRAIN = ASSETS / "terrain"
NEAREST = Image.Resampling.NEAREST
MEADOW = Image.open(ASSETS / "concepts/meadow-palette.png").convert("RGB")
SOIL = Image.open(ASSETS / "concepts/soil/reference.png").convert("RGB")
CLODS = Image.open(ASSETS / "concepts/terrain-environment-v1.png").convert("RGB")

GRASS = "678e44 739846 7ca24b 80a64d 85aa50 8aae53"
PATH = "ad743f bb8547 c48e4c cc9852 d39f58 d9a65e"
FLAT = "97663f a27045 a87548 ad7b4b b2804e b88553"
DRY = "754a30 825536 905f3b 9d6940 a87247 b17c4d"
WET = "533c2e 604332 694a35 755039 805940 896246"


def palette(image, shades, breaks=None):
    colors = [ImageColor.getrgb("#" + color) for color in shades.split()]
    tone = image.convert("L")
    if breaks is None:
        # 재질마다 원화의 밝기 범위가 달라 같은 명암 단계에 맞춘다.
        tone = ImageOps.autocontrast(tone, cutoff=2)
        breaks = (42, 85, 127, 170, 213)
    lookup = [colors[sum(value > cut for cut in breaks)] for value in range(256)]
    channels = [tone.point([rgb[channel] for rgb in lookup]) for channel in range(3)]
    return Image.merge("RGB", channels).convert("RGBA")


def sheet(tiles):
    result = Image.new("RGBA", (32 * len(tiles), 32))
    for i, tile in enumerate(tiles):
        result.paste(tile, (i * 32, 0))
    return result


def quarters(image):
    return [image.crop((x, y, x + 32, y + 32)) for y in (0, 32) for x in (0, 32)]


# 원화 배경을 제거한 첫 번째 흙덩이의 윤곽. 농지 외곽·고랑·물자국이 공유한다.
outline = SOIL.crop((14, 11, 403, 400)).getchannel("R").point(lambda v: 255 if v > 115 else 0)


def joint(mask):
    single = outline.resize((32, 32), NEAREST)
    result = Image.new("L", (32, 32), 255)
    # 연결된 쪽은 같은 원화의 중앙 단면, 열린 쪽은 실제 가장자리를 취한다.
    for x, y, hor, vert, diag in [(0, 0, 8, 1, 128), (16, 0, 2, 1, 16),
                                  (0, 16, 8, 4, 64), (16, 16, 2, 4, 32)]:
        if mask & hor and mask & vert:
            if not mask & diag:
                cx, cy = (0 if x == 0 else 29), (0 if y == 0 else 29)
                result.paste(single.crop((cx, cy, cx + 3, cy + 3)), (cx, cy))
            continue
        sx = 8 if mask & hor else x
        sy = 8 if mask & vert else y
        result.paste(single.crop((sx, sy, sx + 16, sy + 16)), (x, y))
    return result


# 같은 재질의 표본끼리 가장자리 세 픽셀을 맞춰 타일 경계에 명암선이 생기지 않게 한다.
def match_edges(tiles):
    grain = tiles[0].crop((5, 5, 21, 21))
    repeat = Image.new("RGBA", (32, 32))
    repeat.paste(grain)
    repeat.paste(ImageOps.mirror(grain), (16, 0))
    repeat.paste(ImageOps.flip(repeat.crop((0, 0, 32, 16))), (0, 16))
    ramp = Image.linear_gradient("L").resize((32, 32)).point(lambda v: min(255, v * 9))
    edge = ImageChops.darker(ramp, ImageOps.flip(ramp))
    interior = ImageChops.darker(edge, edge.transpose(Image.Transpose.ROTATE_90))
    return [Image.composite(tile, repeat, interior) for tile in tiles]


def main():
    meadow = MEADOW.crop((60, 60, 386, 386)).filter(ImageFilter.MedianFilter(5))
    grass = palette(meadow.resize((64, 64), NEAREST), GRASS, (142, 155, 172, 181, 189))
    path = palette(MEADOW.crop((505, 61, 831, 387)).resize((64, 64), NEAREST), PATH)
    samples = [CLODS.crop((x, y, x + 98, y + 98)).resize((32, 32), NEAREST)
               for y in (329, 437) for x in (616, 689, 763, 842)]
    flat = [palette(tile, FLAT) for tile in samples[:4]]
    dry = [palette(tile, DRY) for tile in samples]
    wet = [palette(tile, WET) for tile in samples]
    grasses = match_edges(quarters(grass))
    flat, dry, wet = map(match_edges, (flat, dry, wet))
    terrain = Image.new("RGBA", (128, 96))
    for row, tiles in enumerate([grasses, quarters(path), dry[:4]]):
        terrain.paste(sheet(tiles), (0, 32 * row))
    terrain.save(TERRAIN / "terrain.png")
    grasses[0].save(TERRAIN / "grass.png")
    quarters(path)[0].save(TERRAIN / "soil.png")
    sheet(flat).save(TERRAIN / "untilled.png")
    dry[0].save(TERRAIN / "tilled.png")
    sheet(dry).save(TERRAIN / "tilled_variants.png")

    masks = list(map(int, re.findall(r"\d+", (TERRAIN / "transition_layout.gd").read_text().split("= [")[1])))
    grown = Image.new("RGBA", (256, 1536))
    watered = Image.new("RGBA", grown.size)
    for index in range(47):
        # 같은 행을 참조하는 이웃 조합은 유효한 모서리 모양이 같다.
        neighbors = masks.index(index)
        alpha = joint(neighbors)
        for v in range(8):
            pos = (32 * v, 32 * index)
            grown.paste(Image.composite(dry[v], flat[v % 4], alpha), pos)
            tile = wet[v].copy()
            tile.putalpha(alpha)
            watered.paste(tile, pos)
    grown.save(TERRAIN / "tilled_natural.png")
    watered.save(TERRAIN / "wet_natural.png")

    # 9분할 외곽 장식. 중앙은 투명하고 네 모서리와 흙의 얇은 턱만 남긴다.
    mask = outline.resize((96, 96), NEAREST)
    rim = grass.resize((96, 96), NEAREST)
    rim_texture = palette(SOIL.crop((14, 11, 403, 400)).resize((96, 96), NEAREST), FLAT)
    rim.paste(rim_texture, mask=mask)
    rim.putalpha(ImageOps.invert(mask.filter(ImageFilter.MinFilter(3))))
    rim.save(TERRAIN / "bed_rim.png")

    # 환경 원화 우하단 오솔길에서 흙과 양쪽 풀잎의 실제 윤곽을 함께 분리한다.
    trail = CLODS.transform((32, 32), Image.Transform.QUAD,
                            (1264, 833, 1266, 902, 1482, 902, 1441, 833), NEAREST)
    profile = Image.new("L", trail.size)
    profile.putdata([255 if r > g * 1.14 else 0 for r, g, b in trail.getdata()])
    lane = palette(trail, PATH)
    lane.putalpha(profile)
    # 입구의 위쪽은 밭과 같은 흙 조각, 아래쪽은 길과 같은 단면으로 접속한다.
    grain = ImageOps.autocontrast(trail.convert("L")).point(lambda v: (v - 128) // 2 + 128)
    depth = Image.linear_gradient("L").resize((32, 32))
    depth = ImageChops.add(depth, grain, offset=-128).point(lambda v: max(0, min(255, (v - 12) * 1.25)))
    entry = Image.composite(lane, flat[1], depth)
    top_edge = outline.resize((32, 32), NEAREST).crop((0, 0, 32, 24)).resize((32, 32), NEAREST)
    entry.putalpha(ImageChops.darker(profile, top_edge))
    ribbon = Image.new("RGBA", (32, 64))
    ribbon.paste(entry)
    ribbon.paste(lane, (0, 32))
    ribbon.save(TERRAIN / "footpath.png")


if __name__ == "__main__":
    main()
