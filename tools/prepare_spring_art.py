"""이미지 생성 원본의 자르기·투명도 정리·Nearest 규격화. 원화를 그리지 않는다."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / 'assets/concepts/spring-sources'


def prepare(name, count, cell, limits, baseline, destination):
    original = Image.open(SOURCES / (name + '.png')).convert('RGBA')
    sheet = Image.new('RGBA', (cell[0] * count, cell[1]))
    for col in range(count):
        part = original.crop((round(col * original.width / count), 0,
                              round((col + 1) * original.width / count), original.height))
        part.putalpha(part.getchannel('A').point(lambda a: 255 if a >= 200 else 0))
        box = part.getbbox()
        assert box is not None
        part = part.crop(box)
        ratio = min(limits[0] / part.width, limits[1] / part.height)
        part = part.resize((round(part.width * ratio), round(part.height * ratio)), Image.Resampling.NEAREST)
        x, y = (cell[0] - part.width) // 2, baseline - part.height
        assert x >= 0 and y >= 0
        sheet.alpha_composite(part, (col * cell[0] + x, y))
    alpha = sheet.getchannel('A')
    sheet = sheet.quantize(colors=48, method=Image.Quantize.FASTOCTREE,
                           dither=Image.Dither.NONE).convert('RGBA')
    sheet.putalpha(alpha)
    sheet.save(ROOT / destination)


def main():
    prepare('trees', 2, (96, 112), (88, 100), 102, 'assets/structures/cherry_blossom_trees.png')
    prepare('flowers', 4, (32, 32), (21, 17), 29, 'assets/terrain/spring_wildflowers.png')
    print('봄 PNG 후처리 완료: 벚꽃 2종, 야생화 4종')


if __name__ == '__main__':
    main()
