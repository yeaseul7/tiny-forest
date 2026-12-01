# Tiny Forest

대한민국 사계절과 실제 농업 방식을 기반으로 하는 탑뷰 2D 픽셀 농장 시뮬레이션. Steam 네이티브 출시를 목표로 하는 오프라인 싱글 플레이 게임이다.

현재는 격자 농지, 이동, 인벤토리·퀵슬롯과 맨손·호미 경작, 씨앗 심기·물 주기·비료 주기를 검증하는 초기 프로토타입이다. 자체 제작한 픽셀 아트와 방향별 걷기·대기·작업 애니메이션, 분리된 손 아이템 스프라이트를 적용했다.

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

- WASD 또는 방향키를 누르는 동안 자유롭게 이동한다. 두 방향을 함께 누르면 같은 속도로 대각선 이동하며, 키를 놓으면 고랑 중간에서도 멈춘다.
- 캐릭터의 발은 월드 좌표로 이동한다. 농지 좌표는 왼쪽 위 (0, 0)부터 시작하며 화면 하단에는 선택된 **작업 대상**의 좌표와 상태가 표시된다.
- 멈추면 바라보는 방향의 작업 가능한 두둑 하나의 흙빛이 살짝 밝아지고 네 모서리에 짧은 연한 금색 표시가 나타난다. 손이 닿는 농지를 왼쪽 클릭해 직접 지정할 수 있고, 이동하면 다시 방향으로 선택한다. 기본 도구는 발에서 심는 자리의 가장 가까운 부분까지 한 칸 거리면 닿는다. 자동 선택은 시선 앞의 두둑을 우선하며, 발 바로 밑의 중심과 울타리 너머는 제외한다.
- 숫자 1~4: 퀵슬롯 선택. 빈 슬롯은 맨손이며 선택 아이템이 캐릭터 손에 표시된다.
- 마우스 휠 위/아래: 부드러운 줌인·줌아웃.
- Tab 또는 I: 가방 열기·닫기. 가방에서 아이템을 클릭하거나 방향키로 고른 뒤 1~4로 등록한다. 마우스로 빠른 슬롯에 끌어 놓아도 된다. 빠른 슬롯을 우클릭하거나 가방에 끌어 놓으면 해제된다. 가방은 ESC로도 닫는다.
- Space를 한 번 누르면 표시된 칸을 향해 작업한다. 작업을 시작하면 대상이 고정된다. 맨손 경작과 수확은 3초, 호미 경작은 1.5초, 파종·물·비료는 1초가 걸린다.
- 성숙한 작물을 수확하면 1번부터 첫 빈 퀵슬롯에 등록한다. 같은 작물이 등록돼 있으면 수량만 늘고 네 칸이 모두 차 있으면 가방에 담긴다. 빈 슬롯이나 수확물을 선택해 수확할 수 있고, 슬롯이 모두 찼을 때는 어떤 슬롯에서든 익은 작물을 향해 Space를 누르면 된다. 수확한 칸은 마른 경작지가 된다. 다음 작물을 키우려면 다시 물을 주고, 1.5배 성장 효과를 받으려면 비료도 새로 준다.
- 씨앗 심기: 3번 상추 씨앗을 선택하고 경작한 칸에서 Space. 1초 뒤 씨앗 자리 4곳이 표시되고 씨앗 1개를 소비한다. 씨앗 자리 4곳은 한 칸의 파종 표시이며 한 칸에는 한 번만 심는다.
- 물 주기: 4번 물뿌리개를 선택하고 경작한 칸에서 Space. 1초 뒤 흙이 젖으며 물뿌리개는 소비하지 않는다.
- 물뿌리개는 손잡이를 잡고 기울여 주둥이에서 땅까지 이어지는 물줄기를 표시한다. 들어 올림·따름·다시 세움의 전용 본체와 손 아이템 자세를 방향별로 맞추며 취소·완료 시 물줄기를 즉시 정리한다.
- 비료 주기: Tab 또는 I로 가방을 열어 비료를 빈 퀵슬롯에 등록하고, 가방을 닫아 해당 슬롯을 선택한 뒤 경작한 칸에서 Space. 1초 작업 완료 시에만 비료 1개를 소비한다. 초기 가방에 비료 9개가 있다. 비료를 준 시점부터 젖은 칸의 작물 성장 속도가 1.5배가 된다. 성숙하면 잎 위로 작은 금빛 별이 반짝인다.
- 파종·물·비료는 순서에 관계없이 같은 칸에 적용할 수 있다. 물을 한 번 주면 수확할 때까지 흙이 젖어 있다.
- 작업 중 방향키를 누르면 즉시 취소하고 이동한다. 작업하는 동안에는 머리 위의 작은 픽셀 스핀이 회전한다. 취소·완료 시 즉시 사라진다.
- 호미가 땅에 닿을 때 작은 먼지 뭉치와 흙 알갱이가 튄다. 먼지는 짧게 퍼져 사라지며, 취소·완료 시 즉시 정리된다.
- ESC: 작업 취소. 진행률은 0으로 초기화되며 흙 상태는 그대로다. 완료 후에만 일반 흙을 경작된 흙으로 바꾼다.
- 작업 중 아이템을 바꾸거나 가방을 열면 기존 작업을 취소한다. 새 아이템으로 자동 재시작하지 않는다. 가방을 열면 이동도 멈춘다.
- 이미 경작된 칸은 다시 경작할 수 없다. 농지 밖의 흙·잔디에서는 경작·파종·물·비료 작업을 할 수 없다. 작업 가능 영역은 중앙 **3×3**이며 처음에는 모두 일반 흙이다.

