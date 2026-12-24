# 게임 UI 점검 결과

## 2026-12-11 공통 UI 개편

[공식 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/ui-design-system/reference.jpeg)의 어두운 목재, 양피지, 음각 슬롯 팔레트를 공통 테마에 적용했다. 공통 크기와 검수 절차는 [UI 규격](../assets/ui/README.md)에서 관리한다. 창틀, 헤더, 슬롯, 목록, 수량 조절, 툴팁은 기존 구현을 재사용했다. 보관 상자와 가방의 슬롯은 36px로 통일했다. 상품과 제작법은 아이콘·이름이 함께 보이는 32px 목록으로 바꿨다.

도움말의 배율 설정은 사용자 파일에 저장하며 게임 월드 카메라와 독립적으로 적용된다. UI 검증은 여러 창 크기에서 배율·패널 위치를 점검한다. 상점 검증은 긴 상품명, 대량 견적, 잠금, 빈 목록, 마우스와 스크롤을 확인한다. 비주얼 검수는 기본 한국어, 좁은 영어, 확대 일본어와 중국어 간체 실행 화면을 기준으로 했다.

## 이전 개편 기록

Godot 4.6.2의 실제 게임 창을 변경 전후에 각각 캡처했다. 비교 이미지의 **왼쪽은 변경 전, 오른쪽은 변경 후**다. HUD·인벤토리는 704×448, 상점 화면은 1408×896 원본을 무손실로 나란히 붙였다.

## 기존 규칙과 구현의 차이

| 점검 대상 | 확인한 차이 | 적용한 변경 |
|---|---|---|
| 스킬·규격서 | 프로젝트에 게임 UI 전용 SKILL.md가 없었다. AGENTS.md에는 소켓·아이콘·PNG 규격이 있었지만 버튼 상태와 공통 글꼴은 빠져 있었다. ASSET_SPEC.md에는 실제 PNG 인벤토리와 상점을 임시 평면 UI로 설명한 문장이 남아 있었다. | 프로젝트 스킬을 추가하고 AGENTS.md에서 연결했다. 역할별 수치와 사용법은 UI 규격서, 실제 값은 Godot Theme에서 관리한다. |
| 상점 대화·거래 | 대화 선택지는 PNG였지만 거래 화면은 씬 내부의 평면 스타일, 시스템 글꼴, 런타임에 생성한 기본 탭을 혼용했다. | 대화의 기존 위치를 유지하고 구매·판매 전환, 상품 선택, 카테고리, 수량, 실행을 공통 테마에 연결했다. 이후 상점 여백 조정에서 4열 카드의 폭을 늘려 목록·상세에서 전체 품목명을 표시한다. 상품 정보는 오른쪽 상세에 모으고 인벤토리에서 아이템 툴팁을 제공한다. |
| 인벤토리·퀵슬롯·HUD | 기존 슬롯의 금테와 명패는 완성되어 있었다. 닫기 버튼은 선택 슬롯을 축소해 썼고 툴팁을 열 때마다 별도 스타일을 만들었다. HUD와 수량 글꼴도 화면별 기본값에 의존했다. | 실제 슬롯과 스킨 교체 경로를 유지하고 닫기·글꼴·툴팁을 공통화했다. 표준 조작법 툴팁과 아이템 툴팁이 같은 목재 패널을 사용한다. |
| 실제 스킬 준수 확인 | 문서만으로는 동적 카테고리·아이템 버튼과 런타임 팝업에 적용되는 스타일을 확인하기 어려웠다. | 실제 메인 씬에서 스타일 출처·PNG·선택·포커스·비활성 전환 크기를 검사하고 마우스 호버로 아이템 툴팁을 열어 확인했다. |

## 화면별 전후 비교

| 화면 | 확인 항목 | 실행 캡처 |
|---|---|---|
| 농장 HUD·퀵슬롯 | 키 번호, 선택 금테, HUD 글자 | [전후](../assets/previews/ui_review/quickslots_initial.webp) |
| 인벤토리 | 같은 소켓, 닫기 명패, 수량 위치 | [전후](../assets/previews/ui_review/inventory.webp) · [실제 아이템 툴팁](../assets/previews/ui_review/tooltip.png) |
| 상점 진입 대화 | 말풍선과 선택지의 중앙 정렬, 두 선택지와 × | [전후](../assets/previews/ui_review/shop_dialogue.webp) |
| 상점 구매 불가 | 자금 부족 시 실행·수량 상태 | [전후](../assets/previews/ui_review/seed_shop_ui.webp) |
| 상점 구매 가능 | 구매 토글, 씨앗 카테고리, 상품명, 거래 실행 | [전후](../assets/previews/ui_review/shop_buy_ready.webp) · [원본 크기 상세](../assets/previews/ui_review/shop_detail.png) |
| 상점 판매 | 반대편 토글 선택, 전체 판매 조작 | [전후](../assets/previews/ui_review/shop_sell.webp) |
| 빈 판매 목록 | 빈 바구니, 구매로 복귀 | [전후](../assets/previews/ui_review/shop_empty.webp) |


## 변경 리소스

- [공통 테마](../assets/ui/farm_theme.tres)와 [UI 규격](../assets/ui/README.md)에 역할, 상태, 글꼴, 아이콘, 여백을 정의했다. 버튼 원화에서 호두나무·잎색·자작나무·금색의 48×24px PNG 네 종을 분리했다. 원본과 라이선스·투명도 기록은 [에셋 계약](../assets/asset_contract.json)에 있다.
- [목조 프레임](../features/ui/wood_frame.tscn)과 [공통 대화창](../features/ui/dialogue_frame.tscn)을 사용한다. 프로젝트 기본 테마는 [project.godot](../project.godot)에서 지정한다.
- [프로젝트 스킬](../.agents/skills/tiny-forest-ui/SKILL.md), [개발 규칙](../AGENTS.md), [에셋 규격](../assets/ASSET_SPEC.md)에 구현과 실행 검증 경로를 연결했다.

## 검증

| 실행 | 결과 |
|---|---|
| 공통 UI, 동적으로 생성된 탭·상품, 툴팁·슬롯, 상태 전환 | test_ui_theme.gd 308개 통과 |
| 상점 진입·구매·판매·재구매·입력 잠금 | test_seed_shop.gd 캡처 포함 116개 통과 |
| 인벤토리·퀵슬롯·장비 | test_inventory.gd 255개 통과 |
| 이동·물·비료 | test_movement.gd 414개, test_farm_care.gd 77개 통과 |
| PNG·애니메이션·에셋 바인딩·배치 | test_art.py 7개, test_animation.gd 244개, test_asset_binding.gd 108개, test_asset_layout.gd 25개 통과 |

**예외와 검증 범위.** 조작 가능한 메뉴 버튼은 모두 공통 테마 또는 공통 슬롯을 사용한다. 화면 검수 환경은 macOS의 Godot GL Compatibility이며 Windows·Linux 실행 및 모니터별 가독성은 미확인이다.
