# Tiny Forest 에셋 작업 목록

**주택 외관 적용 완료** · [초기 시안](../assets/concepts/home-build/stages.png)과 [Godot 4.7.2 적용 화면](../assets/concepts/home-build/applied.png). 착공 당일에는 각목과 기초석을 놓고, 다음 날에는 텐트 양옆에 판자벽을 세우고 오른쪽에 사다리를 둔다.

작업을 시작할 때 항목 옆에 진행 상태와 시안 경로를 적는다. 사용자 승인 후 게임에 연결하고 실제 화면까지 확인하면 체크한다.

## 1. 작은 목조 주택 · 신규 원화 5종

[건축 설계](game_design.md) 기준으로 계약과 입주 기능은 개발 중이다. 기존 4×3칸 부지, 출입구 위치, 공사 기간을 유지한다.

| 순서 | 제작 대상 | 현재 표시 | 시안에서 확인할 점 |
|---|---|---|---|
| 1 | 착공 당일 자재 더미 | [각목](../assets/structures/starter_cabin/lumber.png)과 [기초석](../assets/structures/starter_cabin/stones.png) 적용 완료 | 텐트 오른쪽에 자재를 모아 출입구와 우디의 작업 자리를 비운다. |
| 2 | 다음 날 목조 골조 | [벽체와 사다리](../assets/structures/starter_cabin/walls.png) 적용 완료 | 골조 중앙으로 텐트 입구가 보인다. |
| 3 | 주택 내부 배경 · [빈집 시안 검토 중](../assets/concepts/home-interior/preview-empty.png) | 기존 실내 일부를 복사해 배치 | 가구를 놓을 13×3칸과 중앙 출입구를 확보한다. 이동 가능한 침대와 상자는 배경에서 분리한다. |
| 4 | 주방·아궁이 · [오른쪽](../assets/concepts/home-interior/preview-cooking.png)과 [왼쪽](../assets/concepts/home-interior/preview-left.png) 시안 검토 중 | 할머니 집 주방을 잘라 사용 | 실내 바닥과 벽에 맞추고 조리 위치를 알아볼 수 있게 한다. 불꽃을 나중에 따로 표시할 수 있게 그린다. |
| 5 | 목공소 탁자 위 설계도 | ‘집 짓기’ 글자 버튼 | 펼친 도면에 집 윤곽이 보이게 한다. 기존 클릭과 Space 조작을 유지한다. |

- [x] 자재 더미와 골조를 [공사 화면](../features/farm/farm_view.gd)에서 비교한다. 두 단계 모두 텐트에 출입할 수 있고 우디의 망치질이 가려지지 않는지 확인한다.
- [ ] 실내 배경과 주방을 [주택 내부](../features/cabin/cabin_room.gd)에 맞춘다. 입주 전후 가구 위치, 상자 내용물, 주방 접근과 조리를 확인한다.
- [ ] [목공소](../features/cabin/woody_room.gd)에서 건축 제안 전후 도면 표시와 [계약 화면](../features/cabin/home_contract.gd) 진입을 확인한다.
- [x] [주택 건축 테스트](../tests/test_home_build.gd)로 저장 후 재개와 계약 이틀 뒤 완공을 확인한다.

## 2. 생활 숙련도 · 40종 적용 완료

[품목별 전후 비교](../assets/concepts/life-art/review/comparison.png) · [시설과 상태별 모습](../assets/concepts/life-art/review/world.png) · [숙련도 화면](../assets/concepts/life-art/review/skills.png)

아래 수량은 [품목 데이터](../config/progression/life_catalog.gd) 기준이다. [현재 실행 화면](../assets/concepts/life-art/README.md#적용-후-실행-화면)에서 가방, 숙련도, 온실과 벌목을 확인할 수 있다.

- [x] **농사 3종** — 모종판, 채종대, 작은 온실
- [x] **벌목 11종** — 판재, 나무 의자, 수액통, 나무 수액, 수액 시럽, 단단한 목재, 원목 벤치, 장인의 도끼, 긴 원목, 큰 들보, 나무 위 오두막
- [x] **채집 17종** — 들꽃, 향긋한 들풀, 꽃다발, 허브차, 느타리버섯, 표고버섯, 버섯 꼬치, 건조대, 말린 버섯, 들꿀, 밀랍, 꿀사탕, 꿀시럽 과자, 밀랍초, 산딸기 모종, 야생화 씨앗, 토종 벌통
- [x] **설치 9종** — 나무 대문, 디딤돌길, 등불 평상, 정원등, 화단, 상자 확장, 길가 좌판, 정자, 장터 종

### 적용 및 검증

- [x] [별도 승인된 숯·숯가마](../assets/concepts/charcoal-kiln/README.md)를 유지하고 나머지 40종의 아이콘과 [필드 원화](../features/progression/life_view.gd)를 연결했다.
- [x] Godot 4.7.2에서 [장인의 도끼](../assets/concepts/life-art/applied/chop1.png)의 손 접점과 대문 개폐, 정원등 점등, 좌판 진열, 밤나방을 확인했다. [생활 시설](../tests/test_life_field.gd), 아트, 에셋 연결, 애니메이션 검사를 통과했다.

## 3. 추가 제작 후보 · 미확정

기본 원화를 게임 배율에서 확인한 뒤 구분이 어려운 상태부터 선택한다.

| 대상 | 추가할 모습 |
|---|---|
| 토종 벌통·수액통 | 들꿀이나 수액을 받을 수 있을 때의 모습 |
| 산딸기 덤불 | 열매가 달린 모습과 수확 직후 모습 |
| 실내 아궁이 | [불이 꺼진 상태, 조리 중, 음식 완성 시안 검토 중](../assets/concepts/home-interior/hearth-states.png) |
| 보관함 | 확장한 상자에만 덧댄 잠금쇠나 보강판 |
| 우디 | 기존 망치질이 골조에 맞지 않을 때만 건축 전용 동작 검토 |

## 4. 재사용할 에셋과 공통 검수

기존 [텐트와 가구](../assets/structures/starter_tent/), [완성 주택 지붕 4색](../assets/structures/starter_cabin/), [게시판](../assets/structures/request_board.png)은 유지한다. 열린 대문, 불 켠 정원등, 진열된 좌판은 [생활 시안](../assets/concepts/life-art/README.md)에 포함되어 있다.

- [ ] [공식 마을 시안](../assets/concepts/art-direction-v2/village-reference.png)과 [에셋 규격](../assets/ASSET_SPEC.md)을 참고해 원본과 비교판을 `assets/concepts/`에 보관한다.
- [ ] 원화와 주변 환경을 함께 비교해 승인받고 [에셋 계약](../assets/asset_contract.json)에 출처·라이선스·승인 내역·해시를 기록한다.
- [ ] 승인한 PNG와 관련 SpriteFrames를 연결한 뒤 `tests/test_art.py`, `tests/test_asset_binding.gd`, `tests/test_animation.gd`를 실행한다. 사용한 Godot 버전과 게임 화면 캡처 경로를 해당 항목에 남긴다.
