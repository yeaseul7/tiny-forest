"""이미지 생성 원본 시트의 프레임 분리·알파 정리·Nearest 규격화만 수행한다.
도형, 픽셀 원화, 신체 부위, 포즈를 그리지 않는다. 실행 전 sources/*.png가 필요하다.
"""
from pathlib import Path
import json
import statistics
from collections import deque
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/player/c_farmer'
DIRECTIONS = ('down', 'left', 'right', 'up')


def extract(name, columns, size, foot):
    source = Image.open(OUT / 'sources' / (name + '.png')).convert('RGBA')
    width, height = source.size
    alpha = source.getchannel('A').point(lambda a: 255 if a >= 180 else 0)
    source.putalpha(alpha)
    # 생성 시트의 여백은 균등하지 않을 수 있다. 연결 성분으로 실제 스프라이트를 분리한다.
    pixels = bytearray(alpha.tobytes())
    boxes = []
    for start in range(len(pixels)):
        if pixels[start] == 0:
            continue
        pixels[start] = 0
        pending = deque([start])
        left = right = start % width
        top = bottom = start // width
        area = 0
        while pending:
            i = pending.popleft()
            x, y = i % width, i // width
            left, right = min(left,x), max(right,x)
            top, bottom = min(top,y), max(bottom,y)
            area += 1
            for neighbor in (i-1 if x else -1, i+1 if x+1<width else -1, i-width, i+width):
                if 0 <= neighbor < len(pixels) and pixels[neighbor]:
                    pixels[neighbor] = 0
                    pending.append(neighbor)
        if area > 1000:
            boxes.append((left,top,right+1,bottom+1,area))
    if len(boxes) != columns*4:
        raise ValueError((name, '스프라이트 개수 불일치', len(boxes), columns*4))
    boxes.sort(key=lambda b:b[3])
    frames = []
    for row in range(4):
        row_boxes = sorted(boxes[row*columns:(row+1)*columns],key=lambda b:b[0])
        cells = [source.crop(box[:4]) for box in row_boxes]
        # 대기·준비 자세를 기준으로 한 행의 배율을 고정한다. 숙인 동작을 억지로 늘리지 않는다.
        scale = 56 / statistics.median(c.height for c in cells[:1 if columns == 6 else 4])
        for col, cell in enumerate(cells):
            target = cell.resize((max(1, round(cell.width*scale)), max(1, round(cell.height*scale))), Image.Resampling.NEAREST)
            # 부츠가 있는 아래쪽 띠를 읽어 발 중심을 정렬한다. 새로운 발 그림을 만들지 않는다.
            band = target.getchannel('A').crop((0, max(0, target.height-3), target.width, target.height)).getbbox()
            center = (band[0]+band[2])/2 if band else target.width/2
            x, y = round(foot[0]-center), foot[1]-target.height
            # 줄기를 놓지 않는 옆모습은 당김 자세의 짧아진 팔 길이만큼 손 접점을 맞춘다.
            if name == 'shake' and col == 1 and row in (1, 2):
                x += -7 if row == 1 else 7
            if x < 0 or y < 0 or x+target.width > size[0] or y+target.height > size[1]:
                raise ValueError((name, row, col, '프레임 범위를 벗어남', target.size, (x,y)))
            frame = Image.new('RGBA', size)
            frame.alpha_composite(target, (x,y))
            frames.append(frame)
    atlas = Image.new('RGBA', (columns*size[0], 4*size[1]))
    for i, frame in enumerate(frames):
        atlas.alpha_composite(frame, ((i%columns)*size[0], (i//columns)*size[1]))
    # 같은 시트의 팔레트만 제한하며 알파와 원본 픽셀 경계를 보존한다.
    alpha=atlas.getchannel('A')
    atlas=atlas.quantize(colors=64,method=Image.Quantize.FASTOCTREE,dither=Image.Dither.NONE).convert('RGBA')
    atlas.putalpha(alpha)
    atlas.save(OUT / (name+'.png'))
    return atlas


def write_frames():
    names=('movement','hoe','hands','water','plant','shake')
    lines=['[gd_resource type="SpriteFrames" load_steps=143 format=3]','']
    for i,name in enumerate(names):
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/player/c_farmer/{name}.png" id="{i+1}"]')
    animations=[]
    for row,direction in enumerate(DIRECTIONS):
        for state in ('idle','walk','hoe','hands','water','plant','shake'):
            size=(48,72) if state in ('idle','walk') else (72,96)
            count=4 if state in ('idle','walk') else 6
            if state == 'shake':
                count = 2
            resource=1 if state in ('idle','walk') else names.index(state)+1
            offset=4 if state=='walk' else 0
            refs=[]
            for col in range(count):
                id=f'{state}_{direction}_{col}'
                lines.extend(['',f'[sub_resource type="AtlasTexture" id="{id}"]',f'atlas = ExtResource("{resource}")',f'region = Rect2({(offset+col)*size[0]}, {row*size[1]}, {size[0]}, {size[1]})'])
                duration=(1.6,.12,.8,.8)[col] if state=='idle' else 1.0
                refs.append('{"duration": %s, "texture": SubResource("%s")}'%(duration,id))
            speed=1 if state=='idle' else 10 if state=='walk' else 8 if state in ('hoe','hands') else 6
            if state == 'shake':
                speed = 4
            animations.append('{"frames": [%s], "loop": %s, "name": &"%s_%s", "speed": %s}'%(', '.join(refs),'false' if state in ('water','plant') else 'true',state,direction,speed))
    lines.extend(['','[resource]','animations = ['+',\n'.join(animations)+']',''])
    (OUT/'frames.tres').write_text('\n'.join(lines))


def main():
    for name in ('movement','hoe','hands','water','plant'):
        extract(name,8 if name=='movement' else 6,(48,72) if name=='movement' else (72,96),(24,66) if name=='movement' else (36,78))
    extract('shake', 2, (72,96), (36,78))
    write_frames()
    print('C안 PNG 6종 분리·투명도·접지 정렬 완료')


if __name__ == '__main__':
    main()
