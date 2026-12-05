"""한국 호미 원화의 투명 배경·팔레트 정리와 C안 손 접점별 프레임 후처리."""
from math import atan2, cos, degrees, hypot, radians, sin
from pathlib import Path
import re

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/player/c_farmer'
MASTER_SCALE = 4
FRAME_SIZE = (72, 96)
# 32×32 아이콘 기준의 손잡이와 쇠날 끝 픽셀 중심.
GRIP = (6.5, 21.5)
TIP = (30.5, 17.5)

# movement.png의 48×72 셀 안에서 읽은 손바닥 중심. 대기 4장 다음에 걷기 4장.
CARRY_GRIPS = [
    [(33,49),(32,49),(33,48),(32,49), (33,48),(32,48),(33,48),(33,47)],
    [(27,49),(27,49),(27,48),(27,49), (30,48),(28,48),(31,48),(29,48)],
    [(20,49),(20,49),(21,48),(21,49), (17,48),(19,48),(17,48),(19,48)],
    [(15,49),(15,49),(14,47),(15,49), (14,49),(15,47),(14,49),(17,47)],
]
CARRY_ANGLES = [
    [48]*4 + [45,48,50,47],
    [38]*4 + [34,39,41,37],
    [38]*4 + [41,37,34,39],
    [48]*4 + [45,48,50,47],
]
# hoe.png 본체의 양손 접점과 3번 프레임의 먼지 접점(발 기준 논리 좌표).
WORK_GRIPS = [
    [(35,64),(36,48),(34,32),(35,69),(35,69),(36,64)],
    [(28,60),(24,45),(23,32),(21,65),(25,66),(28,59)],
    [(42,59),(48,44),(49,32),(49,64),(45,64),(42,59)],
    [(43,55),(41,51),(41,52),(41,58),(41,57),(43,55)],
]
CONTACTS = [(5,7), (-16,5), (17,0), (11,-8)]


def prepare_icon():
    source = Image.open(ROOT / 'assets/concepts/homi/source.png').convert('RGBA')
    source.putalpha(source.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    crop = source.crop(source.getbbox())
    crop.thumbnail((30*MASTER_SCALE, 30*MASTER_SCALE), Image.Resampling.NEAREST)
    master = Image.new('RGBA', (32*MASTER_SCALE, 32*MASTER_SCALE))
    master.paste(crop, ((master.width-crop.width)//2, (master.height-crop.height)//2))
    alpha = master.getchannel('A')
    colors = master.convert('RGB').quantize(20, dither=Image.Dither.NONE).convert('RGBA')
    colors.putalpha(alpha)
    colors.resize((32, 32), Image.Resampling.NEAREST).save(ROOT / 'assets/items/hoe.png')
    return colors


def tool_pose(master, grip, angle, scale, mirror):
    # 출력 손바닥 중심을 원화의 손잡이에 대응시켜 Nearest로 한 번만 샘플링한다.
    cx, cy = grip
    rad = radians(angle)
    k = MASTER_SCALE / scale
    a, b = mirror*cos(rad)*k, sin(rad)*k
    d, e = -mirror*sin(rad)*k, cos(rad)*k
    mapping = (a, b, GRIP[0]*MASTER_SCALE-a*cx-b*cy,
               d, e, GRIP[1]*MASTER_SCALE-d*cx-e*cy)
    return master.transform(FRAME_SIZE, Image.Transform.AFFINE, mapping,
                            resample=Image.Resampling.NEAREST)


def prepare_carry(master):
    body = Image.open(OUT / 'movement.png').getchannel('A')
    atlas = Image.new('RGBA', (8*72, 4*96))
    for row, grips in enumerate(CARRY_GRIPS):
        scale = 0.86 if row in (1, 2) else 0.78
        mirror = -1 if row in (2, 3) else 1
        for col, (x, y) in enumerate(grips):
            frame = tool_pose(master, (x+12.5, y+12.5), CARRY_ANGLES[row][col], scale, mirror)
            # 본체와 도구의 발 기준점 차이는 (12,12). 손·소매 뒤로 들어가는 부분을 지운다.
            silhouette = Image.new('L', FRAME_SIZE)
            silhouette.paste(body.crop((col*48, row*72, (col+1)*48, (row+1)*72)), (12, 12))
            frame.putalpha(ImageChops.subtract(frame.getchannel('A'), silhouette))
            atlas.paste(frame, (col*72, row*96))
    atlas.save(OUT / 'hoe_carry.png')


def prepare_work(master):
    body = Image.open(OUT / 'hoe.png').getchannel('A')
    atlas = Image.new('RGBA', body.size)
    blade_x, blade_y = TIP[0]-GRIP[0], TIP[1]-GRIP[1]
    for row, grips in enumerate(WORK_GRIPS):
        mirror = -1 if row == 1 else 1
        dust_x, dust_y = CONTACTS[row]
        hand_x, hand_y = grips[3]
        dx = mirror * (36 + 1.5*dust_x - hand_x)
        dy = 78 + 1.5*dust_y - hand_y
        scale = hypot(dx, dy) / hypot(blade_x, blade_y)
        impact = degrees(atan2(dy, dx) - atan2(blade_y, blade_x))
        angles = [15, -4, -27, impact, impact-12, 15]
        for col, (grip, angle) in enumerate(zip(grips, angles)):
            frame = tool_pose(master, grip, angle, scale, mirror)
            # 앞쪽으로 들어 올리는 순간에도 자루는 손가락 아래를 지난다.
            hand_x, hand_y = map(round, grip)
            left, top = hand_x-3, hand_y-3
            hand = body.crop((col*72+left, row*96+top, col*72+hand_x+4, row*96+hand_y+4))
            mask = Image.new('L', FRAME_SIZE)
            mask.paste(hand, (left, top))
            frame.putalpha(ImageChops.subtract(frame.getchannel('A'), mask))
            atlas.paste(frame, (col*72, row*96))
    atlas.save(OUT / 'hoe_tool.png')


def region(match):
    x, y = map(int, match.groups())
    return f'region = Rect2({x//48*72}, {y//64*96}, 72, 96)'


def main():
    master = prepare_icon()
    prepare_carry(master)
    prepare_work(master)
    frames = (ROOT / 'assets/items/hoe_frames.tres').read_text()
    frames = frames.replace('res://assets/items/hoe_held.png', 'res://assets/player/c_farmer/hoe_carry.png')
    frames = frames.replace('res://assets/items/hoe_work.png', 'res://assets/player/c_farmer/hoe_tool.png')
    frames, count = re.subn(r'region = Rect2\((\d+), (\d+), 48, 64\)', region, frames)
    assert count == 56
    (OUT / 'hoe_tool_frames.tres').write_text(frames)


if __name__ == '__main__':
    main()
