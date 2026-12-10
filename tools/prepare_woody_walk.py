"""승인된 우디 걷기 시안(v4)을 주민 걷기 규격으로 옮긴다.

후처리 전용이다. 게임 실행·테스트에서 실행하지 않는다.
- 48×88px 셀(발 기준점 24,84)을 확대 없이 64×108px 셀(발 기준점 32,106)에 옮긴다.
- 정면 2번 프레임(두 발이 가장 모인 자세)을 필드 대기 원화 48×88px로 저장한다.
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets/concepts/woody/woody_walk_v4.png"
SRC_CELL = (48, 88)
SRC_FOOT = (24, 84)
DST_CELL = (64, 108)
DST_FOOT = (32, 106)
STAND_FRAME = (2, 0)  # (열, 행) 정면


def main() -> None:
    source = Image.open(SOURCE).convert("RGBA")
    dx, dy = DST_FOOT[0] - SRC_FOOT[0], DST_FOOT[1] - SRC_FOOT[1]
    sheet = Image.new("RGBA", (DST_CELL[0] * 4, DST_CELL[1] * 4))
    for row in range(4):
        for col in range(4):
            cell = source.crop((col * SRC_CELL[0], row * SRC_CELL[1], (col + 1) * SRC_CELL[0], (row + 1) * SRC_CELL[1]))
            sheet.alpha_composite(cell, (col * DST_CELL[0] + dx, row * DST_CELL[1] + dy))
    sheet.save(ROOT / "assets/npcs/woody_walk.png")
    col, row = STAND_FRAME
    stand = source.crop((col * SRC_CELL[0], row * SRC_CELL[1], (col + 1) * SRC_CELL[0], (row + 1) * SRC_CELL[1]))
    stand.save(ROOT / "assets/npcs/woody.png")


if __name__ == "__main__":
    main()
