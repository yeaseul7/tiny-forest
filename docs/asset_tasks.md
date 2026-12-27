# Tiny Forest 에셋 작업 목록

## 2026-12-23 작업 현황

| 범위 | 상태 | 다음 작업 |
|---|---|---|
| 주택·주방·목공소, 생활 품목 40종과 별도 숯·숯가마 | 적용 완료 | 기존 원화와 적용 화면은 아래 1~3절에 보관 |
| 타이틀 화면 | 게임 연결 완료 | [햇살 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/tiny-forest-main-sun-1232x706.png) · [토마토를 먹는 동작과 날씨 전환](../game/title_farm.tscn) · [동작 시트](../assets/ui/title/tomato_arms.tres) |
| 농사·채집 Lv.10 성장 기준 | 적용 완료 | [누적 경험치·가방·기존 저장 이관](growth_missions.md) 유지. 아직 없는 품목은 점수만 설정된 경우가 있다. |
| 농사·채집 Lv.6~10 신규 콘텐츠 | **F6·G6·F7·G7·F8·G8·F9·G9·F10·G10 적용 완료** | [품목별 제작 목록과 적용 조건](mastery_content_tasks.md) · 과수 5종·과수 도구 2종·산과일 5종·채집 바구니·산과일 요리 5종 적용 |

32차 농사·채집 연계 요리 5종을 주방과 모닥불에 적용했다. [원화](../assets/concepts/forest-dishes/dishes.png) · [조리법](mastery_content_tasks.md) · [검증](../tests/test_forest_dishes.gd)

33차 부엽토와 특품 과일 5종을 적용했다. [원화](../assets/concepts/orchard-care/items.png) · [제작과 품질 조건](mastery_content_tasks.md) · [검증](../tests/test_orchard_care.gd)

### Lv.6~10 제작과 게임 적용

F는 농사, G는 채집이며 숫자는 해금 레벨이다. 원화 승인, 게임 연결, 저장 복원과 실행 화면 확인까지 끝나면 [세부 목록](mastery_content_tasks.md)에서 완료 표시하고 시안과 검증 경로를 기록한다.

| 레벨 | 농사 | 채집 |
|---|---|---|
| 6 | F6 · 과수 5종, 과일 바구니와 장대 | G6 · 산과일 5종, 잼·청·차, 채집 바구니 |
| 7 | F7 · 덩굴 작물 5종, 지지대·시렁·방조망·개량 급수 적용 | G7 · 밤 채집 3종과 곤충 관찰 2종, 야간 도감과 가공품 4종 적용 |
| 8 | F8 · 가공 시설 5종, 발효·저장 식품 7종 적용 | G8 · 가을 숲 재료 6종·갈퀴·가공품 6종·재료 묶음 적용 |
| 9 | F9 · 겨울 작물 5종과 겨울 재배 시설·자재 5종 적용 완료 | G9 · 약초·버섯 6종과 뿌리 채집용 삽·버섯 원목·약초 건조대·약탕기, 가공품 5종 적용 완료 |
| 10 | F10 · 개량 품종 5종과 품종 연구대 적용 완료 | G10 · 야생 수목 3종, 군락 2종, 밀원 정원·생태 연못과 숲의 도감 적용 완료 |

이미 연결한 밤나방, 정원등, 작은 온실, 채종대, 건조대, 화단, 토종 벌통과 산딸기 덤불은 재사용한다. 새로 그릴 부분과 기존 상태를 세부 목록에서 구분한다.

## 1. 작은 목조 주택 · 신규 원화 5종

**주택 외관 적용 완료** · [초기 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-build/stages.png)과 [Godot 4.7.2 적용 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-build/applied.png). 착공 당일에는 각목과 기초석을 놓고, 다음 날에는 텐트 양옆에 판자벽을 세우고 오른쪽에 사다리를 둔다.

[건축 설계](game_design.md)와 [건축 진행 상태](../features/cabin/home_build.gd)에 맞춰 계약부터 입주까지 연결했다. 기존 4×3칸 부지, 출입구 위치, 공사 기간을 유지한다.

| 순서 | 제작 대상 | 현재 표시 | 시안에서 확인할 점 |
|---|---|---|---|
| 1 | 착공 당일 자재 더미 | [각목](../assets/structures/starter_cabin/lumber.png)과 [기초석](../assets/structures/starter_cabin/stones.png) 적용 완료 | 텐트 오른쪽에 자재를 모아 출입구와 우디의 작업 자리를 비운다. |
| 2 | 다음 날 목조 골조 | [벽체와 사다리](../assets/structures/starter_cabin/walls.png) 적용 완료 | 골조 중앙으로 텐트 입구가 보인다. |
| 3 | 주택 내부 배경 · [빈집](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-interior/preview-empty.png) | [원목 실내](../assets/structures/starter_cabin/interior.png) 적용 완료 | 가구 13×3칸과 중앙 출입구를 유지한다. 침대와 상자는 배경에서 분리한다. |
| 4 | 주방·아궁이 · [오른쪽](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-interior/applied/right-cooking-2x.png)과 [왼쪽](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-interior/applied/left-cooking-2x.png) | [주방 씬](../features/cabin/kitchen_view.tscn) 적용 완료 | 아궁이·불꽃·솥을 함께 반전한다. [조리 상태별 모습](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-interior/hearth-states.png)을 실제 조리 진행에 맞춰 표시한다. |
| 5 | 목공소 탁자 위 설계도 · [크림색 A안 25% 축소](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/cream-size-comparison.png) | [설계도](../assets/structures/woody_blueprint.png) 적용 완료 | [두 해상도의 목공소 화면](../assets/concepts/woody-blueprint/README.md)에서 집 모형 옆 도면이 승인 시안과 일치한다. |

