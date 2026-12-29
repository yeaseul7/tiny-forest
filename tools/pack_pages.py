"""Godot 웹 빌드의 엔진과 리소스를 Pages 파일 크기 제한에 맞춘다."""

import gzip
import hashlib
import json
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageOps

FILE_LIMIT = 25 * 1024**2
PART_SIZE = 8 * 1024**2
TOOLS = Path(__file__).resolve().parent


def style_loading_screen(output: Path) -> None:
    """Godot의 로딩 진행률과 오류 처리를 유지하고 웹 타이틀 원화를 연결한다."""
    page = output / "index.html"
    html = page.read_text(encoding="utf-8")
    engine = '<script src="index.js">'
    remove = "statusOverlay.remove();"
    for marker in ('id="status"', 'id="status-splash"', 'id="status-progress"', "</head>", engine, remove):
        if html.count(marker) != 1:
            raise ValueError(f"Godot 웹 로딩 화면을 확인하세요 · {marker}")

    # 첫 화면에 1.6MB 원본을 중복 전송하지 않고 게임의 논리 해상도로 표시한다.
    with Image.open(TOOLS.parent / "assets/ui/title/tomato_garden.png") as garden:
        # 기본 창에서 TitleFarm.fit은 위쪽을 0px에 맞추고 아래쪽만 잘라낸다.
        background = ImageOps.fit(garden, (704, 448), Image.Resampling.NEAREST, centering=(0.5, 0))
        background.save(output / "garden.png")
    for sprite in ("ui/title/bench_lap.png", "ui/title/bench_head.png",
                   "field_events/sparrow.png", "effects/weather/rain_streak.png"):
        shutil.copyfile(TOOLS.parent / "assets" / sprite, output / Path(sprite).name)

    # Godot이 내보낸 새싹을 정수 배율로 확대하고 홈 화면 아이콘에 여백을 둔다.
    with Image.open(output / "index.icon.png") as icon:
        sprout = ImageOps.contain(icon.convert("RGBA"), (144, 144), Image.Resampling.NEAREST)
        touch = Image.new("RGB", (180, 180), "#ffebbd")
        touch.paste(sprout, ((180 - sprout.width) // 2, (180 - sprout.height) // 2), sprout)
        touch.save(output / "index.apple-touch-icon.png")

    css = (TOOLS / "web_loading.css").read_text(encoding="utf-8")
    animation = (TOOLS / "web_loading.js").read_text(encoding="utf-8")
    html = html.replace("</head>", f"<style>\n{css}</style>\n</head>")
    # startGame 완료 시점과 첫 타이틀 프레임 사이에 검은 캔버스가 보이지 않게 한다.
    html = html.replace(remove, "if (window.tinyForestLoading) window.tinyForestLoading.started(); else " + remove)
    html = html.replace(engine, f"<script>\n{animation}</script>\n{engine}")
    page.write_text(html, encoding="utf-8")


def pack_loader(output: Path) -> str:
    resource = output / "index.pck"
    size = resource.stat().st_size
    if size <= FILE_LIMIT:
        return ""
    parts = []
    with resource.open("rb") as stream:
        while chunk := stream.read(PART_SIZE):
            name = f"pack-{hashlib.sha256(chunk).hexdigest()[:20]}.bin"
            (output / name).write_bytes(chunk)
            parts.append(name)
    return """if (file === 'index.pck') {
            return (async () => {
                const data = new Uint8Array(%d);
                const progress = tracker[file];
                progress.total = data.length;
                for (const part of %s) {
                    const response = await fetch(part);
                    if (!response.ok) throw new Error(`Failed loading file '${part}'`);
                    const chunk = new Uint8Array(await response.arrayBuffer());
                    if (chunk.length !== Math.min(%d, data.length - progress.loaded)) {
                        throw new Error(`Failed loading file '${part}'`);
                    }
                    data.set(chunk, progress.loaded);
                    progress.loaded += chunk.length;
                }
                progress.done = true;
                return raw ? new Response(data) : data.buffer;
            })();
        }
        """ % (size, json.dumps(parts), PART_SIZE)


def pack(output: Path) -> None:
    wasm = output / "index.wasm"
    loader = output / "index.js"
    source = loader.read_text()
    original = "return fetch(file).then(function (response) {"
    if source.count(original) != 1:
        raise ValueError("지원하지 않는 Godot 웹 로더입니다.")
    style_loading_screen(output)
    resources = pack_loader(output)
    replacement = resources + """const request = file === 'index.wasm'
            ? fetch('engine-gzip.bin').then(function (compressed) {
                if (!compressed.ok) throw new Error('엔진 다운로드에 실패했습니다.');
                return new Response(compressed.body.pipeThrough(new DecompressionStream('gzip')), {
                    headers: {'Content-Type': 'application/wasm'}
                });
            })
            : fetch(file);
        return request.then(function (response) {"""
    (output / "engine-gzip.bin").write_bytes(gzip.compress(wasm.read_bytes(), mtime=0))
    loader.write_text(source.replace(original, replacement))
    wasm.unlink()
    if resources:
        (output / "index.pck").unlink()
    for asset in output.rglob("*"):
        if asset.is_file() and asset.stat().st_size > FILE_LIMIT:
            raise ValueError(f"Pages 파일 크기 초과: {asset.name}")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))
