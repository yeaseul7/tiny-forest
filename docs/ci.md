# 병합 전 검증과 Web 배포

기능 브랜치 간 PR과 main 대상 PR에는 게임 검증 워크플로의 `game-validation` 작업이 실행된다. Godot 4.6.2 및 같은 릴리스의 Web 템플릿 해시를 확인하고, 빈 캐시 import, Pillow 에셋 검사, tests/test_*.gd 전체(그래픽 스크린샷 제외), 리소스 로드, Web release export와 Pages 패키징을 수행한다. 실패 단계의 콘솔 로그와 validation-logs 아티팩트를 확인한다.

main push나 main에서의 수동 배포도 같은 검증을 다시 실행한다. 성공한 작업이 만든 빌드만 다음 작업이 내려받아 배포한다. PR에는 배포 작업이나 Cloudflare 토큰을 전달하지 않는다.

## 로컬 재현

저장소 루트에서 Python 가상환경에 tools/requirements-art.txt를 설치하고 Godot 4.6.2 Web release 템플릿을 준비한다. macOS의 기본 앱 경로 예시는 다음과 같다.

```sh
out=$(mktemp -d)
GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot bash tools/validate_game.sh "$out"
```

빈 캐시에서 프로젝트 테마가 import 이전의 폰트·PNG를 읽으려다 오류를 출력할 수 있다. 최초 macOS 점검에서 폰트 import 도중 작업 스레드의 propagate_notification 오류와 종료 코드 139가 한 번 관측됐다. 같은 조건의 재실행은 성공해 항상 발생하는 오류로 확인되지는 않았다. 프로젝트의 편집기 리소스 병렬 import를 끄고, import가 종료된 새 프로세스에서 테마·씬·스크립트 로딩을 독립 검증한다. 이 설정은 에디터 import에만 적용된다. 스크립트 파싱 오류는 엔진이 0으로 종료해도 검증 실패로 처리한다.

## main 보호 적용 절차

1. 이 워크플로가 담긴 PR에서 `game-validation`이 성공하고 GitHub 검사 목록에 등록되는지 확인한다.
2. 저장소 관리자와 요금제가 허용하면 main 대상 규칙에서 PR 경유와 해당 GitHub Actions 검사 성공을 요구한다. 강제 푸시와 삭제를 차단한다.
3. 실패하는 검증용 PR로 병합 제한을 확인하고 닫는다. 스크린샷 검사는 그래픽 환경을 고정하고 반복 기록이 쌓인 뒤 별도로 검토한다.

점검 시점 main 보호는 꺼져 있었고 비공개 저장소 규칙 조회는 요금제 제한으로 403이었다. 서버 강제 적용이 불가능하면 담당자가 PR 검사 성공 후 병합하는 절차를 사용한다. 이 PR은 저장소 설정을 바꾸지 않는다.
