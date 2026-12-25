"""기존 PNG와 생성 원본을 잘라 검토판에 배치한다."""
from pathlib import Path

from PIL import Image


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
NEAREST = Image.Resampling.NEAREST


def open_rgba(path):
    with Image.open(path) as image:
        return image.convert("RGBA")


def asset(relative_path, box=None):
    image = open_rgba(ROOT / "assets" / relative_path)
    return image.crop(box) if box else image


def place(canvas, image, box, enlarge=True):
    x, y, width, height = box
    scale = min(width / image.width, height / image.height)
    if not enlarge:
        scale = min(1.0, scale)
    sized = image.resize((round(image.width * scale), round(image.height * scale)), NEAREST)
    canvas.alpha_composite(sized, (x + (width - sized.width) // 2, y + (height - sized.height) // 2))


def pair(*images):
    canvas = Image.new("RGBA", (132, 100))
    width = 132 // len(images)
    for index, image in enumerate(images):
        place(canvas, image, (index * width, 0, width, 100))
    return canvas


def asset_comparison():
    terrain = open_rgba(HERE / "candidates/terrain-and-props.png")
    buildings = open_rgba(HERE / "candidates/buildings-and-character.png")
    rows = [
        (pair(asset("terrain/terrain.png", (0, 0, 32, 32)), asset("terrain/footpath.png", (0, 0, 32, 32))), terrain.crop((0, 0, 861, 435))),
        (pair(asset("terrain/tilled_natural.png", (0, 1472, 32, 1504)), asset("terrain/wet_natural.png", (0, 1472, 32, 1504))), terrain.crop((885, 0, 1774, 435))),
        (asset("structures/starter_cabin/green.png"), buildings.crop((0, 0, 510, 514))),
        (asset("structures/seed_shop.png"), buildings.crop((518, 0, 1004, 514))),
        (pair(asset("structures/woodland_trees.png"), asset("structures/tree_stump.png")), buildings.crop((1030, 0, 1536, 514))),
        (pair(asset("items/wood.png"), asset("items/axe.png")), buildings.crop((0, 538, 502, 1024))),
        (pair(asset("terrain/spring_wildflowers.png"), asset("terrain/forage/raspberry_bush.png")), terrain.crop((477, 448, 890, 855))),
        (pair(asset("structures/wooden_fence.png", (0, 0, 32, 32)), asset("structures/headman_bench.png")), terrain.crop((893, 446, 1324, 855))),
        (asset("structures/workbench.png"), terrain.crop((1326, 442, 1774, 855))),
        (asset("player/c_farmer/movement.png", (0, 0, 48, 72)), buildings.crop((521, 530, 1008, 1024))),
        (pair(asset("items/spring/spinach_produce.png"), asset("items/spring/spinach_seed.png")), buildings.crop((1020, 538, 1536, 1024))),
    ]
    cell_width, cell_height = 198, 170
    canvas = Image.new("RGBA", (cell_width * 4, cell_height * 3), "#261d18")
    for index, (old, candidate) in enumerate(rows):
        x = index % 4 * cell_width
        y = index // 4 * cell_height
        canvas.paste("#eadbc4", (x + 2, y + 2, x + cell_width - 2, y + 81))
        canvas.paste("#d3cbd9", (x + 2, y + 83, x + cell_width - 2, y + cell_height - 2))
        place(canvas, old, (x + 7, y + 6, cell_width - 14, 70))
        place(canvas, candidate, (x + 4, y + 85, cell_width - 8, 80))
    canvas.convert("RGB").save(HERE / "compare-assets.png")


def world_comparison():
    old = open_rgba(HERE / "baseline/farm-1.00.png")
    candidate = open_rgba(HERE / "candidates/spring-village.png")
    # 생성 원본에서 폭 약 294px인 3칸 밭을 실행 화면의 폭 155px에 맞춘다.
    scale = 155 / 294
    candidate = candidate.resize(
        (round(candidate.width * scale), round(candidate.height * scale)), NEAREST
    )
    # 상점 진열창을 포함하고 서쪽 농지 여유 공간도 확인할 수 있도록 중심을 조금 동쪽으로 둔다.
    left = round((candidate.width - old.width) * 0.75)
    top = (candidate.height - old.height) // 2
    candidate = candidate.crop((left, top, left + old.width, top + old.height))
    canvas = Image.new("RGBA", (old.width * 2, old.height))
    canvas.paste(old, (0, 0))
    canvas.paste(candidate, (old.width, 0))
    canvas.convert("RGB").save(HERE / "compare-spring.png")


def farmer_footline_comparison():
    current = asset("player/c_farmer/movement.png", (0, 0, 48, 72))
    # C안의 (24,66) 발점을 기준으로 논리 크기 32×48에 맞춘다.
    current = current.resize((32, 48), NEAREST)
    sheet = open_rgba(HERE / "candidates/buildings-and-character.png")
    candidate = sheet.crop((668, 578, 869, 903))
    candidate = candidate.resize((23, 37), NEAREST)
    line = Image.new("RGBA", (132, 56), "#d3cbd9")
    line.paste("#7a5d4d", (10, 48, 122, 49))
    line.alpha_composite(current, (20, 4))
    line.paste(candidate, (84, 11))
    canvas = Image.new("RGBA", (528, 308), "#d3cbd9")
    canvas.paste(line, (198, 8))
    canvas.paste(line.resize((528, 224), NEAREST), (0, 84))
    canvas.convert("RGB").save(HERE / "compare-farmer.png")


def zoom_comparison():
    width, height = 352, 224
    canvas = Image.new("RGBA", (width * 3, height))
    for index, multiplier in enumerate(("1.00", "1.25", "1.50")):
        image = open_rgba(HERE / f"baseline/farm-{multiplier}.png")
        canvas.paste(image.resize((width, height), NEAREST), (width * index, 0))
    canvas.convert("RGB").save(HERE / "compare-zoom.png")


def runtime_comparison():
    previous = open_rgba(HERE / "baseline/farm-1.00.png")
    current_file = HERE / "runtime-preview/farm-1.00.png"
    if not current_file.is_file():
        return
    current = open_rgba(current_file)
    if previous.size != current.size:
        raise ValueError("전후 실행 캡처의 화면 크기가 다릅니다.")
    canvas = Image.new("RGBA", (previous.width * 2, previous.height))
    canvas.paste(previous)
    canvas.paste(current, (previous.width, 0))
    canvas.convert("RGB").save(HERE / "runtime-preview/world-before-after.png")


if __name__ == "__main__":
    asset_comparison()
    world_comparison()
    farmer_footline_comparison()
    zoom_comparison()
    runtime_comparison()
