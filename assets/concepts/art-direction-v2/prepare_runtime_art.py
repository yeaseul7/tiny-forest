"""생성 원본을 기존 게임 PNG의 셀과 표시 크기에 맞춘다."""
import argparse
from collections import deque
import hashlib
import io
import json
from pathlib import Path

from PIL import Image, ImageEnhance


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE_DIR = HERE / "approved-style-sources"
NEAREST = Image.Resampling.NEAREST


def read_png(path):
    with Image.open(path) as png:
        return png.convert("RGBA")


def crop_box(image, grid, index):
    columns, rows = grid
    column, row = index % columns, index // columns
    return tuple(
        round(value)
        for value in (
            column * image.width / columns,
            row * image.height / rows,
            (column + 1) * image.width / columns,
            (row + 1) * image.height / rows,
        )
    )


def trim_sprite(image, cutoff):
    alpha = image.getchannel("A").point(lambda value: 255 if value >= cutoff else 0)
    width, height = alpha.size
    found = bytearray(alpha.tobytes())
    components = []
    for start, value in enumerate(found):
        if not value:
            continue
        found[start] = 0
        group = [start]
        todo = deque(group)
        while todo:
            pixel = todo.popleft()
            x, y = pixel % width, pixel // width
            neighbors = []
            if x:
                neighbors.append(pixel - 1)
            if x + 1 < width:
                neighbors.append(pixel + 1)
            if y:
                neighbors.append(pixel - width)
            if y + 1 < height:
                neighbors.append(pixel + width)
            for neighbor in neighbors:
                if found[neighbor]:
                    found[neighbor] = 0
                    group.append(neighbor)
                    todo.append(neighbor)
        components.append(group)
    if not components:
        raise ValueError("생성 셀에 스프라이트가 없습니다.")
    minimum = max(6, len(max(components, key=len)) / 80)
    mask = bytearray(width * height)
    for component in components:
        if len(component) >= minimum:
            for position in component:
                mask[position] = 255
    alpha = Image.frombytes("L", (width, height), bytes(mask))
    clean = Image.new("RGBA", image.size)
    clean.paste(image.convert("RGB"), mask=alpha)
    clean.putalpha(alpha)
    return clean.crop(alpha.getbbox())


def place_sprite(canvas, image, bounds, fit, align, mask=None, overlay=False):
    left, top, right, bottom = bounds
    width = right - left
    height = bottom - top
    if not fit:
        image = image.resize((width, height), NEAREST)
    else:
        factor = min(width / image.width, height / image.height)
        image = image.resize((max(1, round(image.width * factor)), max(1, round(image.height * factor))), NEAREST)
    x = left + (width - image.width) // 2
    y = bottom - image.height if align == "bottom" else top + (height - image.height) // 2
    if mask is not None:
        if mask.size != image.size:
            raise ValueError("연결 마스크와 타일의 크기가 다릅니다.")
        image.putalpha(mask)
    if overlay:
        canvas.alpha_composite(image, (x, y))
    else:
        canvas.paste(image, (x, y))


def make_png(entry, sources, current):
    width, height = entry["size"]
    canvas = current.copy() if entry.get("preserve_canvas") else Image.new("RGBA", (width, height))
    regions = list(entry["regions"])
    for layer in entry.get("connected_layers", []):
        for row in range(47):
            for column in range(8):
                bounds = (32 * column, 32 * row, 32 * (column + 1), 32 * (row + 1))
                region = layer["variants"][column] | {"bounds": bounds}
                if layer.get("mask"):
                    region |= {"mask": layer["mask"], "mask_rect": bounds}
                if layer.get("overlay"):
                    region["overlay"] = True
                if "brightness" in layer:
                    region["brightness"] = layer["brightness"]
                regions.append(region)
    for region in regions:
        source = sources[region["source"]]
        crop = region.get("crop") or crop_box(source, region["grid"], region["cell"])
        image = source.crop(crop)
        if region.get("trim", True):
            image = trim_sprite(image, region.get("alpha_cutoff", 220))
        elif region.get("opaque", False):
            image = image.convert("RGB").convert("RGBA")
        if "brightness" in region:
            image = ImageEnhance.Brightness(image).enhance(region["brightness"])
        mask = None
        if region.get("mask"):
            mask = sources[region["mask"]].crop(region["mask_rect"]).getchannel("A")
        place_sprite(canvas, image, region["bounds"], region.get("fit", True),
                     region.get("align", "center"), mask, region.get("overlay", False))
    return canvas


def png_bytes(image):
    stream = io.BytesIO()
    image.save(stream, "PNG")
    return stream.getvalue()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--preview", type=Path)
    options = parser.parse_args()
    if not options.apply and options.preview is None:
        parser.error("--preview 또는 --apply가 필요합니다.")
    entries = json.loads((HERE / "production-regions.json").read_text())["assets"]
    names = set()
    for entry in entries:
        for region in entry["regions"]:
            names.add(region["source"])
            if region.get("mask"):
                names.add(region["mask"])
        for layer in entry.get("connected_layers", []):
            names.update(variant["source"] for variant in layer["variants"])
            if layer.get("mask"):
                names.add(layer["mask"])
    sources = {name: read_png(SOURCE_DIR / name) for name in names}
    outputs = {}
    for entry in entries:
        current = ROOT / entry["path"]
        output = png_bytes(make_png(entry, sources, read_png(current)))
        current_hash = hashlib.sha256(current.read_bytes()).hexdigest()
        expected = {entry["previous_sha256"], hashlib.sha256(output).hexdigest()}
        if "intermediate_sha256" in entry:
            expected.add(entry["intermediate_sha256"])
        if current_hash not in expected:
            raise ValueError(f"원본이 변경되었습니다. {entry['path']}")
        outputs[entry["path"]] = output

    for relative, output in outputs.items():
        if options.preview is not None:
            destination = options.preview / relative
            destination.parent.mkdir(exist_ok=True, parents=True)
            destination.write_bytes(output)
        if options.apply:
            (ROOT / relative).write_bytes(output)
    print(f"PNG {len(outputs)}개 규격 확인")


if __name__ == "__main__":
    main()
