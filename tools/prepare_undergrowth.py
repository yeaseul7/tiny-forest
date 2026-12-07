"""생성 원화의 여백을 분리해 계절별 32px 배경 타일로 후처리한다."""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / 'assets/concepts/seasonal-undergrowth'
TERRAIN = ROOT / 'assets/terrain'
# 같은 행 안에서도 밑변 폭과 접지 높이를 달리 한다. 돌은 식생과 한 셀이다.
WIDTHS = [16, 20, 25, 22, 20, 17, 24, 21, 25, 20, 28, 30, 21, 25, 21, 26, 22, 25, 22, 24]
HEIGHTS = [8, 10, 9, 11, 16, 20, 17, 12, 11, 9, 18, 13, 10, 11, 9, 11, 10, 12, 10, 10]
# 가장 가까운 빈 행·열에서 자른 원화 경계. 겨울 넷째 행의 눈이 셀 아래까지 내려온다.
WINTER_ROWS = [0, 280, 561, 841, 1105, 1402]


def shrink_patch(tile, width, height):
    factor = min(width / tile.width, height / tile.height)
    size = (max(1, round(tile.width * factor)), max(1, round(tile.height * factor)))
    samples = tile.resize((size[0] * 3, size[1] * 3), Image.Resampling.NEAREST)
    result = Image.new('RGBA', size)
    # 작은 타일에서도 가는 줄기가 끊어지지 않게 3×3 표본 중 중앙에 가까운 원화색을 취한다.
    offsets = [(1,1), (0,1), (2,1), (1,0), (1,2), (0,0), (0,2), (2,0), (2,2)]
    for y in range(size[1]):
        for x in range(size[0]):
            group = [samples.getpixel((3*x+dx, 3*y+dy)) for dx, dy in offsets]
            covered = [c for c in group if c[3]]
            if group[0][3] or len(covered) >= 3:
                result.putpixel((x, y), covered[0])
    return result


def prepare(season):
    folder = TERRAIN if season == 'spring' else TERRAIN / 'seasons' / season
    src = Image.open(SOURCES / (season + '.png')).convert('RGBA')
    threshold = 155 if season == 'spring' else 100
    src.putalpha(src.getchannel('A').point(lambda a: 255 if a >= threshold else 0))
    cols = [round(i * src.width / 4) for i in range(5)]
    rows = WINTER_ROWS if season == 'winter' else [round(i * src.height / 5) for i in range(6)]
    # 기존 계절 원화에서만 색을 뽑는다. 꽃잎·서리의 밝은 색도 팔레트에 포함한다.
    tree_dir = ROOT / 'assets/structures'
    if season != 'spring':
        tree_dir = tree_dir / 'seasons' / season
    colors = set()
    for path in [folder / 'terrain.png', folder / 'meadow_details.png',
                 folder / 'spring_wildflowers.png', tree_dir / 'cherry_blossom_trees.png']:
        im = Image.open(path).convert('RGBA')
        if path.name == 'terrain.png':
            im = im.crop((0, 0, im.width, 32))
        colors.update(rgb[:3] for rgb in im.getdata() if rgb[3] == 255)
    palette = sorted(colors)
    canvas = Image.new('RGBA', (128, 160))
    for i, (width, height) in enumerate(zip(WIDTHS, HEIGHTS)):
        x, y = i % 4, i // 4
        tile = src.crop((cols[x], rows[y], cols[x+1], rows[y+1]))
        tile = tile.crop(tile.getbbox())
        tile = shrink_patch(tile, width, height)
        # 투명 픽셀의 배경색이 팔레트 선택에 끼어들지 않게 한다.
        values = tile.quantize(16, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE).convert('RGBA')
        mapped = {}
        for c in set(values.getdata()):
            target = c[:3]
            if season == 'spring' and c[1] >= c[0] - 4:
                # 밝은 원화에서 어린 잎만 기존 봄 잔디 명도에 맞춘다. 분홍 꽃잎은 보존한다.
                target = (c[0] * 0.71, c[1] * 0.81, c[2] * 0.52)
            mapped[c] = min(palette, key=lambda rgb: sum((a-b)**2 for a,b in zip(rgb,target))) + (255,)
        values.putdata([mapped[c] for c in values.getdata()])
        values.putalpha(tile.getchannel('A'))
        offset_x = [0, -2, 1, 2][i % 4]
        baseline = [24, 26, 23, 25][(i + y) % 4]
        canvas.paste(values, (x*32 + (32-tile.width)//2 + offset_x, y*32 + baseline-tile.height))
    canvas.save(folder / 'undergrowth.png')


if __name__ == '__main__':
    for name in ['spring', 'summer', 'autumn', 'winter']:
        prepare(name)
