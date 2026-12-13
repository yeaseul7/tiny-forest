"""공식 마을 참조의 소재별 색을 읽는다. 원화를 그리거나 덮어쓰지 않는다."""
from pathlib import Path
import json

from PIL import Image


HERE = Path(__file__).resolve().parent
# 원본 1536×1024 좌표. 각 영역은 주변 물체의 윤곽을 최소화했다.
MATERIALS = {
    "잔디": (847, 791, 894, 827),
    "흙길": (752, 642, 796, 701),
    "밭 흙": (494, 583, 673, 726),
    "목재": (233, 477, 293, 530),
    "잎": (1379, 195, 1481, 254),
    "석재": (572, 99, 624, 140),
    "청회색 지붕": (1289, 422, 1407, 477),
    "적갈색 지붕": (988, 452, 1065, 504),
}


def sample(image: Image.Image, box: tuple) -> list:
    crop = image.crop(box).quantize(colors=6, method=Image.Quantize.MEDIANCUT)
    colors = crop.getpalette()
    samples = [tuple(colors[index * 3 : index * 3 + 3]) for _, index in crop.getcolors()]
    samples.sort(key=lambda c: sum(v * w for v, w in zip(c, (0.2126, 0.7152, 0.0722))))
    return ["#%02X%02X%02X" % color for color in samples]


def main() -> None:
    with Image.open(HERE / "village-reference.png") as image:
        rgb = image.convert("RGB")
        palette = {
            material: {"영역": box, "어두운 색에서 밝은 색": sample(rgb, box)}
            for material, box in MATERIALS.items()
        }
    print(json.dumps(palette, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