밭 남쪽 출입구를 지나 갈림길에서 왼쪽으로 가면 농장 상점이 있다. 문 앞에서 Space를 눌러 주인에게 말을 건다. 구매하기에서 씨앗과 비료의 수량을 고르고, 판매하기에서 가방에 있는 수확물을 골라 판다. 전체 판매를 누르면 총수량과 합계 금액을 확인한 뒤 거래를 확정할 수 있다. Esc 또는 닫기를 누르면 대화로 돌아가며, 나가기를 선택하면 이동을 재개한다.

## 임시 설정

`config/default_settings.tres`를 에디터 Inspector 또는 텍스트로 수정한다.

| 설정 | 기본값 | 의미 |
| --- | --- | --- |
| `farm_width` | 20 | 주변 이동 테스트 지형 가로 칸 수 |
| `farm_height` | 12 | 주변 이동 테스트 지형 세로 칸 수 |
| `bed_size` | (3, 3) | 기본 밭의 가로·세로 작업 칸 수 |
| `tile_size` | 32 | 타일 한 변의 픽셀 수 |
| `tiles_per_second` | 3.0 | 초당 이동 칸 수 |
| `bare_hands` | `bare_hands.tres` | 맨손 작업 설정이며 아이템이 아님 |
| `inventory_settings` | `initial_inventory.tres` | 초기 아이템·퀵슬롯·선택·자금 |

`config/initial_inventory.tres`의 초기 상태는 **1번 빈 슬롯 선택, 2번 빈 슬롯, 3번 상추 씨앗 5개, 4번 물뿌리개 1개, 자금 0원**이다. 비료 9개는 가방에만 들어 있고, 호미는 아이템 정의만 있으며 기본 지급하지 않는다. 상점은 등록된 씨앗·비료의 `buy_price`와 작물의 `produce_sell_price`를 사용한다. 양수 가격을 지정하면 해당 품목을 거래할 수 있다. 취급 분류와 구매 탭은 `config/shop/farm_shop.tres`에서 관리한다.

`config/items/*.tres`에서 이름·종류·아이콘·손 스프라이트·최대 수량·소모 여부·작업 설정을 관리한다. 씨앗의 최대 수량 99와 도구 1개 제한은 조정 가능한 임시값이다. ToolSettings의 `supported_actions`는 `till` / `plant` / `water` / `fertilize` / `harvest`를 사용한다. 맨손·호미의 작업 시간은 `config/bare_hands.tres`, `config/default_hoe.tres`에서 3 / 1.5초로 설정한다. 씨앗·물·비료는 각 작업 리소스에서 1초로 설정한다. 작업 범위는 1×1만 지원한다. 경운기·트랙터 로직은 없다.

