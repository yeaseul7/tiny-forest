"""Godot 웹 빌드의 엔진과 리소스를 Pages 파일 크기 제한에 맞춘다."""

import gzip
import hashlib
import json
import sys
from pathlib import Path

FILE_LIMIT = 25 * 1024**2
PART_SIZE = 8 * 1024**2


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
