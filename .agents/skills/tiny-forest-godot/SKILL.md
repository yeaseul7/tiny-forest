---
name: tiny-forest-godot
description: Tiny Forest에서 Godot 씬과 GDScript의 실행 상태를 진단하거나 농사·이동·인벤토리 변경을 게임 입력, MCP 런타임, 스크린샷 회귀 테스트로 검증할 때 적용한다.
---

# Tiny Forest Godot 개발

- 프로젝트 루트의 AGENTS.md에서 변경 영역에 해당하는 규칙과 테스트를 읽는다. FarmGrid의 칸 상태와 Inventory의 보유량을 먼저 확인한 뒤 FarmView나 슬롯이 같은 값을 표시하는지 비교한다. 이동 중에는 화면상 발의 칸과 이동을 완료한 칸을 구분한다.
- 실행 중에만 나타나는 현상은 프로젝트 MCP 서버 `godot-runtime`으로 재현한다. `run_project`에 프로젝트 절대 경로를 넘기고, 준비된 화면에서 `get_ui_elements` 또는 `take_screenshot`으로 상태를 확인한다. `simulate_input`으로 실제 게임 입력을 보내고 모델 값과 화면을 확인한 뒤 `stop_project`로 종료한다. 실행 도중에는 임시 autoload가 생기므로 같은 작업본에서 내보내기나 프로젝트 설정 수정을 병행하지 않는다.
- 기능 검증은 해당 영역의 `tests/test_*.gd`를 headless로 실행한다. 픽셀 배치를 수정하면 기존 `tiny-forest-ui` 스킬과 README의 스크린샷 회귀 명령을 사용한다. 그래픽 테스트는 디스플레이가 있는 Godot 프로세스에서 실행한다.
- 화면 차이가 발생하면 실제 PNG와 픽셀 차이 PNG를 함께 본다. 의도한 변경만 담겼을 때 기준 PNG를 교체하고 일반 비교 모드로 재실행한다. 모델 테스트와 화면 검증 결과를 따로 기록한다.
- 월드 그래픽 교체 전 `assets/concepts/art-direction-v2/README.md`와 에셋 계약에서 대표 원화의 승인 상태를 확인한다. 환경 조합 시안과 실행 캡처를 구분하고, 적용 후에는 같은 카메라 위치와 배율에서 출입구·타일 경계·캐릭터 접지를 비교한다.
