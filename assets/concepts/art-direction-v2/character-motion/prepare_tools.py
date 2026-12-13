"""승인 도구 PNG와 생성 물줄기를 각 본체 프레임의 손·타격 위치에 배치한다."""
import argparse
from math import atan2, cos, hypot, radians, sin
from pathlib import Path
import json

from PIL import Image, ImageChops

from prepare_body import HERE, NEAREST, read_png, save_atlas, select_cells

ROOT = HERE.parents[3]
SIZE = (72, 96)
PLAYER_ART = Path("assets/player/c_farmer")
ITEM_ART = Path("assets/items")
# 새 가방 원화 32×32에서 읽은 손잡이·쇠날 끝·주둥이 중앙.
HOE_GRIP = (9.5, 22.5)
HOE_TIP = (26.0, 8.5)
CAN_GRIP = (25.5, 10.5)
CAN_SPOUT = (4.5, 11.5)
HOE_BEARINGS = (
    (25, -25, -75, 0, 74, 25),
    (151, -136, -126, 0, 130, 151),
    (27, -29, -60, 0, 54, 27),
    (-4, -25, -48, 0, 24, -4),
)


def offset_of(point, relative):
    return point[0] - relative[0], point[1] - relative[1]


def pose_tool(icon, root, grip, angle, scale, flip):
    """원화의 손잡이가 본체 손바닥에 오도록 최근접 역변환으로 한 번만 샘플링한다."""
    cx, cy = grip
    cosine, sine = cos(angle), sin(angle)
    a, b = flip * cosine / scale, flip * sine / scale
    d, e = -sine / scale, cosine / scale
    transform = (a, b, root[0] - a*cx - b*cy, d, e, root[1] - d*cx - e*cy)
    return icon.transform(SIZE, Image.Transform.AFFINE, transform, resample=NEAREST)


def transformed_point(source, root, grip, angle, scale, flip):
    dx, dy = offset_of(source, root)
    dx *= flip
    return (grip[0] + scale * (dx * cos(angle) - dy * sin(angle)),
            grip[1] + scale * (dx * sin(angle) + dy * cos(angle)))


def body_frame(body, column, row, size, inset=(0, 0)):
    width, height = size
    frame = Image.new("RGBA", SIZE)
    source = (column*width, row*height, (column+1)*width, (row+1)*height)
    frame.paste(body.crop(source), inset)
    return frame


def hide_behind_fingers(tool, body, grip):
    x, y = map(round, grip)
    pin = (x-3, y-3, x+4, y+4)
    alpha = tool.getchannel("A")
    fingers = body.getchannel("A").crop(pin)
    alpha.paste(ImageChops.subtract(alpha.crop(pin), fingers), pin)
    tool.putalpha(alpha)
    return tool


