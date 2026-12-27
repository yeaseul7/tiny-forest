"""프로젝트의 정적 실행 의존 경로와 이미지 원본 규격을 조사한다."""
from collections import defaultdict
import csv
import hashlib
import json
from pathlib import Path
import re

from PIL import Image


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE_SUFFIXES = {".gd", ".tscn", ".tres", ".gdshader", ".godot"}
IMAGE_SUFFIXES = {".png", ".svg", ".jpg", ".jpeg", ".webp", ".ogv"}
RASTER_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}
REFERENCES = re.compile(
    r'res://([^"\s\]\[\\]+?\.(?:gd|tscn|tres|gdshader|png|svg|webp|ogv|jpg|jpeg|ttf|otf|woff2|wav|mp3|ogg|po))(?=["\s\]\[\\]|$)',
    re.IGNORECASE,
)


def find_dependencies():
    parents = defaultdict(set)
    seen = set()
    missing = set()
    pending = ["project.godot"]
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        path = ROOT / name
        if not path.is_file():
            missing.add(name)
            continue
        if path.suffix not in SOURCE_SUFFIXES:
            continue
        for dependency in REFERENCES.findall(path.read_text(encoding="utf-8", errors="replace")):
            if "%" in dependency:
                continue
            parents[dependency].add(name)
            pending.append(dependency)
    return parents, missing


def raster_spec(path):
    if path.suffix.lower() not in RASTER_SUFFIXES:
        return "", ""
    with Image.open(path) as image:
        size = f"{image.width}×{image.height}"
        if "A" not in image.getbands() and "transparency" not in image.info:
            return size, "알파 없음"
        alpha = image.convert("RGBA").getchannel("A").histogram()
        if any(alpha[1:255]):
            return size, "반투명 포함"
        return size, "투명/불투명" if alpha[0] else "불투명"


def main():
    parents, missing = find_dependencies()
    contract = json.loads((ROOT / "assets/asset_contract.json").read_text(encoding="utf-8"))
    registered = {entry["path"] for entry in contract["assets"]}
    total = reachable = 0
    with (HERE / "runtime-inventory.tsv").open("w", encoding="utf-8", newline="") as output:
        writer = csv.writer(output, delimiter="\t", lineterminator="\n")
        writer.writerow([
            "파일", "분류", "연결 확인", "원본 크기", "알파", "mipmap",
            "압축 모드", "계약 등록", "SHA-256", "직접 참조하는 리소스·스크립트",
        ])
        for path in sorted((ROOT / "assets").rglob("*")):
            relative = path.relative_to(ROOT)
            group = relative.parts[1]
            if path.suffix.lower() not in IMAGE_SUFFIXES or group in {"concepts", "previews"}:
                continue
            name = relative.as_posix()
            total += 1
            if name not in parents:
                print("정적 실행 연결 미확인, 모음에서 제외:", name)
                continue
            size, alpha = raster_spec(path)
            import_path = path.with_name(path.name + ".import")
            settings = {}
            if import_path.is_file():
                settings = dict(re.findall(r"^([\w/]+)=(.+)$", import_path.read_text(), re.MULTILINE))
            writer.writerow([
                name, group, "실행 의존 경로", size, alpha,
                settings.get("mipmaps/generate", ""), settings.get("compress/mode", ""),
                "예" if name in registered else "", hashlib.sha256(path.read_bytes()).hexdigest(),
                "; ".join(sorted(parents[name])),
            ])
            reachable += 1
    print(f"이미지 {total}개 중 정적 실행 의존 경로 {reachable}개")
    if missing:
        print("찾지 못한 정적 참조:", *sorted(missing), sep="\n")


if __name__ == "__main__":
    main()