`project.godot`에서 논리 해상도 704×448, 초기 창 1408×896을 조정한다. Nearest 필터, viewport 정수 배율 확대, 2D 픽셀 스냅을 사용한다. 카메라는 밭과 캐릭터가 들어오는 배율을 계산하며, 이동·창 크기 변경 시 중심과 배율을 부드럽게 보간한다. 마우스 휠 위/아래로 확대·축소한다(자동 배율의 0.5~1.5배). Nearest 필터를 유지하므로 중간 배율에서는 픽셀 너비가 고르지 않을 수 있다.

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
tools/               PNG 검증·후처리 의존성과 비활성화한 이전 제작 이력
```

농지 좌표 모델은 렌더링에 의존하지 않는다. 농부의 발 위치와 이동 벡터를 사용해 울타리 선분과 맵 경계를 검사한다. 작업 대상은 도구 범위, 발 위치, 바라보는 방향, 농지 상태로 별도 계산한다.

농지는 32px 타일과 47종 연결 형태를 사용한다. 기본 밭은 **3×3의 연결된 9칸**이다. 경작한 칸의 실제 상하좌우·대각선 이웃에 맞춰 중앙·가장자리·볼록/오목 모서리를 이어 그리고, 개별 칸에 사각형 외곽선을 넣지 않는다. 기본 흙은 밝고 평평하게, 경작지는 짧은 호미 자국과 불규칙한 흙덩이로, 젖은 흙은 짙은 갈색으로, 파종지는 작은 심은 흔적으로 구분한다. 기본 흙과 파종은 각 4변형, 경작과 젖음은 8변형이며 같은 좌표의 무늬는 상태 변경이나 재그리기로 바뀌지 않는다. [PNG 에셋 규격과 교체 방법](assets/README.md)을 참고한다.

FarmGrid가 농지 영역과 경작 상태를 관리하고, FarmView는 상태 변경 신호를 받아 다시 그린다. Tilling은 `IDLE → WORKING → COMPLETED` 또는 `WORKING → CANCELLED`로 상태를 관리한다. 완료·취소 상태는 다음 작업 시작까지 유지한다. 시작 시 대상 칸과 장비의 작업 시간을 고정한다. 현재 작업에만 경과 시간을 누적하므로 취소된 작업의 콜백이 뒤늦게 실행되지 않는다. 취소 후 재시작은 0부터 시작하며, 외부에서 캐릭터 위치가 바뀌어도 기존 작업을 취소한다.

맨손과 호미는 같은 Tilling에서 지원 작업을 확인하고, 시작한 도구·시간·애니메이션·대상 칸을 고정한다. 퀵슬롯은 선택 아이템 정보만 제공하며 경작을 실행하지 않는다. 선택 아이템의 `tilling_tool`이 없거나 지원 작업에 `till`이 없으면 경작을 거절한다.

Inventory는 보유 수량의 유일한 원본이다. 퀵슬롯은 아이템 ID만 참조하며, 같은 아이템을 다른 슬롯에 등록하면 기존 참조를 이동한다. 슬롯을 덮어쓰거나 해제해도 보유 아이템은 사라지지 않는다. 소모성 아이템의 `consume()` API는 수량 감소·0개 등록 해제를 함께 처리하며 초과·음수 소비를 거절한다. 비료·씨앗 작업 완료 시 이 API로 선택한 아이템 1개를 소비한다. 취소·중복 입력·작업 불가 조건에서는 소비하지 않는다. 가방의 수량과 퀵슬롯의 수량은 같은 모델에서 표시한다.

## 벌레 잡기

물을 준 작물이 새싹 단계에 들어서면 한 포기당 한 번, 35% 확률로 해충이 나타난다. 밭에서 세 칸 이내에 멈춰 있고 진행 중인 농사 작업이 없을 때 화면이 열린다. 가방이나 상점을 연 동안은 기다리며, 그 사이 작물이 성숙하면 해당 이벤트는 끝난다.

10초 안에 움직이는 벌레 세 마리를 클릭하면 성공한다. Esc나 건너뛰기로 바로 밭에 돌아갈 수 있다. 결과와 관계없이 농작물은 계속 자라고, 한 번 진행한 뒤 60초간 추가 이벤트를 열지 않는다. 발생 확률·제한 시간·재발생 간격은 `features/pests/pest_game.tscn`의 PestGame에서 조정한다.

기본 게임에서는 주황색 줄무늬 딱정벌레가 잎 위에 나타난다. 미니게임을 바로 체험하려면 아래 명령을 실행한다.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/test_pest_game.gd -- --play
```

