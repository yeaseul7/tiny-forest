"""Godot 4.6.2 웹 빌드의 엔진을 Pages 파일 제한에 맞게 압축한다."""

import gzip
import sys
from pathlib import Path


def pack(output: Path) -> None:
    wasm = output / "index.wasm"
    loader = output / "index.js"
    source = loader.read_text()
    original = "return fetch(file).then(function (response) {"
    if source.count(original) != 1:
        raise ValueError("지원하지 않는 Godot 웹 로더입니다.")
    replacement = """const request = file === 'index.wasm'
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
    for asset in output.rglob("*"):
        if asset.is_file() and asset.stat().st_size > 25 * 1024**2:
            raise ValueError(f"Pages 파일 크기 초과: {asset.name}")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))
