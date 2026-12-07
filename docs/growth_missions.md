# 숙련도 성장 미션 적용 결과

## 성장 조건과 보상

| 숙련도 | Lv.1에서 완료할 목표 | 기존 Lv.2 보상 예시 |
|---|---|---|
| 농사 | 첫 수확, 서로 다른 작물 2종 수확, 비료를 사용한 작물 재배, 직접 수확한 품목 판매 | 상추 씨앗·계절별 새 단작 씨앗, 뼛가루, 괭이 구매 자격 |
| 채집 | 나뭇가지 채집, 덩굴 채집, 채집 재료로 호미 또는 손도끼 제작 | 가방 18칸에서 24칸으로 확장, 나무 상자와 나뭇가지 더미 제작법 |
| 벌목 | 첫 벌목, 손도끼 제작, 손도끼로 벌목 | 손도끼 벌목 시간이 5초에서 4초로 단축, 목재 묶기 |
| 설치 | 동시에 세운 울타리의 최고 기록을 8칸 늘리기 | 현재 보상은 Lv.1 나무 울타리 제작법이며 Lv.2 추가 해금은 미정 |

설치 Lv.1부터 목조 제작대에서 목재 1개와 나뭇가지 2개로 울타리 2개를 2초에 만든다. 동시에 세운 울타리의 최고 기록을 8칸 늘리면 설치 Lv.2가 된다. 이전 저장의 울타리는 시작 기록에 포함되며, 회수한 울타리를 다시 세워 같은 규모가 되면 진행도는 유지된다.

첫 손도끼 벌목으로 첫 벌목과 손도끼 사용을 함께 달성할 수 있다. 일반·희귀 수확물은 품종 집계에서 하나로 세고, 판매는 실제 수확한 품목의 등급까지 확인한다. 비료는 파종 전후 어느 쪽에 주어도 작물과 비료가 같은 칸에 갖춰지면 인정한다. 벌레 출현을 기다릴 필요가 없으며 소똥 비료는 첫 수확물의 판매 대금으로 구매할 수 있다.

## 구현과 이전

기존에는 경작·파종·수확, 채집, 벌목 완료 시 숙련도별 점수를 더하고 기준값을 넘으면 레벨을 올렸다. 행동별 점수표, 다음 레벨 필요량, 현재 경험치 계산과 화면 숫자를 제거했다. 작업 시간, 품목별 레벨 조건, 구매·제작법, 가방 크기는 기존 레벨 조회를 사용한다.

농사 작업, 채집, 거래·제작의 성공 지점에서 실제 행동과 품목·도구 정보를 전달한다. 행동 기록은 같은 종류·품목·도구를 합산한다. 미션 정의는 도달할 레벨별로 관리하며 고유 ID, 행동, 품목·도구 조건, 목표 횟수 또는 서로 다른 품목 수를 지정한다. 숙련도 모델이 해당 레벨의 목표를 모두 채웠을 때 레벨과 해금을 한 번 갱신한다. 다음 단계가 열릴 때 이전 기록도 조회한다. 현재 새 게임에서 달성할 수 있는 단계는 네 숙련도 모두 Lv.2까지다.

저장 형식 v3에는 레벨, 행동 기록, 달성한 미션 ID와 읽지 않은 알림을 담는다. v1·v2는 종전 기준으로 도달한 레벨과 배운 제작법을 보존한다. 검증된 재생성 대기 채집물, 벌목·재생한 나무, 비료를 준 작물, 남아 있는 반복 수확 작물의 수확 횟수를 이관한다. 사라진 단작의 품종, 구매와 제작의 구분, 사용한 도끼처럼 출처가 남지 않은 정보는 복구할 수 없다.

## 변경 파일

| 구분 | 파일 |
|---|---|
| 미션 정의와 판정 | `config/progression/{skill_definition.gd,farming.tres,foraging.tres,logging.tres,installation.tres,recipe_wooden_fence.tres}`, `features/progression/progression.gd`, 신규 `features/progression/action_history.gd` |
| 행동과 거래 | `features/tools/tilling.gd`, `features/farm/farm_grid.gd`, `features/inventory/inventory.gd`, `features/shop/seed_shop.gd` |
| 저장 이관 | `game/game_save.gd`, `game/main.gd` |
| 숙련도 화면 | `features/progression/{skill_panel.gd,skill_row.tscn}`, 신규 `features/progression/mission_row.gd`와 `mission_row.tscn`, `features/inventory/{inventory_ui.gd,inventory_ui.tscn}` |
| 언어와 안내 | `localization/{en,ja,zh_CN}.po`, `AGENTS.md`, `README.md`, `assets/ui/README.md`, `docs/{game_design,save_state_design,mastery_balance,growth_missions}.md` |
| 미션 검증 | 신규 `tests/test_growth_missions.gd`, `tests/mission_fixture.gd`, `tests/{test_progression,test_lv2_progression,measure_mastery}.gd` |
| 농사·채집·벌목 회귀 | `tests/test_{spring_crops,year_round_farming,rare_crops,work_target,logging,forage,seasonal_forage,seasonal_gathering,pebble,sprinkler,mouse_placement}.gd` |
| 저장·거래·UI 회귀 | `tests/test_{game_save,inventory,inventory_stacks,storage_chest,twig_bundle,recipe_request,seed_shop,ui_theme,screenshots}.gd`, `tests/screenshots/{skills,skills_tip,growth_missions}.png` |

새 GDScript에는 UID 파일을 함께 추가했다. 삭제한 파일은 없다.

## 테스트 및 실행 화면

Godot 4.6.2로 미션·작업·저장·거래·UI 관련 테스트 26종을 통과했다. 현재 농사 승급 테스트에서는 첫 봄에 시금치를 팔아 열무 씨앗과 소똥 비료를 사고, 열무에 비료를 준 뒤 수확해 상추 씨앗을 구매하는 경로와, 실제 필드에서 채집한 재료로 손도끼를 만들어 벌목하는 경로를 확인했다. 미정인 다음 단계는 테스트 전용 정의를 넣어 이전 기록 인정과 상한 처리를 검증했다. 저장 테스트는 실제 파일을 반복해서 읽고 가방·상자·골드·제작법과 복원된 행동 기록을 비교한다.

숙련도 창은 카테고리 탭, 트리, 레벨 명패, 해금 슬롯, 현재 숙련도, 성장 목표 목록, 목표 행으로 나뉜다. 각 탭은 같은 화면을 사용하며 목표 수와 해금 정보는 선택한 분야에서 읽는다. [숙련도 씬](../features/progression/skill_panel.tscn)

704×448에서 실제 게임 입력으로 촬영한 기준 화면 여섯 장의 픽셀이 일치했다. 400×300 영문 창과 1408×896 한국어 창에서도 탭 전환과 승급 상태를 확인했다. 레이아웃 테스트는 여섯 가지 창 크기에서 한 레벨에 해금 슬롯 24개, 목표 목록에 20개를 넣어 마지막 항목까지 스크롤되는지 검사한다. [숙련도 검증](../tests/test_progression.gd)

![농사 목표 네 개 중 하나를 달성한 숙련도 화면](../tests/screenshots/growth_missions.png)
