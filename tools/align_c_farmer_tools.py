"""기존 승인 호미 PNG를 C안 손 접점에 평행 이동하는 후처리. 원화를 그리지 않는다."""
from pathlib import Path
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/player/c_farmer'
# 새 원본(72×96)에서 검수한 양손의 자루 접점. 방향 순서는 아래·왼쪽·오른쪽·위.
HANDS=[[(35,64),(36,48),(34,32),(35,69),(35,69),(36,64)],
       [(28,60),(24,45),(23,32),(21,65),(25,66),(28,59)],
       [(42,59),(48,44),(49,32),(49,64),(45,64),(42,59)],
       [(45,48),(43.5,39),(43.5,37.5),(43.5,51),(43.5,49.5),(45,48)]]
OLD=[[(30,37),(29,29),(29,28),(29,44),(29,43),(30,37)],
     [(18,37),(19,29),(19,28),(18,43),(18,42),(18,37)],
     [(30,37),(29,29),(29,28),(30,43),(30,42),(30,37)],
     [(30,32),(29,26),(29,25),(29,34),(29,33),(30,32)]]

def main():
    source=Image.open(ROOT/'assets/items/hoe_work.png').convert('RGBA')
    atlas=Image.new('RGBA',source.size)
    for row in range(4):
        for col in range(6):
            frame=source.crop((col*48,row*64,col*48+48,row*64+64))
            dx=round(HANDS[row][col][0]/1.5-OLD[row][col][0])
            dy=round(HANDS[row][col][1]/1.5-OLD[row][col][1])
            box=frame.getbbox()
            assert box[0]+dx>=0 and box[1]+dy>=0 and box[2]+dx<=48 and box[3]+dy<=64
            moved=Image.new('RGBA',(48,64))
            moved.alpha_composite(frame,(dx,dy))
            atlas.alpha_composite(moved,(col*48,row*64))
    atlas.save(OUT/'hoe_tool.png')
    frames=(ROOT/'assets/items/hoe_frames.tres').read_text().replace('res://assets/items/hoe_work.png','res://assets/player/c_farmer/hoe_tool.png')
    (OUT/'hoe_tool_frames.tres').write_text(frames)

if __name__=='__main__': main()
