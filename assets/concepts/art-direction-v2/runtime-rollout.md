# 아트 디렉션 v2 게임 적용 기록

2026-12-13 대표 원화와 봄 마을 시안 방향을 승인받은 뒤, 내장 ImageGen으로 개별 소재·품목·동작 시트를 제작했다. [생성 원본](https://github.com/yeaseul7/tiny-forest/tree/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/approved-style-sources) · [당시 제작 지시](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/production-prompts.json) · [당시 교체 목록과 크롭 규격](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/production-regions.json)

## 변경 범위

정적 실행 연결이 확인된 PNG 311개 중 207개를 교체했다. 아이템 83개, 구조물 38개, 지형 25개, 작물 39개, 효과 16개, 필드 사건 3개, 초상화 3개다.

- 지형은 올리브색 잔디, 황토길, 마른 흙, 젖은 흙으로 정리했다. 기존 47종 연결 알파와 8변형 인덱스에 새 흙 질감을 배치하고, 기본 흙은 4변형을 사용한다. 봄·여름·가을·겨울 나무와 벚나무 원화에는 각 계절 색을 사용했다.
- 기본집은 네 지붕색 모두 벽과 지붕을 새로 그렸다. 상점·이장님 댁·우디 집 외관과 다섯 실내는 기존 출입구 및 가구 배치에 맞춰 재작업했다.
- 작업대의 상하좌우, 상자의 방향과 개폐, 울타리 난간과 기둥, 그루터기, 벤치, 월드와 가방의 채집 아이콘을 같은 목재와 식생 색으로 맞췄다.
- 도구 아이콘, 씨앗·수확물·희귀 작물, 성장 및 재성장 시트, 이장님·상점 주인·우디 초상화, 참새와 수확 반짝임 및 날씨 효과를 교체했다.
- 교체한 PNG는 기존 경로, 원본 크기, 알파와 import 설정을 사용한다. 캐릭터의 발과 손 도구, 농지 크기, 카메라 배율, 맵 좌표, 이동과 설치 판정, 사용자 저장 및 UI 레이아웃은 기존 기술 계약을 적용한다.

## 실제 실행 화면

- [봄 농장 적용 전·후](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/world-before-after.png)
- [단일·연속·불규칙·물주기 혼합 연결 검수](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/farm_connections.png)
- [사계절 실행 화면](https://github.com/yeaseul7/tiny-forest/tree/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/seasons)
- [날씨 효과 실행 화면](https://github.com/yeaseul7/tiny-forest/tree/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/weather)
- [기본집 실내](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/cabin_interior.png) · [우디 작업실](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/woody-room.png)
- [상점 매대와 아이콘](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/seed_shop_ui.png) · [상점 주인 초상화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/shop_dialogue.png)

## 적용 유보 및 유지

- Compact UI와 Warm & Dark 테마의 패널·키캡·프레임은 승인된 UI 자산을 유지한다. 품목 아이콘은 교체한 PNG를 같은 슬롯에서 사용한다.
- 이 기록은 월드 에셋을 바꾼 시점의 결과다. 이후 적용한 [농부·주민 동작과 손 도구](character-motion/README.md)는 별도로 기록한다. 초상화는 기존 인물의 의상과 얼굴을 참조해 교체했다.
- [전체 조사표](runtime-inventory.tsv)에서 정적 실행 연결을 찾을 수 있다. 필드 인물·손 도구·승인 UI를 포함해 104개는 기존 원화를 사용한다. 이 중 지형 10개는 계절 길 연결·밭 바깥 테두리·덩굴을 포함한다. 작물 3개는 마른·젖은 파종 표시와 희귀 쪽파다. 효과 2개는 호미 먼지와 스프링클러 물줄기다.
- 월드 공간은 기존 배치에서 검증했다. 1단계의 새 마을 배치·1.25배 카메라 비교는 검토 자료로 보관한다.

## 검증 방법

Godot 4.7.2와 Python/Pillow로 확인한다. `prepare_runtime_art.py`는 이미지 편집기에서 만든 원본을 크롭하고 투명 픽셀과 셀 배치를 정리한다. `--preview`로 임시 출력, `--apply`로 등록된 PNG만 재현할 수 있다. 입력 SHA-256이 등록된 원본과 달라지면 대상 덮어쓰기를 중단한다. 게임 실행과 테스트에는 이 도구를 호출하지 않는다.

Godot 헤드리스 검증 29종 중 26종이 통과했다. 파종과 봄 작물 테스트는 초기 시금치 씨앗을 5개로 고정해 현재 초기 설정 6개에서 실패했다. 봄 풍경 테스트는 시작 농장 화면의 벚나무 표시 기대에서 실패했다. 파종과 봄 풍경은 최초 원화 교체 전에도 재현된 실패다. Python 아트 검증은 13개 모두 통과했다. 상추·쪽파 검증의 PNG 해시는 교체한 원화로 갱신했고, 기존 셀 정렬·변형·알파 검증을 통과했다. 농지 캡처는 Timer에서 `hide()`를 호출하지 않도록 고쳐 네 가지 검수 화면을 저장했다.
