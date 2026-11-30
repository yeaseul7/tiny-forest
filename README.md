# Tiny Forest

대한민국 사계절과 실제 농업 방식을 기반으로 하는 탑뷰 2D 픽셀 농장 시뮬레이션. Steam 네이티브 출시를 목표로 하는 오프라인 싱글 플레이 게임이다.

현재는 격자 농지, 이동, 인벤토리·퀵슬롯과 맨손·호미 경작을 검증하는 초기 프로토타입이다. 자체 제작한 픽셀 아트와 방향별 걷기·대기·작업 애니메이션, 분리된 손 아이템 스프라이트를 적용했다.

## 실행

로컬 확인 버전: **Godot 4.6.2 stable**, macOS, OpenGL Compatibility. 별도 패키지나 플러그인 설치는 필요 없다.

Godot 프로젝트 매니저에서 `project.godot`을 가져온 뒤 **F6가 아닌 F5(프로젝트 실행)**로 시작한다. 또는 저장소 루트에서 실행한다.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

에디터에서 열기:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --editor --path .
```

## 조작 및 좌표

- WASD 또는 방향키: 상하좌우 한 칸씩 이동. 누르고 있으면 연속 이동한다.
- 한 칸 이동을 시작하면 키를 떼어도 해당 칸 중앙까지 이동한다. 방향 변경은 타일 중앙에서 적용된다.
- 가로·세로 동시 입력 시 가로 방향을 우선한다. 같은 축의 반대 키는 상쇄된다. 대각선 이동은 없다.
- 테스트 지형 밖으로 이동할 수 없다. 지형 좌측 상단 좌표는 `(0, 0)`이다.
- 하단 `Tile`은 캐릭터 중심이 실제로 들어 있는 칸, `Reached`는 마지막으로 도착한 칸이다. 이동 중에는 다를 수 있고 정지 시 일치한다.
- 숫자 1~4: 퀵슬롯 선택. 빈 슬롯은 맨손이며 선택 아이템이 캐릭터 손에 표시된다.
- I: 가방 열기·닫기. 가방에서 아이템 옆 1~4 버튼으로 등록하고 `해제`로 슬롯에서 뺀다. 가방은 ESC로도 닫는다.
- Space 1회: **현재 서 있는 농지 칸**에서 선택 도구로 경작한다. 맨손 3초 / 호미 1.5초이며 이동 중에는 시작하지 않는다. 씨앗·물뿌리개를 든 상태에서는 경작할 수 없다.
- 작업 중에는 이동을 제한하며, 작업 칸의 테두리가 위쪽 중앙부터 시계 방향으로 차오른다. 정확한 퍼센트는 상단에 표시한다.
- 호미가 땅에 닿을 때 작은 먼지 뭉치와 흙 알갱이가 튄다. 먼지는 짧게 퍼져 사라지며, 취소·완료 시 즉시 정리된다.
- ESC: 작업 취소. 진행률은 0으로 초기화되며 흙 상태는 그대로다. 완료 후에만 일반 흙을 경작된 흙으로 바꾼다.
- 작업 중 아이템을 바꾸거나 가방을 열면 기존 작업을 취소한다. 새 아이템으로 자동 재시작하지 않는다. 가방에서 새로운 이동·작업을 시작할 수 없으며 이미 이동 중이었다면 현재 한 칸까지만 이동한다.
- 이미 경작된 칸, 농지 밖의 흙, 잔디에서는 작업할 수 없다. 경작 가능 영역은 중앙 **3×3**이며 처음에는 모두 일반 흙이다.

## 임시 설정

`config/default_settings.tres`를 에디터 Inspector 또는 텍스트로 수정한다.

| 설정 | 기본값 | 의미 |
| --- | --- | --- |
| `farm_width` | 20 | 주변 이동 테스트 지형 가로 칸 수 |
| `farm_height` | 12 | 주변 이동 테스트 지형 세로 칸 수 |
| `bed_size` | (3, 3) | 기본 밭의 가로·세로 작업 칸 수 |
| `tile_size` | 32 | 타일 한 변의 픽셀 수 |
| `tiles_per_second` | 5.0 | 초당 이동 칸 수 |
| `bare_hands` | `bare_hands.tres` | 맨손 작업 설정이며 아이템이 아님 |
| `inventory_settings` | `initial_inventory.tres` | 초기 아이템·퀵슬롯·선택·자금 |

`config/initial_inventory.tres`의 초기 상태는 **1번 빈 슬롯 선택, 2번 빈 슬롯, 3번 상추 씨앗 5개, 4번 물뿌리개 1개, 자금 0원**이다. 호미는 아이템 정의만 있으며 기본 지급하지 않는다. 상점은 미구현이다.

`config/items/*.tres`에서 이름·종류·아이콘·손 스프라이트·최대 수량·소모 여부·경작 도구 설정을 관리한다. 씨앗의 최대 수량 99와 도구 1개 제한은 조정 가능한 임시값이다. 맨손과 호미는 각각 `config/bare_hands.tres`, `config/default_hoe.tres`에서 `supported_actions`(현재 `till`), `work_duration`(3 / 1.5초), `work_range`(1×1), `animation_prefix`를 설정한다. 이 단계의 작업 범위는 1×1만 지원한다. 경운기·트랙터 로직은 없다.

`project.godot`에서 논리 해상도 704×448, 초기 창 1408×896을 조정한다. Nearest 필터, viewport 정수 배율 확대, 2D 픽셀 스냅을 사용한다. 기본 농지는 원본 32px 크기로 표시한다. 더 큰 농지는 카메라가 전체를 표시하도록 축소하므로 픽셀 일부가 생략될 수 있다.

## 구조와 설계

```text
config/              농지·이동·장비 설정 Resource
features/farm/       격자 좌표·경계 모델과 농지 아틀라스 렌더링
features/player/     이동 제어, 캐릭터 씬, AnimatedSprite2D
features/tools/      공통 경작 상태 제어, 현재 칸·진행률·흙먼지 표시
features/inventory/  보유 수량·슬롯 참조 모델, 가방·퀵슬롯 UI
game/                메인 씬, 카메라, 좌표 HUD
tests/               이동 자동 검증 및 렌더링 캡처
assets/              PNG, SpriteFrames, 팔레트·크기 문서와 미리보기
tools/               Pillow 에셋 생성 스크립트와 빌드 의존성
```

농지 좌표 모델은 렌더링에 의존하지 않는다. 이동 제어는 목표 타일의 경계를 확인한 뒤 타일 중심 사이를 일정 속도로 보간한다. 프레임에서 남은 이동 거리를 다음 칸에 반영해 프레임 속도에 따른 연속 이동 속도 차이를 방지한다. 충돌체 대신 격자 경계로 이동을 제한한다.

농지는 3종 지형 아틀라스와 47종 잔디·흙 연결 타일을 사용한다. 기본 밭은 **3×3의 연결된 9칸**이다. 주변 20×12 지형은 이동 검수용 공간이다. 밭 내부는 틈 없이 이어지고 1px의 얕은 고랑으로 작업 칸을 구분하며, 경작된 칸이 이웃하면 바깥 윤곽을 자동 연결한다. 흙 무늬 8종을 섞어 반복감을 줄인다. 캐릭터는 방향별 걷기·대기·호미질 애니메이션을 사용한다. [에셋 규격과 생성 방법](assets/README.md)을 참고한다.

FarmGrid가 농지 영역과 경작 상태를 관리하고, FarmView는 상태 변경 신호를 받아 다시 그린다. Tilling은 `IDLE → WORKING → COMPLETED` 또는 `WORKING → CANCELLED`로 상태를 관리한다. 완료·취소 상태는 다음 작업 시작까지 유지한다. 시작 시 대상 칸과 장비의 작업 시간을 고정한다. 현재 작업에만 경과 시간을 누적하므로 취소된 작업의 콜백이 뒤늦게 실행되지 않는다. 취소 후 재시작은 0부터 시작하며, 외부에서 캐릭터 위치가 바뀌어도 기존 작업을 취소한다.

맨손과 호미는 같은 Tilling에서 지원 작업을 확인하고, 시작한 도구·시간·애니메이션·대상 칸을 고정한다. 퀵슬롯은 선택 아이템 정보만 제공하며 경작을 실행하지 않는다. 선택 아이템의 `tilling_tool`이 없거나 지원 작업에 `till`이 없으면 경작을 거절한다.

Inventory는 보유 수량의 유일한 원본이다. 퀵슬롯은 아이템 ID만 참조하며, 같은 아이템을 다른 슬롯에 등록하면 기존 참조를 이동한다. 슬롯을 덮어쓰거나 해제해도 보유 아이템은 사라지지 않는다. 소모성 아이템의 `consume()` API는 수량 감소·0개 등록 해제를 함께 처리하며 초과·음수 소비를 거절한다. 이 API는 테스트에서 검증하며 파종 등 실제 소비 조작은 아직 연결하지 않았다. 가방의 수량과 퀵슬롯의 수량은 같은 모델에서 표시한다.

## 검증

```sh
# 입력 매핑, 좌표 변환, 이동, 대각선 방지, 연속 입력, 경계, 설정 변경
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_movement.gd

# 방향·상태 전환, 프레임 재생, 이동 속도에 따른 재생 속도
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_animation.gd

# 완료·중간 취소·연타·부적합 타일·이동 제한·재시작·장비 시간
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_tilling.gd

# 칸 테두리 진행률·타격 시 먼지·자동 종료·취소 정리
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_work_feedback.gd

# 초기 상태·숫자키·가방 등록·수량 보존·소비·맨손/호미 공통 작업
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_inventory.gd

# 실제 렌더링: 대기(game.png), 작업 중(hoeing_game.png), 완료(tilled_game.png)
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_preview.gd

# 가방·초기 퀵슬롯·방향별 손 아이템·맨손/호미 작업 이미지
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_inventory_preview.gd

# Pillow 개발 환경을 준비한 뒤 PNG 규격·팔레트·경계 연결·재생성 검증
.venv/bin/python -m unittest discover -s tests -p 'test_art.py' -v
```

자동 테스트는 실패 시 종료 코드 1을 반환한다. 실제 키보드로 느끼는 조작감과 다른 운영체제의 동작은 별도 확인이 필요하다.

직접 플레이할 때는 1번 맨손으로 Space 시작·ESC 취소 → 3·4번 선택과 방향별 손 위치 → I로 등록·해제 후 보유 수량 유지 → 작업 중 슬롯 변경으로 취소되는 순서를 확인한다. 초기 게임에는 호미가 없으므로 호미 플레이 테스트가 필요하면 `initial_quantities`에 `"hoe": 1`을 임시로 추가한 뒤 가방에서 등록한다. 테스트 스크립트와 `hoe_selected_work.png`는 이 획득 fixture를 사용하며 실제 초기 설정을 변경하지 않는다.

![가방과 퀵슬롯](assets/previews/inventory.png)

## 이후 범위 — 미구현

- 파종, 비료, 물 주기, 작물 성장
- 경운기 이동 중 연속 작업, 트랙터 여러 칸 작업
- 대한민국 사계절과 날씨, 계절당 최소 실제 플레이 20시간
- 작물별 재배 조건·수확, 비료 등급·지속적인 수분 관리
- 벌레 퇴치 미니게임, 판매, 농기구 구매, 농지 확장
- 게임 종료 시 상태 저장 및 종료 중 성장 정지

이번 단계는 인벤토리·퀵슬롯·도구 선택과 맨손/호미 경작까지다. 아이템·자금·경작 결과는 실행 중에만 유지되며 재실행하면 초기화된다. 계절 길이 등 미확정 세부 규칙과 Steam 연동·배포 설정은 아직 없다.
