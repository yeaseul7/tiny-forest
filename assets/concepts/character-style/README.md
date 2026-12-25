# Tiny Forest 인물 제작 기준

인물 화풍은 [아트 디렉션 v2의 공식 마을 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png)을 첫 번째 참조로 쓴다. 같은 종류로 승인받은 전신·초상화 대표 원화가 있으면 함께 사용한다. [기존 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/farm-shop/shopkeeper_farmer_style_comparison.png)과 [필드 발선 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/proposed_field_lineup.png)는 인물의 특징과 비율을 확인하는 자료다.

## 7인 라인업 적용

[승인 정면 원화](village_lineup_v1.png)는 왼쪽부터 주인공, 이장님, 상점 주인, 우디, 순덕 할머니, 성호, 은주다. 새 동작은 이 순서와 의상, 머리 모양, 따뜻한 갈색 외곽선을 참조한다. 이전 제작 기록은 당시 모습을 설명한다.

- 주인공은 정면 대기와 걷기에서 눈과 노란 머리끈을 같은 위치에 맞춘다. 걷기 중 세로 이동은 홀수 프레임에서 1px다. 농기구와 물줄기는 기존 분리 시트를 유지한다.
- 우디의 머리 긁기와 사장님의 손 흔들기는 각각 전용 3프레임 시트를 사용한다. 대화 초반에 한 번 재생하고 눈을 깜박이는 대기로 돌아온다. 이장님은 체크 셔츠와 멜빵, 순덕 할머니는 짧은 파마머리와 자수 조끼를 유지한다.
- 성호와 은주는 초록색·붉은색 모자 띠로 구분한다. 두 사람이 함께 쓰는 시트는 논리 1px당 원본 2px다. 대기와 차 마시기는 96×82, 평상은 96×84, 이동과 일어서기는 104×88이다. 실내와 필드에서 같은 발선을 쓰고 대화 중 눈 깜박임은 정면 시트를 참조한다.

## 공통으로 맞출 부분

| 요소 | 필드 전신 | 대화 초상화 |
|---|---|---|
| 시점과 비율 | 모자 윗면과 양쪽 신발 앞코가 보이는 완만한 탑뷰 정면. 발을 모은 중립 자세에서 머리 폭·어깨 폭을 주인공 옆에서 비교한다. | 기존 대화창에서 눈높이와 얼굴의 표시 크기를 먼저 맞춘다. 의상과 손짓은 얼굴 아래로 배치한다. |
| 얼굴 | 눈·눈썹을 읽을 수 있는 어두운 덩어리로, 코·볼은 따뜻한 중간색으로 표현한다. 안경이 양쪽 눈을 한 덩어리로 덮는지 기본 배율에서 확인한다. | 머리 가르마, 눈 간격, 안경 모양, 옷깃을 전신과 맞춘다. 표정을 바꿀 때 같은 얼굴에서 눈썹·눈·입만 움직인다. |
| 빛과 소재 | 좌상단 빛, 턱·소매 아래 그늘. 머리·피부·옷은 기본색·밝은 면·그늘의 큰 덩어리부터 잡는다. 겹치는 경계에는 따뜻한 어두운 선을 쓴다. | 같은 피부색 계열과 빛 방향을 사용한다. 주름과 무늬는 얼굴보다 낮은 대비로 묶는다. |
| 픽셀 | 투명 여백, 불투명 픽셀, 최근접 표시. 주인공 소매와 눈을 옆에 두고 선 굵기를 맞춘다. | 모자 가장자리와 볼 윤곽의 계단이 대화창 크기에서도 보이는지 확인한다. |

**인물별로 유지할 특징**은 주인공의 두건 없는 갈색 머리·왼쪽 어깨 앞으로 땋은 머리와 노란 고무줄·초록 작업복, 이장님의 남색 모자·흰 옆머리·둥근 안경·체크 셔츠, 사장님의 짧은 반백 머리·흰 셔츠·파란 앞치마와 열쇠 목걸이, 우디의 승인된 얼굴·복장·체형과 목수의 특징이다. 피부색, 체형, 나이에 맞는 자세는 인물별로 정한다.

## 복사해서 쓰는 생성 프롬프트

