"""생성 시트의 투명 픽셀을 정리하고 기존 셀·발 기준점에 맞춰 배치한다."""
import argparse
from functools import lru_cache
import json
from pathlib import Path
from statistics import median
import sys

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from prepare_runtime_art import read_png, trim_sprite

NEAREST = Image.Resampling.NEAREST
SOURCES = HERE / "sources"


@lru_cache(maxsize=None)
def sheet_cells(name, grid, threshold):
    sheet = read_png(SOURCES / (name + ".png"))
    width, height = sheet.size
    alpha = sheet.getchannel("A").point(lambda value: 255 if value >= threshold else 0)
    columns, rows = grid
    y_edges = gutters(alpha, rows)
    cells = []
    for top, bottom in zip(y_edges, y_edges[1:]):
        band = alpha.crop((0, top, width, bottom)).transpose(Image.Transpose.TRANSPOSE)
        x_edges = gutters(band, columns)
        cells.extend(sheet.crop((x, top, right, bottom)) for x, right in zip(x_edges, x_edges[1:]))
    return cells


def gutters(alpha, count):
    """등분 경계 근처에서 실제 투명 여백을 찾아 인접 자세가 함께 잘리는 일을 줄인다."""
    width, height = alpha.size
    pixels = alpha.tobytes()
    rows = [pixels.count(b"\xff", y * width, (y + 1) * width) for y in range(height)]
    edges = [0]
    window = round(height / count * 0.19)
    for index in range(1, count):
        nominal = round(index * height / count)
        candidates = range(max(1, nominal - window), min(height, nominal + window + 1))
        edges.append(min(candidates, key=lambda y: (rows[y - 1] + rows[y], abs(y - nominal))))
    return edges + [height]


def select_cells(spec):
    name = spec["source"]
    grid = tuple(spec["grid"])
    threshold = spec.get("alpha_cutoff", 225)
    indexes = spec["indexes"]
    source = sheet_cells(name, grid, threshold)
    # 일부 작업 원본은 마지막 셀을 비워 둔다. 목록에 있는 셀만 검사한다.
    return [trim_sprite(source[i], threshold) for i in indexes]


def ground_frame(sprite, size, foot, scale):
    image = sprite.resize(
        (max(1, round(sprite.width * scale[0])), max(1, round(sprite.height * scale[1]))), NEAREST
    )
    band = image.getchannel("A").crop(
        (0, image.height - min(11, image.height), image.width, image.height)
    ).getbbox()
    x = round(foot[0] - (band[0] + band[2]) / 2)
    # 작업 자세에서 팔만 프레임 밖으로 나가는 경우 해당 여백만 맞춘다.
    x = max(0, min(size[0] - image.width, x))
    frame = Image.new("RGBA", size)
    frame.paste(image, (x, foot[1] - image.height))
    return frame


def sprites_for(spec):
    images = select_cells(spec)
    row_length = spec.get("cycle", len(images))
    height = spec["height"]
    for start in range(0, len(images), row_length):
        row = images[start : start + row_length]
        sample = spec.get("height_samples", range(len(row)))
        scale_y = min(height / median(row[i].height for i in sample),
                      spec["foot"][1] / max(sprite.height for sprite in row))
        width_cap = spec.get("width_cap", spec["size"][0])
        scale_x = min(scale_y, width_cap / max(sprite.width for sprite in row))
        for sprite in row:
            yield ground_frame(sprite, spec["size"], spec["foot"], (scale_x, scale_y))


def save_atlas(path, rows, frame_size):
    width, height = frame_size
    sheet = Image.new("RGBA", (width * len(rows[0]), height * len(rows)))
    for y, row in enumerate(rows):
        for x, image in enumerate(row):
            sheet.paste(image, (x * width, y * height))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def clear_accessories(frame, neck, center, direction, upright):
    """원본 두건의 끈과 땋은 머리가 남는 어깨 바깥의 알파를 정리한다."""
    frame.paste((0, 0, 0, 0), (0, 0, frame.width, neck))
    if direction in (1, 2):
        edge = 10 if upright else 11
        end = neck + (7 if upright else 4)
        bounds = (center + edge, neck, frame.width, end) if direction == 1 else (0, neck, center - edge, end)
        frame.paste((0, 0, 0, 0), bounds)
    if direction == 0:
        frame.paste((0, 0, 0, 0), (center + 11, neck, frame.width, neck + 3))
    if direction == 3:
        frame.paste((0, 0, 0, 0), (0, neck, frame.width, neck + 2))
    alpha = frame.getchannel("A")
    for y in range(neck, neck + 9):
        for x in range(frame.width):
            red, green, blue, opacity = frame.getpixel((x, y))
            if opacity and red > 1.85 * green and blue > 0.68 * green and red > 85:
                alpha.putpixel((x, y), 0)
    frame.putalpha(alpha)


