"""가방 물뿌리개 PNG를 C안 캐릭터의 대기·걷기 손 위치에 맞춰 배치한다."""
from pathlib import Path

from PIL import Image, ImageChops

from align_c_farmer_tools import CARRY_GRIPS


ROOT = Path(__file__).resolve().parents[1]
FRAME = (72, 96)
BODY_FRAME = (48, 72)
BODY_INSET = (12, 12)  # 두 시트의 발 기준점 (36,78)과 (24,66)의 차이


def main():
    # 가방용 원본 비교판의 중앙 칸에서 물뿌리개만 분리한다.
    source = Image.open(ROOT / "assets/concepts/inventory/tools.png").convert("RGBA")
    cell = source.crop((source.height, 0, 2 * source.height, source.height))
    cell.putalpha(cell.getchannel("A").point(lambda a: 255 if a >= 128 else 0))
    can = cell.crop(cell.getbbox()).resize((19, 16), Image.Resampling.NEAREST)
    icon = Image.open(ROOT / "assets/items/watering_can.png").convert("RGBA")
    colors = sorted({pixel[:3] for pixel in icon.getdata() if pixel[3]})
    palette = Image.new("P", (1, 1))
    palette.putpalette([channel for color in colors for channel in color])
    tinted = can.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
    tinted.putalpha(can.getchannel("A"))
    can = tinted
    body = Image.open(ROOT / "assets/player/c_farmer/movement.png").getchannel("A")
    # 19×16px 휴대 원화 안에서 손잡이 윗면 중앙을 잡는다.
    grip_x, grip_y = 13, 1
    sheet = Image.new("RGBA", (8 * FRAME[0], 4 * FRAME[1]))

    for direction, grips in enumerate(CARRY_GRIPS):
        mirrored = direction in (0, 2)  # 정면은 몸 바깥, 측면은 진행 방향으로 주둥이를 둔다.
        sprite = can.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if mirrored else can
        handle_x = can.width - 1 - grip_x if mirrored else grip_x
        for column, (hand_x, hand_y) in enumerate(grips):
            x = hand_x + BODY_INSET[0]
            y = hand_y + BODY_INSET[1]
            frame = Image.new("RGBA", FRAME)
            frame.paste(sprite, (x - handle_x, y - 1 - grip_y))

            # 손바닥과 겹치는 손잡이만 가려서 손가락이 앞에 오게 한다.
            source_x = column * BODY_FRAME[0] + hand_x
            source_y = direction * BODY_FRAME[1] + hand_y
            fingers = body.crop((source_x - 3, source_y - 2, source_x + 4, source_y + 3))
            alpha = frame.getchannel("A")
            overlap = (x - 3, y - 2, x + 4, y + 3)
            alpha.paste(ImageChops.subtract(alpha.crop(overlap), fingers), overlap)
            frame.putalpha(alpha)
            sheet.paste(frame, (column * FRAME[0], direction * FRAME[1]))

    sheet.save(ROOT / "assets/items/watering_can_held.png")


if __name__ == "__main__":
    main()