> Tiny Forest의 [인물명]을 [필드 정면 대기 / 대화 기본 표정]으로 그린다. 첫 번째 참조인 마을 시안에서 픽셀 덩어리 크기, 윤곽과 좌상단 빛을 따른다. 두 번째 참조에서 [얼굴 특징], [대표색과 의상], [체형과 자세]를 유지한다. 피부와 천은 따뜻한 중간색과 넓은 명암 덩어리로 표현한다. [필드에서는 양발 끝까지 보이게 / 대화에서는 기존 창과 같은 눈높이와 구도]. 단일 인물, 투명 배경, 선명한 픽셀 경계. 미세 격자무늬, 흐림, 안티앨리어싱, 사실적인 피부 질감은 제외한다.

새 인물은 역할·얼굴 특징·의상 색·자세를 채운다. 기존 인물의 걷기나 새 표정은 **승인된 그 인물의 정면 원화**를 두 번째 참조로 사용한다.

## 검수와 시트 연결

1. 양발을 같은 선에 놓고 논리 배율 1배로 비교한다. 필드에서 서 있는 키는 주인공 약 37px, 상점 주인 40px다. 이장님의 표시 크기는 장면 배율과 공통 필드 보정 배율을 적용해 비교한다. 원본 PNG의 투명 여백은 키에서 제외한다. 확대 비교는 최근접 정수 배율로 한다.
2. 대화창에서는 중립 표정을 먼저 비교한다. 이장님과 사장님의 얼굴, 셔츠 명암, 투명 여백이 같은 패널에서 어떻게 읽히는지 본다.
3. 정면 승인 후 방향별 걷기와 표정을 생성한다. 기존 인물은 [런타임 규격](../../ASSET_SPEC.md)의 셀·발 기준점과 표정 순서를 따른다. 걷기 전후 모자 높이와 발 위치, 대기와 대화 사이 머리색·옷깃을 확인한다. 사용자 승인과 원화 출처는 [에셋 계약](../../asset_contract.json)에 기록한다.

## 이장님 정면 적용 기록

[현재 세 인물 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/proposed_field_lineup.png) · [승인된 19×42px 정면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_simple.png) · [필드 화면](../../previews/headman_simple_field.png) · [이장님 댁 화면](../../previews/headman_simple_room.png)

2026-12-10 [정면 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_simple_comparison.png)의 오른쪽 시안을 필드와 자택의 대기 자세에 적용했다. 논리 원본은 19×42px이며, 게임용 PNG는 기존 발 기준점 (24,105)에 맞춘 48×105px다. 네 방향 보행과 대화 초상화는 [이전 정면 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_proposal.png)을 참조해 제작했다.

### 정면 개선 후보

[기존 정면과 개선 후보 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v2_comparison.png)에서 왼쪽은 현재 적용된 원화, 오른쪽은 개선 후보다. 새 후보는 안경·눈·흰 수염이 작은 표시 크기에서도 구분되도록 다시 생성하고 19×42px로 최근접 축소했다. 아직 게임 적용 전이며, 정면의 색감과 픽셀 밀도 검토를 기다린다. 원본은 [ImageGen 생성 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v2_source.png), 축소 시안은 [19×42px PNG](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v2.png)다.

### 정면 포즈 개선 후보

[기존 정면·새 포즈·옆 걷기 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v3_comparison.png)는 왼쪽부터 현재 정면, 팔과 어깨를 자연스럽게 다듬은 48×105px 후보, 기존 옆 걷기다. 정면의 경직된 팔 자세와 좁은 몸통을 부드럽게 바꾸고, 얼굴·안경·크림색 체크 셔츠를 유지했다. 새 후보는 아직 게임에 적용하지 않았다. [생성 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v3_source.png), [48×105px 후보](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_front_v3.png), [정렬 스크립트](prepare_headman_front_v3.gd)를 함께 보관한다.

### 이장님 방향별 대기와 걷기 적용

2026-12-13 [방향 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_turnaround_comparison.png)의 아래 행을 승인받았다. [방향별 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_turnaround_source.png)와 [걷기 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/headman_walk_v2_source.png)는 내장 이미지 생성 도구로 제작했다. 현재 정면과 승인 방향 원화를 참조해 남색 모자, 둥근 안경, 크림색 체크 셔츠, 올리브 바지의 모양과 색을 맞추고 같은 눈높이에서 대기와 걷기 자세를 그리도록 요청했다. [정리 스크립트](prepare_headman_directions.gd)는 투명 여백을 자르고 최근접으로 축소해 대기와 걷기 시트를 기존 발선에 정렬한다.