## 검증

```sh
# 입력 매핑, 좌표 변환, 자유 이동, 대각선 속도, 연속 입력, 경계, 설정 변경
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_movement.gd

# 키보드·마우스 선택, 모서리 표시와 작업 일치, 이동 취소, 수확 보상
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_work_target.gd

# 해충 출현·포획·시간 초과·건너뛰기와 농사 복귀
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_pest_game.gd

# 방향·상태 전환, 프레임 재생, 이동 속도에 따른 재생 속도
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_animation.gd

# 완료·중간 취소·연타·부적합 타일·이동 제한·재시작·장비 시간
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_tilling.gd

# 작은 작업 스핀·타격 시 먼지·자동 종료·취소 정리
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_work_feedback.gd

# 초기 상태·숫자키·가방 등록·수량 보존·소비·맨손/호미 공통 작업
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_inventory.gd

# 실제 렌더링: 대기(game.png), 작업 중(hoeing_game.png), 완료(tilled_game.png)
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_preview.gd

# 가방·초기 퀵슬롯·방향별 손 아이템·맨손/호미 작업 이미지
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_inventory_preview.gd

# Pillow 개발 환경을 준비한 뒤 PNG 규격을 읽기 전용으로 검증
.venv/bin/python -m unittest discover -s tests -p 'test_art.py' -v
```

자동 테스트는 실패 시 종료 코드 1을 반환한다. 실제 키보드로 느끼는 조작감과 다른 운영체제의 동작은 별도 확인이 필요하다.

직접 플레이할 때는 1번 맨손으로 Space 시작·ESC 취소 → 3·4번 선택과 방향별 손 위치 → I로 등록·해제 후 보유 수량 유지 → 작업 중 슬롯 변경으로 취소되는 순서를 확인한다. 초기 게임에는 호미가 없으므로 호미 플레이 테스트가 필요하면 `initial_quantities`에 `"hoe": 1`을 임시로 추가한 뒤 가방에서 등록한다. 테스트 스크립트와 `hoe_selected_work.png`는 이 획득 fixture를 사용하며 실제 초기 설정을 변경하지 않는다.

![가방과 퀵슬롯](assets/previews/inventory.png)

## 이후 범위 — 미구현

- 경운기 이동 중 연속 작업, 트랙터 여러 칸 작업
- 대한민국 사계절과 날씨, 계절당 최소 실제 플레이 20시간
- 작물별 추가 재배 조건, 비료 등급·지속적인 수분 관리
- 농기구 구매, 농지 확장
- 게임 종료 시 상태 저장 및 종료 중 성장 정지

현재는 인벤토리·퀵슬롯·도구 선택, 맨손/호미 경작, 파종·물·비료 작업과 봄 작물의 성장을 지원한다. 아이템·자금·밭 상태는 실행 중에만 유지되며 재실행하면 초기화된다. 계절 길이 등 미확정 세부 규칙과 Steam 연동·배포 설정은 아직 없다.

파종·물·비료 상태는 `FarmGrid`가 칸별로 독립적으로 관리하며 `FarmView`는 젖은 흙·파종 자리·비료 알갱이를 함께 표시한다. 기존 Tilling 노드가 ToolSettings의 `till` / `plant` / `water` / `fertilize` / `harvest` 작업을 공통 상태 흐름으로 처리한다. 씨앗·물·비료의 1초 작업 시간은 `config/planting_tool.tres`, `config/watering_can_tool.tres`, `config/fertilizer_tool.tres`에서 조정한다. 파종·비료는 맨손 본체를 재사용하고 물 주기는 손잡이를 잡는 전용 본체를 사용한다. 봉투·물뿌리개·물줄기·알갱이는 별도 작업 시트로 방향·프레임·앞뒤 순서를 맞춘다.

