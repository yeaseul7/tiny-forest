# 기본 농지 픽셀 아트

Pillow로 원본 픽셀에 직접 그린 프로젝트 전용 에셋이다. 외부 이미지나 생성형 이미지 서비스는 사용하지 않았다. 따뜻한 세이지·황토색 지형과 밀짚모자·아이보리 셔츠·청록 멜빵 작업복을 기준으로 한다.

## 제작 규칙

- 기준 셀: **32×32px**, 탑뷰. 모든 픽셀은 정수 좌표에 직접 배치한다.
- 광원: **좌상단**. 모자와 옷의 밝은 면은 왼쪽·위쪽, 풀뿌리와 고랑의 어두운 면은 오른쪽·아래쪽에 둔다.
- 오른쪽 캐릭터를 좌우 반전해 왼쪽 캐릭터로 재사용하지 않는다. 방향별 코·머리카락·팔을 따로 그리며 광원 방향은 유지한다.
- 원본: RGBA PNG, 알파는 **0 또는 255**만 사용한다. 그림자도 불투명 팔레트 색으로 그린다.
- 안티앨리어싱, 흐림, 회전 보간, 반투명 가장자리, 외부 폰트를 사용하지 않는다.
- Godot: 프로젝트 Nearest, FarmView·AnimatedSprite2D의 명시적 Nearest, mipmap 비활성화, 무손실 임포트. 기본 카메라 배율은 1, 창 확대는 정수 배율이다.

## 파일과 크기

| 파일 | PNG 크기 | 구성 |
| --- | --- | --- |
| `terrain/grass.png` | 32×32 | 잔디 대표 타일 |
| `terrain/soil.png` | 32×32 | 흙 대표 타일 |
| `terrain/untilled.png` | 128×32 | 경작 전 농지 흙 4변형, 주변 길과 명도 구분 |
| `terrain/tilled.png` | 32×32 | 경작된 흙 대표 타일 |
| `terrain/terrain.png` | 128×96 | 4열×3행, 각 지형 4변형 |
| `terrain/tilled_variants.png` | 256×32 | 빈틈 없이 채워진 밭 내부 무늬 8변형 |
| `terrain/tilled_connected.png` | 256×512 | 8변형×16개 이웃 상태, 게임에서 사용하는 연결형 밭 |
| `terrain/grass_soil.png` | 256×192 | 8열×6행, 경계 47종과 미사용 투명 셀 1개 |
| `terrain/grass_corners.png` | 32×32 | 흙길 안쪽 모서리에 이어지는 16px 잔디 조각 4개 |
| `terrain/woodland_trees.png` | 192×112 | 좌상단 광원의 활엽수 2변형, 프레임당 96×112 |
| `terrain/wooden_fence.png` | 64×64 | 가로 판재·세로 판재·기둥을 이어 그리는 목재 울타리 |
| `player/farmer.png` | 256×128 | 8열×4행, 투명 배경 캐릭터 32프레임 |
| `player/farmer_hoe.png` | 288×192 | 48px 셀 6열×4행, 호미 작업 본체 24프레임, 도구 제외 |
| `player/farmer_hands.png` | 288×192 | 48px 셀 6열×4행, 맨손 경작 본체 24프레임 |
| `player/farmer_frames.tres` | Godot Resource | 80개 AtlasTexture와 애니메이션 16개 |
| `items/hoe.png`, `lettuce_seed.png`, `watering_can.png` | 각 32×32 | 호미·상추 씨앗·물뿌리개 퀵슬롯 아이콘 |
| `items/held_items.png` | 64×48 | 16px 셀, 방향 4열×아이템 3행 |
| `items/hoe_work.png` | 288×192 | 작업 중 호미만 그린 48px 셀 24프레임 |
| `effects/hoe_dust.png` | 192×32 | 32px 셀 6프레임, 먼지 뭉치·흙 알갱이 확산 |
| `effects/hoe_dust_frames.tres` | Godot Resource | 14fps 비반복 효과 `puff` |
| `terrain/transition_layout.gd` | GDScript 상수 | 주변 256가지 상태를 경계 47종에 매핑 |
| `manifest.json` | JSON | 팔레트, 타일 크기, 시트 순서, 경계 매핑 |

`terrain.png`의 행은 **잔디 → 흙 → 경작된 흙** 순서다. 열은 무늬 변형 0~3이다. 변형의 가장자리 픽셀은 동일해서 무늬를 섞어도 가장자리에 명암 띠가 생기지 않는다.

기본 밭은 **3×3칸 하나**이며, `config/default_settings.tres`의 `bed_size`로 관리한다. 각 칸을 둥근 두둑으로 분리하지 않는다. `tilled_connected.png`는 칸 전체를 빈틈 없이 채우고, 이웃 밭이 없는 바깥 변에만 강한 윤곽과 좌상단 하이라이트를 넣는다. 내부 작업 칸은 1px의 얕은 고랑으로 식별한다. 8종 무늬의 고랑·흙덩이 위치는 다르며 좌표 해시로 고정 배치한다.

