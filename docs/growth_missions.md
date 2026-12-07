# 숙련도 성장 미션 적용 결과

## 성장 조건과 보상

| 숙련도 | Lv.1에서 완료할 목표 | 기존 Lv.2 보상 예시 |
|---|---|---|
| 농사 | 목조 제작대 설치, 직접 수확한 시금치 5포기(붉은 시금치 포함)를 이장님께 전달, 목조 제작대에서 소똥 비료 1개 제작 | 상추 씨앗·계절별 새 단작 씨앗, 뼛가루, 괭이 구매 자격 |
| 채집 | 나뭇가지 채집, 덩굴 채집, 채집 재료로 호미 또는 손도끼 제작 | 가방 18칸에서 24칸으로 확장, 나무 상자와 나뭇가지 더미 제작법 구매 가능 |
| 벌목 | 첫 벌목, 손도끼 제작, 손도끼로 벌목 | 손도끼 벌목 시간이 5초에서 4초로 단축, 목재 묶기 |
| 설치 | 동시에 세운 울타리의 최고 기록을 8칸 늘리기 | 현재 보상은 Lv.1 나무 울타리 제작법이며 Lv.2 추가 해금은 미정 |

설치 Lv.1부터 목조 제작대에서 목재 1개와 나뭇가지 2개로 울타리 2개를 2초에 만든다. 동시에 세운 울타리의 최고 기록을 8칸 늘리면 설치 Lv.2가 된다. 이전 저장의 울타리는 시작 기록에 포함되며, 회수한 울타리를 다시 세워 같은 규모가 되면 진행도는 유지된다.

첫 손도끼 벌목으로 첫 벌목과 손도끼 사용을 함께 달성할 수 있다. 농사는 목조 제작대를 설치하면 첫 목표를 달성한다. 직접 수확한 시금치 다섯 포기를 이장님께 건네면 두 번째 목표를 달성한다. 일반 시금치를 먼저 전달하고 부족한 수량만 붉은 시금치로 채운다. 이전 저장에서 설치한 제작대와 이미 마친 전달도 인정한다. 전달 후 이장님에게 소똥 비료 제작법을 배우고 대화를 닫으면 첫 제작 의뢰를 받는다. 목조 제작대에서 소똥 비료 1개를 완성하면 농사 Lv.1의 세 목표를 모두 달성해 Lv.2가 된다. 완성한 비료는 가방에 남는다.

작물 전달 의뢰는 기본 작물 ID 하나로 일반·희귀 수확물을 함께 센다. 예를 들어 상추 5포기 의뢰에서 일반 상추 4포기와 거대 상추 2포기를 가지고 있으면 일반 4포기와 거대 상추 1포기를 전달한다. 서로 다른 작물 수를 세는 목표에서도 두 품질은 한 종으로 계산한다.

## 의뢰 난이도별 지급액

이장님의 의뢰는 완료 시 보상을 한 번 지급한다. 목조 제작대 설치에는 난이도별 기본 금액을, 잔치용 시금치 전달에는 전용 보상 29원을 적용한다.

| 단계 | 난이도 | 지급액 | 배정 기준과 현재 적용 |
|---|---|---:|---|
| 1 | 매우 쉬움 | 5원 | 짧고 간단한 의뢰의 기본 금액 |
| 2 | 쉬움 | 12원 | 다음 활동을 여는 기본 작업. 목조 제작대 설치 |
| 3 | 보통 | 24원 | 보통 난이도 의뢰의 기본 금액 |
| 4 | 어려움 | 40원 | 여러 공정을 거치거나 값비싼 재료를 납품하는 의뢰용 |
| 5 | 매우 어려움 | 60원 | 여러 생산 주기에 걸쳐 복수의 고가 품목을 준비하는 의뢰용 |

제작대 설치 보상 12원으로 시금치 씨앗 한 봉(10원)을 살 수 있다. 시금치 5포기를 준비하면 체크가 켜지고, 이장님께 건네면 29원이 입금된다. 두 의뢰의 보상 합계는 41원이다.

난이도별 기본 금액은 `config/request_rewards.gd`에서 관리한다. 시금치 전달 보상은 이장님 인스펙터의 `feast_delivery_reward`에서 조정한다. 구버전에서 준비금 5원을 받았다면 전달 시 남은 24원만 지급한다. 이미 납품한 농장은 과거 지급액의 합계를 보존하고, 지급 이력이 없는 이전 저장은 확인 가능한 완료 의뢰만 한 번 정산한다.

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
| 저장·거래·UI 회귀 | `tests/test_{game_save,inventory,inventory_stacks,storage_chest,twig_bundle,seed_shop,ui_theme,screenshots}.gd`, `tests/screenshots/{skills,skills_tip,growth_missions}.png` |

새 GDScript에는 UID 파일을 함께 추가했다. 삭제한 파일은 없다.

## 테스트 및 실행 화면

Godot 4.6.2로 미션·작업·저장·거래·UI 관련 테스트 26종을 통과했다. 신규 미션 통합 테스트에서는 처음 받은 시금치 씨앗 다섯 개를 재배하고 이장님께 전달하는 경로와, 실제 필드에서 채집한 재료로 손도끼를 만들어 벌목하는 경로를 확인했다. 미정인 다음 단계는 테스트 전용 정의를 넣어 이전 기록 인정과 상한 처리를 검증했다. 저장 테스트는 실제 파일을 반복해서 읽고 가방·상자·골드·제작법과 복원된 행동 기록을 비교한다.

숙련도 창에서 성장 목표와 이장님 의뢰는 받은 레벨 순서의 세로 타임라인에 표시한다. 농사 Lv.1에는 제작대 설치, 시금치 전달, 소똥 비료 제작이 의뢰를 받은 순서대로 나타난다. 승급 후에도 세 목표는 Lv.1 아래에 완료 표시와 함께 남는다. 상단 게이지에는 현재 레벨에서 받은 목표만 집계한다. [숙련도 씬](../features/progression/skill_panel.tscn)

704×448에서 실제 게임 입력으로 촬영한 기준 화면 일곱 장의 픽셀이 일치했다. 1408×896 화면에서도 농사 Lv.1의 완료한 목표 두 개와 남은 비료 제작 목표가 함께 표시되는 것을 확인했다. 레이아웃 테스트는 여섯 가지 창 크기에서 한 레벨에 해금 슬롯 24개, 목표 목록에 20개를 넣어 마지막 항목까지 스크롤되는지 검사한다. [숙련도 검증](../tests/test_progression.gd)

![농사 목표 두 개 중 하나를 달성한 숙련도 화면](../tests/screenshots/growth_missions.png)