추가 검증: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_farm_care.gd`

파종 검증: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_planting.gd`

직접 확인: 1번 선택 → Space 후 3초 → 3번 선택 → Space 후 1초 → 4번 선택 → Space 후 1초 → 방향키로 옆 칸 이동. 기존 실행 중인 게임은 다시 시작해야 새 리소스가 반영된다. 씨앗 심기 전에 물을 줘도 된다. 상추는 물과 파종이 모두 완료된 뒤 15초에 발아하고 1분에 성숙한다.

![미경작, 경작, 물, 파종, 파종과 물의 비교](assets/previews/soil_states_6x.png)

퀵슬롯 네 칸은 나무 프레임 안에서 4px 간격으로 배치한다. 슬롯은 48×48px이고 아이콘은 32×32px로 슬롯 중앙에서 오른쪽으로 1px 옮겨 둔다. 키 번호는 배경·테두리 없이 슬롯 안의 좌상단에 두어 아이템과 겹치지 않게 하고, 소모품 수량만 아이콘 우하단에 겹쳐 표시한다. 선택한 칸은 금빛 픽셀 테두리로 표시하며 슬롯 위 제목은 생략한다. 마우스 툴팁에서 슬롯 번호와 아이템명을 확인한다.

가방을 열면 배경이 어두워지고 화면 중앙에 빠른 슬롯 네 칸과 4열 3행의 소지품이 표시된다. 소지품끼리 끌면 위치가 바뀌고 빈칸으로도 이동할 수 있다. 빠른 슬롯 간 드래그는 두 등록 위치를 교환한다. 마우스를 올리면 아이템 설명과 씨앗의 성장 시간이 나타난다.

농지 그래픽 검증: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_farm_rendering.gd`

연결 화면 검수: `/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_farm_art.gd`

`assets/previews/farm_connections.png`는 왼쪽 위부터 단일 경작 / 연속 경작 / 불규칙 경작 / 물·파종 혼합이다. 확장 크기는 검수용 모델에서만 사용하며 게임의 기본 3×3 설정과 기존 농사 상태 관리는 유지한다.

그래픽 자동 생성은 중단했다. 새 PNG는 사용자 승인 후 적용하며, [에셋 제작·교체 규칙](assets/README.md)과 `assets/asset_contract.json`을 따른다. 표시용 텍스처·원본 밀도·기준점은 `config/art`와 `config/items`에서 관리한다. 기존 농사 로직은 유지한다.

정면 시안은 C안을 선택했다. 현재 단계는 외부 PNG 적용 구조와 규격 정의이며 시안을 게임에 교체하지 않는다. [전체 규격서](assets/ASSET_SPEC.md)에서 원본 해상도·표시 크기·기준점·UI PNG 스킨 연결을 확인할 수 있다. `tests/test_asset_layout.gd`로 원본 배율과 접지·스킨 연결을 검증한다.

## 봄 작물 파종

기본 게임은 상추 씨앗 5개로 시작한다. 시금치·열무·완두콩까지 직접 시험하려면 아래 명령으로 개발용 게임을 연다. 네 씨앗이 퀵슬롯에 하나씩 등록된다. Tab으로 가방을 열어 한 슬롯을 해제하고 맨손으로 땅을 경작한 뒤, 원하는 씨앗을 선택해 Space로 1초 동안 심는다. 해제한 씨앗은 가방에서 다시 등록할 수 있다.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/test_spring_crops.gd -- --play
```

작물별 설정은 `config/crops/`, 씨앗 아이템은 `config/items/`에 둔다. 새 씨앗에 작물 리소스와 공통 파종 도구를 연결하고 인벤토리 목록에 등록하면 같은 조작으로 심을 수 있다. 파종과 급수가 모두 완료된 뒤 상추·시금치는 60초, 열무는 90초, 완두콩은 120초에 성숙한다. 총 시간의 25%, 50%, 75%에서 발아·새싹·성장 중 단계로 바뀐다. 한 칸·봄·비료 불필요·맨손 한 번 수확 규칙은 작물 데이터에 기록했다.