def author_stream(source, origin, landing):
    """기존 물줄기 그림을 새 주둥이와 바닥 접점에 맞춰 크기·위치만 조정한다."""
    start = source.getchannel("A").crop((0, 0, source.width, max(2, source.height // 8))).getbbox()
    end = source.getchannel("A").crop(
        (0, source.height - max(2, source.height // 8), source.width, source.height)
    ).getbbox()
    source_top = (start[0] + start[2]) / 2
    source_bottom = (end[0] + end[2]) / 2
    height = max(5.0, landing[1] - origin[1])
    # 줄기 옆 픽셀 간격을 좁히되 물방울의 가로 폭과 명암 차이를 보존한다.
    sx = min(0.20, 13 / source.width)
    inv_y = source.height / height
    skew = (source_bottom - source_top) * inv_y / source.height - (landing[0] - origin[0]) / (height * sx)
    transform = (1 / sx, skew, source_top - origin[0] / sx - skew * origin[1],
                 0, inv_y, -origin[1] * inv_y)
    return source.transform(SIZE, Image.Transform.AFFINE, transform, resample=NEAREST)


def masters():
    return (read_png(ROOT / ITEM_ART / "hoe.png"),
            read_png(ROOT / ITEM_ART / "watering_can.png"))


def build_carry(body, hands, hoe, can, output):
    hoes, cans = [], []
    for row, positions in enumerate(hands):
        hoe_row, can_row = [], []
        flip = -1 if row in (0, 2) else 1
        for column, (x, y) in enumerate(positions):
            grip = (x+12, y+12)
            frame = body_frame(body, column, row, (48, 72), (12, 12))
            # 왼쪽에서는 작업 쪽으로, 정면·오른쪽에서는 시작 자세와 같은 방향으로 든다.
            can_pose = pose_tool(can, CAN_GRIP, grip, 0.0, 0.71, flip)
            rake = pose_tool(hoe, HOE_GRIP, grip, radians(45 if row in (0, 2) else -42),
                             0.84, 1 if row in (0, 2) else -1)
            can_row.append(hide_behind_fingers(can_pose, frame, grip))
            hoe_row.append(hide_behind_fingers(rake, frame, grip))
        hoes.append(hoe_row)
        cans.append(can_row)
    save_atlas(output / PLAYER_ART / "hoe_carry.png", hoes, SIZE)
    save_atlas(output / ITEM_ART / "watering_can_held.png", cans, SIZE)


def build_hoe(body, points, impacts, icon, output):
    rows = []
    tip_x, tip_y = offset_of(HOE_TIP, HOE_GRIP)
    for row, positions in enumerate(points):
        frames = []
        flip = -1 if row == 1 else 1
        target_x, target_y = offset_of(impacts[row], positions[3])
        scale = hypot(target_x, target_y) / hypot(tip_x, tip_y)
        neutral = atan2(tip_y, flip * tip_x)
        for column, grip in enumerate(positions):
            bearing = atan2(target_y, target_x) if column == 3 else radians(HOE_BEARINGS[row][column])
            frame = body_frame(body, column, row, SIZE)
            tool = pose_tool(icon, HOE_GRIP, grip, bearing - neutral, scale, flip)
            frames.append(hide_behind_fingers(tool, frame, grip))
        rows.append(frames)
    save_atlas(output / PLAYER_ART / "hoe_tool.png", rows, SIZE)


def build_water(body, points, landings, icon, streams, output):
    rows = []
    for row, positions in enumerate(points):
        frames = []
        flip = -1 if row != 1 else 1
        for column, grip in enumerate(positions):
            pouring = 2 <= column <= 4
            tilt = (17, 23, 20) if row == 3 else (34, 44, 39)
            angle = radians(tilt[column - 2] if pouring else -4) * -flip
            tool = pose_tool(icon, CAN_GRIP, grip, angle, 0.78, flip)
            frame = body_frame(body, column, row, SIZE)
            if pouring:
                nozzle = transformed_point(CAN_SPOUT, CAN_GRIP, grip, angle, 0.78, flip)
                flow = author_stream(streams[column-2], nozzle, landings[row])
                flow.alpha_composite(tool)
                tool = flow
            frames.append(hide_behind_fingers(tool, frame, grip))
        rows.append(frames)
    save_atlas(output / ITEM_ART / "watering_can_work.png", rows, SIZE)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    output = parser.parse_args().output
    hands = json.loads((HERE / "grip-points.json").read_text())
    hoe, can = masters()
    build_carry(read_png(output / PLAYER_ART / "movement.png"), hands["carry"], hoe, can, output)
    build_hoe(read_png(output / PLAYER_ART / "hoe.png"), hands["hoe"], hands["hoe_impact"], hoe, output)
    streams = select_cells(dict(source="stream", grid=[3,1], indexes=[0,1,2]))
    build_water(read_png(output / PLAYER_ART / "water.png"), hands["water"], hands["water_landing"], can, streams, output)


if __name__ == "__main__":
    main()
