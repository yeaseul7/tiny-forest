"""생성 원화를 분리하고 기존 손도끼 시트에서 프레임별 손잡이 방향과 위치를 읽는다."""
from pathlib import Path
from math import atan2, degrees
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "assets"
source = Image.open(ROOT / "concepts/crafting/source.png").convert("RGBA")
source.putalpha(source.getchannel("A").point(lambda a: 255 if a >= 180 else 0))
icons = ["items/mattock", "items/felling_axe", "structures/workbench", "ui/recipe_scroll",
         "ui/skill_farming", None, "ui/skill_foraging"]
for n, name in enumerate(icons):
    if name is None:  # 원화의 여섯 번째 칸은 이전 벌목 아이콘 자리다.
        continue
    x, y = n % 4, n // 4
    w, h = source.size
    crop = source.crop((x*w//4, y*h//2, (x+1)*w//4, (y+1)*h//2))
    crop = crop.crop(crop.getbbox())
    size = 48 if n == 2 else 32
    crop.thumbnail((size-2, size-2), Image.Resampling.NEAREST)
    frame = Image.new("RGBA", (size, size))
    frame.alpha_composite(crop, ((size-crop.width)//2, (size-crop.height)//2))
    frame.save(ROOT / (name+".png"))

def direction(pose):
    wood, steel = [], []
    for y in range(pose.height):
        for x in range(pose.width):
            r,g,b,a = pose.getpixel((x,y))
            if a and r > b+28:
                wood.append((x,y))
            elif a and b >= r and b > 45:
                steel.append((x,y))
    if not wood or not steel:
        return -45
    dx,dy = (sum(p[k] for p in steel)/len(steel)-sum(p[k] for p in wood)/len(wood) for k in (0,1))
    return degrees(atan2(dy,dx))

for tool in ("mattock", "felling_axe"):
    icon = Image.open(ROOT / ("items/"+tool+".png"))
    for mode in ("held", "work"):
        template = Image.open(ROOT / ("items/axe_"+mode+".png")).convert("RGBA")
        atlas = Image.new("RGBA", template.size)
        for y in range(0,atlas.height,64):
            for x in range(0,atlas.width,48):
                pose = template.crop((x,y,x+48,y+64))
                box = pose.getbbox()
                if not box:
                    continue
                # 픽셀 원화는 그대로 회전·축소하고 기준 포즈의 접점에 배치한다.
                rotated = icon.rotate(-45-direction(pose), Image.Resampling.NEAREST, expand=True)
                rotated = rotated.crop(rotated.getbbox())
                rotated = rotated.resize((box[2]-box[0],box[3]-box[1]),Image.Resampling.NEAREST)
                atlas.alpha_composite(rotated,(x+box[0],y+box[1]))
        atlas.save(ROOT / ("items/"+tool+"_"+mode+".png"))
