#!/usr/bin/env bash
# 저장소 루트에서 실행한다. 출력 폴더는 Godot 임포트 대상 밖에 둔다.
set -euo pipefail
out=${1:?검증 결과를 저장할 프로젝트 외부 절대 경로가 필요합니다}
godot=${GODOT_BIN:-godot}
mkdir -p "$out/logs" "$out/web"

run() {
  local name=$1
  shift
  echo "[$name]"
  "$@" 2>&1 | tee "$out/logs/$name.log"
}

check_game_log() {
  # Godot 4.6.2는 GDScript 파싱 실패에도 종료 코드 0을 반환할 수 있다.
  # macOS의 즉시 종료 테스트에서 확인된 오디오 종료 진단만 허용한다.
  if awk '/^(SCRIPT ERROR|ERROR):/ && !/^ERROR: [0-9]+ resources still in use at exit \(run with --verbose for details\)\.$/ {bad=1} END {exit !bad}' "$1"; then
    echo "Godot 오류를 확인하세요 · $1" >&2
    return 1
  fi
}

run import "$godot" --headless --import
run art python3 tests/test_art.py
for script in tests/test_*.gd; do
  [[ "$script" == tests/test_screenshots.gd ]] && continue
  name=$(basename "$script" .gd)
  run "$name" "$godot" --headless --language ko --audio-driver Dummy --script "res://$script"
  check_game_log "$out/logs/$name.log"
done
run export "$godot" --headless --export-release Web "$out/web/index.html"
check_game_log "$out/logs/export.log"
# 실제 내보낸 리소스에서도 사계절 씨앗의 계절 목록이 보존되는지 확인한다.
run exported_seasons "$godot" --headless --language ko --audio-driver Dummy --main-pack "$out/web/index.pck" --script "$PWD/tests/test_season_icons.gd"
check_game_log "$out/logs/exported_seasons.log"
run pack python3 tools/pack_pages.py "$out/web"