def restore_raised_arms(frame, original, direction):
    """호미를 머리 위로 드는 프레임에서 기존 손과 소매를 얼굴 앞으로 복원한다."""
    if direction == 0:
        for bounds in [(28, 29, 44, 37), (26, 35, 31, 48), (41, 35, 46, 48)]:
            frame.alpha_composite(original.crop(bounds), bounds[:2])
    elif direction in (1, 2):
        for step in range(7):
            y = 26 + step * 3
            x = 18 + max(0, step - 1) * 2
            if direction == 2:
                x = 66 - x
            frame.alpha_composite(original.crop((x, y, x + 9, y + 3)), (x, y))


def apply_bob(rows, action):
    """승인된 정면과 방향별 원화를 기존 동작의 목과 발선에 정렬한다."""
    style = HERE.parents[1] / "character-style"
    front = read_png(style / "farmer-braid-yellow.png")
    # 승인 원화에서 어깨 위 머리와 고무줄 아래의 끝만 분리한다.
    braid = front.crop((26, 35, 32, 39))
    tip = front.crop((26, 39, 29, 43))
    turns = read_png(style / "farmer-bob-turn.png")
    turns.putalpha(turns.getchannel("A").point(lambda alpha: 255 if alpha >= 128 else 0))
    profile = turns.crop((590, 134, 952, 463)).resize((26, 24), NEAREST)
    back = turns.crop((1051, 134, 1430, 463)).resize((27, 24), NEAREST)
    heads = [front.crop((11, 10, 38, 35)), profile, profile.transpose(Image.Transpose.FLIP_LEFT_RIGHT), back]
    yoke = turns.crop((1185, 459, 1310, 624)).resize((10, 13), NEAREST)
    for direction, frames in enumerate(rows):
        for index, frame in enumerate(frames):
            if action == "movement" and direction == 0 and index < 4:
                frames[index] = front.copy()
                if index == 1:
                    blink = frame.crop((18, 29, 30, 31))
                    frames[index].paste(blink, (18, 27))
                continue
            left, top, right, _ = frame.getbbox()
            center = frame.width // 2
            if action != "movement":
                if direction == 1:
                    center = left + 14
                elif direction == 2:
                    center = right - 14
                else:
                    center = round((left + right) / 2)
            head = heads[direction]
            neck = top + 22
            if action == "seated":
                neck = top + 19
            original = frame.copy()
            if action == "movement" and index >= 4:
                neck += 2
            if action == "shake" and direction == 1:
                center = [33, 45][index]
            if action == "shake" and direction == 2:
                center = [39, 26][index]
            clear_accessories(frame, neck, center, direction, top <= 24)
            if action == "movement" and direction in (1, 2) and index >= 4:
                bounds = (32, neck, 48, 49) if direction == 1 else (0, neck, 16, 49)
                frame.paste((0, 0, 0, 0), bounds)
            if action == "movement" and direction in (1, 2) and index < 4:
                bounds = (30, neck, 48, neck + 16) if direction == 1 else (0, neck, 17, neck + 16)
                frame.paste((0, 0, 0, 0), bounds)
            if direction == 3 and top < 30:
                frame.alpha_composite(yoke, (center - 5, neck + 1))
            head_top = neck - head.height + 3
            if action == "movement" and direction == 0:
                head_top = 11 if index % 2 else 10
                frame.paste(front.crop((15, 32, 34, 37)), (15, head_top + 22))
            frame.alpha_composite(head, (center - head.width // 2, head_top))
            # 왼쪽 어깨 앞으로 내린 머리는 정면과 캐릭터의 왼쪽이 보일 때만 노출된다.
            if direction in (0, 2):
                x = center + (2 if direction == 0 else 0)
                y = head_top + head.height
                frame.alpha_composite(braid, (x, y))
                frame.alpha_composite(tip, (x, y + braid.height))
            if action == "hoe" and index == 2:
                restore_raised_arms(frame, original, direction)
            # 두건과 분리된 작은 잔상만 알파에서 제거한다.
            alpha = frame.getchannel("A")
            ImageDraw.floodfill(alpha, (center, head_top + 12), 128)
            frame.putalpha(alpha.point(lambda value: 255 if value == 128 else 0))


@lru_cache(maxsize=1)
def woody_art():
    source = read_png(HERE.parents[1] / "woody/woody-talk-black-hair-source.png")
    front = trim_sprite(source, 199).resize((35, 80), NEAREST)
    heads = [trim_sprite(cell, 199) for cell in sheet_cells("woody_black_hair", (3, 2), 199)]
    neck = source.crop((469, 619, 546, 665)).resize((9, 6), NEAREST)
    neck.putalpha(255)
    return front, heads, neck


def woody_idle(spec):
    front, heads, _ = woody_art()
    idle = Image.new("RGBA", tuple(spec["size"]))
    x, y = spec["foot"]
    idle.paste(front, (x - front.width // 2, y - front.height))
    blink = idle.copy()
    # 눈을 감은 원화에서 눈 부분만 가져와 가르마와 턱선이 움직이지 않게 한다.
    eyes = heads[0].crop((70, 218, 239, 249)).resize((15, 4), NEAREST)
    blink.paste(eyes, (17, 21))
    breathing = idle.copy()
    breathing.paste(idle.crop((0, 0, 48, 49)), (0, 1))
    return [idle, blink, breathing, idle]


def woody_walk(rows):
    front, heads, neck = woody_art()
    profile = heads[1].resize((33, 34), NEAREST)
    turns = [
        front.crop((4, 0, 31, 30)).resize((30, 34), NEAREST),
        profile, profile.transpose(Image.Transpose.FLIP_LEFT_RIGHT),
        heads[2].resize((30, 35), NEAREST),
    ]
    # 원본 보행에서 어깨가 좌우로 움직이는 만큼 목 중심을 옮긴다.
    centers = [(32, 31, 33, 32), (33, 33, 31, 32), (31, 31, 34, 32), (32, 32, 32, 32)]
    for direction, (frames, head, positions) in enumerate(zip(rows, turns, centers)):
        for frame, center in zip(frames, positions):
            frame.paste((0, 0, 0, 0), (0, 0, 64, 60))
            if direction == 1:
                frame.paste((0, 0, 0, 0), (0, 60, center - 5, 62))
            elif direction == 2:
                frame.paste((0, 0, 0, 0), (center + 5, 60, 64, 62))
            frame.paste(neck, (center - 4, 54))
            frame.alpha_composite(head, (center - head.width // 2, 26))


def woody_work(frames, action):
    _, heads, neck = woody_art()
    # 각 자세의 머리 중심, 정수리, 시선. 장작 타격과 대패를 밀 때 시선을 내린다.
    if action == "woody_split":
        poses = [(61, 32, 3), (60, 32, 5), (66, 31, 5),
                 (54, 36, 4), (60, 37, 4), (61, 32, 3)]
    else:
        poses = [(60, 32, 3), (62, 32, 3), (56, 32, 4), (61, 32, 3)]
    for index, (frame, (center, top, view)) in enumerate(zip(frames, poses)):
        raised = action == "woody_split" and index == 2
        if raised:
            original = frame.copy()
        head = heads[view].resize((32, 33), NEAREST)
        frame.paste((0, 0, 0, 0), (center - 20, top - 1, center + 20, top + 31))
        frame.paste(neck, (center - 2, top + 26))
        frame.alpha_composite(head, (center - 16, top))
        if raised:
            # 머리 앞을 지나는 자루와 양손을 원본에서 복원한다.
            for y in range(22, 65):
                edge = 63 if y < 54 else 63 + (y - 54)
                arm = original.crop((44, y, edge, y + 1))
                frame.alpha_composite(arm, (44, y))
                if y < 42:
                    start = max(63, 63 + (y - 37) * 3)
                    frame.alpha_composite(original.crop((start, y, 90, y + 1)), (start, y))


def assemble(spec, destination):
    path = destination / spec["path"]
    width, height = spec["size"]
    columns = spec["columns"]
    if spec.get("woody_idle"):
        rows = [woody_idle(spec)]
    elif spec.get("interleave"):
        # 농부 대기·걷기 시트에서 방향마다 대기 4칸 다음에 걷기 4칸을 둔다.
        idle, walk = [list(sprites_for(spec | item)) for item in spec["interleave"]]
        rows = [idle[i : i + 4] + walk[i : i + 4] for i in range(0, 16, 4)]
    else:
        frames = list(sprites_for(spec))
        rows = [frames[i : i + columns] for i in range(0, len(frames), columns)]

    if spec.get("hold_feet") or spec.get("foot_reference"):
        reference = rows[0][0]
        if spec.get("foot_reference"):
            reference = read_png(destination / spec["foot_reference"])
        mask_area = (0, height - 10, width, height)
        unchanged = reference.crop(mask_area)
        for frame in rows[0]:
            frame.paste(unchanged, mask_area[:2])
    if spec.get("close_cycle"):
        rows[0][-1] = rows[0][0]
    if spec.get("bob_hair"):
        apply_bob(rows, path.stem)
    if path.stem == "woody_walk":
        woody_walk(rows)
    if path.stem in ("woody_plane", "woody_split"):
        woody_work(rows[0], path.stem)
    save_atlas(path, rows, (width, height))
    if spec.get("front"):
        output = destination / spec["front"]
        rows[0][0].save(output)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    specs = json.loads((HERE / "body-frames.json").read_text())
    output = parser.parse_args().output
    for spec in specs:
        try:
            assemble(spec, output)
        except ValueError as error:
            raise ValueError(f"{spec['path']} · {error}") from error


if __name__ == "__main__":
    main()
