"""생성 시트의 투명 픽셀을 정리하고 기존 셀·발 기준점에 맞춰 배치한다."""
import argparse
from functools import lru_cache
import json
from pathlib import Path
from statistics import median
import sys

from PIL import Image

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


def match_side_walk_kerchief(rows):
    """측면 보행 두건의 앞쪽 봉제선에 정면의 따뜻한 반사광을 이어 붙인다."""
    trim_color = (242, 146, 76)
    for direction in (1, 2):
        for frame in rows[direction][4:]:
            xs = range(frame.width) if direction == 1 else range(frame.width - 1, -1, -1)
            for y in range(11, 26):
                # 적색 천만 찾아 머리카락, 피부, 검은 외곽선을 보존한다.
                cloth = []
                for x in xs:
                    red, green, blue, alpha = frame.getpixel((x, y))
                    if alpha and red >= 150 and green < red * 0.51 and green * 0.63 < blue < red * 0.44:
                        cloth.append(x)
                if not cloth:
                    continue
                first = cloth[0]
                weights = (0.45, 0.55, 0.25) if 13 <= y <= 19 else (0.35, 0.20)
                for x in cloth[:len(weights)]:
                    distance = abs(x - first)
                    if distance < len(weights):
                        color = frame.getpixel((x, y))
                        weight = weights[distance]
                        shaded = tuple(round(channel + (target - channel) * weight)
                                       for channel, target in zip(color, trim_color))
                        frame.putpixel((x, y), (*shaded, 255))


def assemble(spec, destination):
    path = destination / spec["path"]
    width, height = spec["size"]
    columns = spec["columns"]
    if spec.get("interleave"):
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
    if spec.get("side_walk_kerchief"):
        match_side_walk_kerchief(rows)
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
