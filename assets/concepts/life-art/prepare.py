"""ImageGen 원본 분리, 최근접 정렬 및 검수용 파일 작성. 게임 경로에는 쓰지 않는다."""
from pathlib import Path
from PIL import Image
import math
import re

BASE = Path(__file__).resolve().parent
ASSETS = BASE.parents[1]
NEAR = Image.Resampling.NEAREST
CELLS = {
    'farm': 'nursery seed_press greenhouse sap_tap chair log_bench kiln treehouse dryer hive berry_bush flower_patch',
    'yard': 'gate path_stone platform garden_lamp flowerbed stall pavilion market_bell gate_open garden_lamp_lit stall_full chest_upgrade',
    'materials': 'plank hardwood timber beam sap syrup charcoal master_axe meadow_flower herb bouquet tea',
    'forest': 'oyster shiitake skewer dried honey wax candy candle honey_cookie berry_start wildflower_seeds moth'
}
FIELD = CELLS['farm'].split() + CELLS['yard'].split()[:-1]
IN_BAG = {'berry_start': 'berry_bush', 'wildflower_seeds': 'flower_patch'}
BIG = {'greenhouse', 'pavilion', 'treehouse'}
ALTERNATE = {'gate_open', 'garden_lamp_lit', 'stall_full'}

def clean(im):
    im = im.convert('RGBA')
    mask = im.getchannel('A').point(lambda a: 255 if a >= 140 else 0)
    im.putalpha(mask)
    return Image.composite(im, Image.new('RGBA', im.size), mask)

def fit(im, edge):
    w,h = im.size
    return im.resize((round(w * edge/max(w,h)), round(h * edge/max(w,h))), NEAR)

def save(im, folder, name):
    assert set(im.getchannel('A').getdata()) == {0,255}, name
    path = BASE/folder/(name+'.png')
    path.parent.mkdir(exist_ok=True)
    im.save(path, optimize=True)

def atlas():
    for key, sequence in CELLS.items():
        image = Image.open(BASE/'sources'/f'{key}.png')
        assert image.size == (1448,1086)
        for i, name in enumerate(sequence.split()):
            x,y = (i%4)*362, (i//4)*362
            part = clean(image.crop((x,y,x+362,y+362)))
            l,t,r,b = part.getbbox()
            assert 0 < l < r < 362 and 0 < t < b < 362
            part = part.crop((l,t,r,b))
            if name in FIELD:
                field = fit(part, 48 if name in BIG else 30)
                save(field, 'structures', name)
            if name == 'moth':
                save(fit(part,10), 'effects', name)
            elif name not in ALTERNATE and name not in IN_BAG.values():
                name = IN_BAG.get(name, name)
                small = fit(part, 26)
                icon = Image.new('RGBA', (32,32))
                icon.paste(small, ((33-small.width)//2, (33-small.height)//2))
                save(icon,'items',name)

# 기존 프레임의 자루 끝점과 도끼머리 중심. 좌우 반전은 날이 향하는 방향이다.
WORK = [
    [(19,44,34,35,1),(22,36,28,18,1),(25,24,17,8,1),(20,43,32,57,1),(22,42,28,59,1),(19,41,37,43,1)],
    [(22,43,8,31,0),(16,34,9,17,0),(15,25,16,6,1),(18,40,2.8,44,0),(19,41,3.5,46,0),(23,36,5,37,0)],
    [(25,42,39,31,1),(30,33,38,16,1),(32,25,31,6,0),(29,40,45,44,1),(27,40,43,46,1),(24,35,41,37,1)],
    [(28,36,38,19,1),(26,30,29,11,1),(31,29,23,11,1),(25,34,41,26,1),(25,35,42,28,1),(27,36,40,20,1)]
]

def axe():
    art = clean(Image.open(BASE/'sources/axe.png'))
    # 785×2003 원본에서 자루 끝과 도끼머리 중심에 맞춰 회전한다.
    for mode, n in [('held', 8), ('work', 6)]:
        sheet = Image.new('RGBA',(n*48,256))
        for row in range(4):
            for col in range(n):
                if mode == 'held':
                    dy = [0,0,1,0,0,-1,0,-1][col]
                    x,y,hx,hy,flip = (21,38+dy,8,44+dy,0) if row == 1 else (26,38+dy,39,44+dy,1)
                else:
                    x,y,hx,hy,flip = WORK[row][col]
                length = math.hypot(hx-x,hy-y)
                ux,uy = (hx-x)/length,(hy-y)/length
                # 최근접 역변환 한 번으로 회전·접점 이동·배율을 함께 적용한다.
                sx = (389 / (10 if mode == 'work' else 8)) * (-1 if flip else 1)
                sy = 1570 / length
                m = (-uy*sx, ux*sx, 442+sx*(uy*x-ux*y),
                     -ux*sy,-uy*sy, 1870+sy*(ux*x+uy*y))
                pose = art.transform((48,64), Image.Transform.AFFINE, m, NEAR)
                sheet.paste(pose,(col*48,row*64))
        save(sheet,'items','master_axe_'+mode)
    template = (ASSETS/'items/felling_axe_frames.tres').read_text()
    frames = re.sub(' uid="uid://[^"]+"', '', template)
    frames = frames.replace('res://assets/items/felling_axe_', 'res://assets/items/life/master_axe_')
    (BASE/'items/master_axe_frames.tres.template').write_text(frames)

if __name__ == '__main__':
    atlas()
    axe()