- [x] 자재 더미와 골조를 [공사 화면](../features/farm/farm_view.gd)에서 비교한다. 두 단계 모두 텐트에 출입할 수 있고 우디의 망치질이 가려지지 않는지 확인한다.
- [x] Godot 4.7.2에서 [주택 내부](../features/cabin/cabin_room.gd)의 가구 위치, 상자 내용물, 좌우 배치와 회수, 조리 중 저장 복원과 [완성 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/home-interior/applied/left-ready.png)을 확인했다.
- [x] [목공소](../features/cabin/woody_room.gd)에서 건축 제안 전후 도면 표시와 [계약 화면](../features/cabin/home_contract.gd) 진입을 확인한다.
- [x] [주택 건축 테스트](../tests/test_home_build.gd)로 저장 후 재개와 계약 이틀 뒤 완공을 확인한다.

## 2. 생활 숙련도 · 40종 적용 완료

[품목별 전후 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-art/review/comparison.png) · [시설과 상태별 모습](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-art/review/world.png) · [숙련도 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-art/review/skills.png)

아래 수량은 [품목 데이터](../config/progression/life_catalog.gd) 기준이다. [현재 실행 화면](../assets/concepts/life-art/README.md#적용-후-실행-화면)에서 가방, 숙련도, 온실과 벌목을 확인할 수 있다.

- [x] **농사 3종** — 모종판, 채종대, 작은 온실
- [x] **벌목 11종** — 판재, 나무 의자, 수액통, 나무 수액, 수액 시럽, 단단한 목재, 원목 벤치, 장인의 도끼, 긴 원목, 큰 들보, 나무 위 오두막
- [x] **채집 17종** — 들꽃, 향긋한 들풀, 꽃다발, 허브차, 느타리버섯, 표고버섯, 버섯 꼬치, 건조대, 말린 버섯, 들꿀, 밀랍, 꿀사탕, 꿀시럽 과자, 밀랍초, 산딸기 모종, 야생화 씨앗, 토종 벌통
- [x] **설치 9종** — 나무 대문, 디딤돌길, 등불 평상, 정원등, 화단, 상자 확장, 길가 좌판, 정자, 장터 종

### 적용 및 검증

- [x] [별도 승인된 숯·숯가마](../assets/concepts/charcoal-kiln/README.md)를 유지하고 나머지 40종의 아이콘과 [필드 원화](../features/progression/life_view.gd)를 연결했다.
- [x] Godot 4.7.2에서 [장인의 도끼](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-art/applied/chop1.png)의 손 접점과 대문 개폐, 정원등 점등, 좌판 진열, 밤나방을 확인했다. [생활 시설](../tests/test_life_field.gd), 아트, 에셋 연결, 애니메이션 검사를 통과했다.

## 3. 생활 시설 추가 상태와 동작

**생산 시설 5종 적용 완료** · [상태별 승인 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/states.gif) · [Godot 4.7.2 실행 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/applied/production.gif)

- [x] 모종판 한 포기와 온실 네 포기에 실제 작물과 완료 시각을 반영하고 숯가마에 불씨, 연기와 완성된 숯을 표시한다.
- [x] 건조대와 채종대에서 즉시 교환 성공 시에만 투입물과 결과물을 표시한다. [생활 시설 테스트](../tests/test_life_field.gd)에서 가방 포화, 재사용과 시설 회수를 확인한다.

**생활 시설과 채집물 5종 적용 완료** · [최초 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/compare.png) · [실행 전후 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/comparison.png) · [원화와 표시 규격](../assets/concepts/life-states/README.md)

- [x] 토종 벌통과 수액통에 채취 가능한 상태를 표시한다.
- [x] 설치한 산딸기 덤불과 야생화는 수확 후 잎과 줄기만 남긴다.
- [x] 24칸 상자에 철띠를 두르고 실내 이동과 필드 4방향 열기 동작을 확인한다.

**필드 생동감 4종 적용 완료** · [승인 시안과 표시 규격](../assets/concepts/field-motion/README.md) · [Godot 4.7.2 실행 영상](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/applied/motion.gif)

- [x] 벌통과 가까운 꽃 사이의 꿀벌 두 마리, 수액 꼭지에서 통으로 떨어지는 방울을 표시한다.
- [x] 우디의 두 번 연속 망치질에 파편과 소리를 맞추고, 주방의 불이 켜진 동안 굴뚝 연기를 표시한다.

## 4. 재사용할 에셋과 공통 검수

기존 [텐트와 가구](../assets/structures/starter_tent/), [완성 주택 지붕 4색](../assets/structures/starter_cabin/), [게시판](../assets/structures/request_board.png)은 유지한다. 열린 대문, 불 켠 정원등, 진열된 좌판은 [생활 시안](../assets/concepts/life-art/README.md)에 포함되어 있다.

- [ ] [공식 마을 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png)과 [에셋 규격](../assets/ASSET_SPEC.md)을 참고해 원본과 비교판을 `assets/concepts/`에 보관한다.
- [ ] 원화와 주변 환경을 함께 비교해 승인받고 [에셋 계약](../assets/asset_contract.json)에 출처·라이선스·승인 내역·해시를 기록한다.
- [ ] 승인한 PNG와 관련 SpriteFrames를 연결한 뒤 `tests/test_art.py`, `tests/test_asset_binding.gd`, `tests/test_animation.gd`를 실행한다. 사용한 Godot 버전과 게임 화면 캡처 경로를 해당 항목에 남긴다.