흙마당 가운데는 무늬를 드물게 배치하고 길가에 짧은 풀과 꽃을 모은다. 북쪽에는 활엽수 세 그루를 엇갈려 세운다. 낮은 목재 울타리는 밭 바깥을 두르며 남쪽 중앙이 열려 있다. 나무와 울타리는 장식이고, 캐릭터의 발 위치에 따라 앞뒤로 그린다. 잔디와 두 흙길은 이동 영역 너머 화면 가장자리까지 이어진다.

연결형 시트의 열은 무늬 0~7, 행은 주변 밭 비트(위 1, 오른쪽 2, 아래 4, 왼쪽 8)의 합 0~15다. 가운데 칸은 15행으로 사방이 연결되고, 밭 바깥 윤곽은 외곽 칸에만 나타난다. [Cozy Farm 미리보기](https://torpilstudio.itch.io/cozy-farm-pixel-art-farming-pack)의 따뜻한 흙 색감과 질감을 참고했으며 무늬는 직접 그렸다.

경계 타일은 **잔디 칸**에 배치한다. 주변 잔디 여부의 비트는 위 1, 오른쪽 2, 아래 4, 왼쪽 8, 우상단 16, 우하단 32, 좌하단 64, 좌상단 128이다. 대각선은 두 인접 직선 방향이 모두 잔디일 때만 유효하다. 매핑된 인덱스의 `(index % 8, index / 8)` 셀을 사용한다. 완전히 흙인 칸에는 흙 대표 타일을 배치한다.

## 캐릭터와 애니메이션

| 행 번호 | 방향 | 애니메이션 이름 |
| --- | --- | --- |
| 0 | 아래 | `idle_down`, `walk_down` |
| 1 | 왼쪽 | `idle_left`, `walk_left` |
| 2 | 오른쪽 | `idle_right`, `walk_right` |
| 3 | 위 | `idle_up`, `walk_up` |

각 행의 **0~3열은 대기**, **4~7열은 걷기**다. 프레임 원점은 좌상단, 캐릭터의 발 기준점은 셀 내부 `(16, 28)`이다. Godot에서는 중앙 정렬과 `offset=(0, -12)`로 발 위치를 논리 타일 중앙에 맞춘다.

- 걷기: 중립 → 왼발 → 중립 → 오른발의 4프레임, 기본 10fps. 머리·팔·다리 높이를 함께 조정한다.
- 대기: 기본 → 눈 깜빡임 → 호흡으로 몸 낮춤 → 기본. 프레임 지속 시간은 1.6 / 0.12 / 0.8 / 0.8초다. 뒷모습에는 눈 깜빡임이 없다.
- 걷기 속도는 `tiles_per_second / 5.0` 배율로 재생한다. 키를 뗀 뒤에도 타일 중앙에 도착할 때까지 걷고, 도착하면 마지막 방향의 대기로 전환한다.
- 경계에 막힌 방향을 입력하면 그 방향으로 돌아서 대기한다.

호미질은 `farmer_hoe.png`의 본체와 `items/hoe_work.png`의 도구를 분리해 같은 프레임으로 재생한다. 행 순서는 동일하며 `hoe_down`, `hoe_left`, `hoe_right`, `hoe_up`에 각 6프레임을 8fps로 연결한다. 머리 위 도구 공간을 확보하기 위해 셀을 확장했고, 발 기준점은 `(24, 36)`으로 기존 캐릭터와 같은 월드 위치를 유지한다. 맨손은 `farmer_hands.png`와 `hands_방향` 애니메이션을 사용하며, 손을 땅으로 뻗었다가 몸을 일으킨다. 맨손과 호미의 실제 지형 변경은 모두 공통 Tilling이 완료 시에만 처리한다.

아이콘은 32px, 손에 드는 아이템은 별도로 직접 그린 16px 셀이다. `held_items.png`의 열은 아래·왼쪽·오른쪽·위, 행은 호미·상추 씨앗·물뿌리개다. ItemDefinition의 AtlasTexture가 각 아이템의 행을 참조한다. HeldItem 노드는 대기·걷기에서 손 위치와 몸의 높이 변화를 따르며, 위쪽을 볼 때는 캐릭터 뒤에 그린다. 작업 시에는 48px 도구 시트로 전환하고 본체의 `frame_changed`에 즉시 맞춘다. 빈 슬롯은 이 레이어를 숨긴다. 팔레트·Nearest·하드 알파 규칙은 기존과 동일하다.

진행률은 캐릭터가 서 있는 칸의 테두리를 위쪽 중앙부터 시계 방향으로 채운다. 밝은 2px 선을 사용하며 캐릭터보다 뒤에 그린다. 머리 위 막대는 사용하지 않는다.

흙먼지는 호미질의 3번 프레임(땅에 닿는 순간)에 생성 스프라이트를 한 번 재생한다. 타격 방향별 도구 끝에 맞춰 배치하고 약 0.43초 후 숨긴다. 작은 먼지 뭉치 → 확산 → 흩어진 흙 알갱이 → 완전 투명의 6프레임으로 구성하며, 반투명·흐림 없이 기존 팔레트로 그린다. 재사용하는 AnimatedSprite2D 하나만 사용해 효과가 쌓이지 않으며, 작업 취소·완료 시 즉시 멈추고 숨긴다. 효과는 지형 상태를 변경하지 않는다.

![방향별 호미질](previews/hoeing.gif)

![방향별 대기와 걷기: 위 대기, 아래 걷기](previews/animations.gif)

## 팔레트

기존 38색에 호미 금속 2색을 더한 **40색**과 완전 투명을 사용한다. 지형은 잔디·흙·고랑 계열을, 캐릭터는 외곽선·그림자·모자·머리·피부·셔츠·멜빵·단추·신발 계열을 사용한다. 경계 타일은 잔디와 흙 팔레트를 함께 사용한다. 실제 기계 판독 값은 `manifest.json`에 보관한다.

| 이름 | sRGB HEX |
| --- | --- |
| `outline` | `#3d4941` |
| `shadow` | `#5f714c` |
| `grass_dark` | `#6b844e` |
| `grass_shade` | `#7b9258` |
| `grass` | `#899f62` |
| `grass_light` | `#9fb171` |
| `grass_tip` | `#b7c183` |
| `soil_dark` | `#986e4e` |
| `soil_shade` | `#b0845c` |
| `soil` | `#bf956a` |
| `soil_light` | `#cea67b` |
| `stone` | `#dfbd90` |
| `furrow` | `#644b3a` |
| `furrow_edge` | `#79563d` |
| `tilled` | `#906749` |
| `ridge` | `#a67a50` |
| `ridge_light` | `#ba8b5a` |
| `hat_dark` | `#9c733e` |
| `hat_shade` | `#bb914f` |
| `hat` | `#dcba72` |
| `hat_light` | `#f0d797` |
| `ribbon` | `#a86448` |
| `hair_dark` | `#5a4236` |
| `hair` | `#79533c` |
| `hair_light` | `#986d48` |
| `skin_shade` | `#c68961` |
| `skin` | `#e8b383` |
| `skin_light` | `#f5cba0` |
| `cheek` | `#d98c70` |
| `shirt_shade` | `#c7be98` |
| `shirt` | `#e6dfbb` |
| `shirt_light` | `#f7efd4` |
| `denim_dark` | `#365c58` |
| `denim` | `#4d7c71` |
| `denim_light` | `#71998a` |
| `button` | `#e4bf76` |
| `boot` | `#72523e` |
| `boot_light` | `#a17c53` |
| `tool_metal` | `#9daaa1` |
| `tool_metal_light` | `#d2d8bd` |

## 재생성

게임 실행에는 Python이나 Pillow가 필요 없다. 에셋을 변경할 때 저장소 루트에서 실행한다.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r tools/requirements-art.txt
.venv/bin/python tools/generate_assets.py
.venv/bin/python -m unittest discover -s tests -p 'test_art.py' -v
```

Python 3.9 이상, Pillow 11.3.0을 기준으로 한다. 모든 난수는 고정 시드를 사용하며, 같은 환경에서 재생성한 결과는 바이트 단위로 일치한다. 생성기는 PNG·SpriteFrames·매핑·JSON·확대 미리보기·GIF를 함께 덮어쓴다. 팔레트나 그림을 바꿀 때 생성 스크립트를 수정하고 재생성한다.

## 시각 검수

`previews/terrain_4x.png`, `tilled_4x.png`, `farmer_4x.png`, `boundaries_3x.png`는 원본의 정수 Nearest 확대본이다. `animations.gif`는 위 행 대기 / 아래 행 걷기, 왼쪽부터 아래·왼쪽·오른쪽·위 방향이다.

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_animation.gd
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_preview.gd
```

두 번째 명령은 실제 OpenGL 렌더러로 대기(`game.png`), 작업 중(`hoeing_game.png`), 완료(`tilled_game.png`), 각 상태의 밭 확대본(`bed_detail.png`, `hoeing_detail.png`, `tilled_detail.png`), 기본 애니메이션 시트(`in_game_frames.png`)를 `previews/`에 저장한다. `hoe_3x.png`, `dust_4x.png`, `hoeing.gif`는 생성기가 만드는 호미질·흙먼지 확대 시트와 재생 미리보기다. `previews/`는 `.gdignore`로 게임 임포트에서 제외한다.

![Godot 실행 화면](previews/game.png)

초기 밭은 일반 흙이다. 호미로 작업을 완료한 칸에만 경작지 타일을 적용한다. 농작물, 농기계, 계절별 배경은 포함하지 않는다.
