# 주민 평소 동작 에셋 요청서

## 승인용 시안

[발선 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/comparison.png)의 열은 기존 정면, 대기 첫 자세, 행동 첫 자세 순이다. 세 행은 이장님, 상점 주인, 우디 순이며 우디의 행동 칸에는 실내 대패질이 보인다. [세 주민 동작 미리보기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/animation_preview.gif)는 각자의 지정 속도로 대기 한 주기와 행동 한 번을 보여준다. 두 비교 이미지는 필드 논리 배율에서 최근접 3배로 확대했다.

| 주민 | 대기 시트 · 게임 배율 GIF | 행동 시트 · 게임 배율 GIF |
|---|---|---|
| 이장님 | [숨쉬기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/headman_idle.png) · [반복](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/headman_idle.gif) | [끄덕이기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/headman_nod.png) · [1회](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/headman_nod.gif) |
| 상점 주인 | [손 모으고 흔들기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/shopkeeper_idle.png) · [반복](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/shopkeeper_idle.gif) | [앞치마 털기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/shopkeeper_dust.png) · [1회](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/shopkeeper_dust.gif) |
| 우디 | [나무토막 살피기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/woody_idle.png) · [반복](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/npc-idle/woody_idle.gif) | [실내 대패질](../../npcs/woody_plane.png) · [마당 장작 패기](../../npcs/woody_split.png) |

이 폴더의 생성 원본은 각각 2172×724px이며 칸 여백이 일정하지 않다. [변환 스크립트](prepare.py)는 상점 주인과 우디의 각 포즈에서 두 신발 중심으로 움직이는 부분을 정렬하고 최근접으로 축소한다. 이장님의 두 시트는 기존 정면의 셔츠와 머리를 원래 크기에서 정수 픽셀만큼 이동한다. 끄덕임에서 머리는 0·1·2·0px 내려간다. 세 주민 모두 기존 정면의 얼굴·팔레트·발을 재사용하며, 이장님과 상점 주인은 행동을 마치면 대기의 첫 자세로 돌아온다. 우디의 작업 시트는 [목공 동작 제작 스크립트](../woody/work/prepare.py)에서 따로 만든다. 프로젝트 루트에서 `.venv/bin/python assets/concepts/npc-idle/prepare.py`로 시트와 미리보기를 재현할 수 있다.

이장님·상점 주인·우디의 필드 **정면 대기 동작**과 **가끔 하는 행동**을 외부 이미지 생성 도구(GPT)로 제작하기 위한 요청서다. 설계 근거는 [게임 설계의 주민 평소 모습](../../../docs/game_design.md#주민의-평소-모습과-움직임)이고, 화풍은 [인물 제작 기준](../character-style/README.md)을 따른다.

## 받을 파일 목록

| 파일 | 주민 | 동작 | 프레임 | 재생 | 칸 크기(px) | 발 기준점 |
|---|---|---|---|---|---|---|
| `headman_idle.png` | 이장님 | 뒷짐 지고 숨쉬기 | 4 | 반복, 프레임당 0.3초 | 48×105 | (24,105) |
| `headman_nod.png` | 이장님 | 천천히 고개 끄덕이기 | 4 | 1회, 프레임당 0.25초 | 48×105 | (24,105) |
| `shopkeeper_idle.png` | 상점 주인 | 손 모으고 몸 가볍게 흔들기 | 4 | 반복, 프레임당 0.25초 | 48×72 | (24,68) |
| `shopkeeper_dust.png` | 상점 주인 | 먼지떨이로 앞치마 털기 | 6 | 1회, 프레임당 0.15초 | 48×72 | (24,68) |
| `woody_idle.png` | 우디 | 나무토막 쥐고 살펴보기 | 4 | 반복, 프레임당 0.3초 | 48×88 | (24,84) |
| `woody_plane.png` | 우디 | 작업대에서 대패 밀기 | 4 | 6fps | 128×116 | (64,112) |
| `woody_split.png` | 우디 | 도끼로 장작 패기 | 6 | 7fps | 128×116 | (64,112) |

- 정면 대기와 제스처 시트는 **정면 한 방향**, 프레임을 **왼쪽에서 오른쪽으로 한 줄**로 놓는다. 예를 들어 `headman_idle.png`는 192×105px, `shopkeeper_dust.png`는 288×72px다.
- 정면 시트의 칸 크기와 발 기준점은 게임에 쓰는 정면 대기 PNG와 같다. 모든 프레임에서 두 발의 위치와 발선이 움직이지 않아야 한다.
- 정면 시트의 0번 프레임은 현재 대기 원화와 거의 같아야 한다. 대기 → 행동 → 대기로 바뀔 때 튀지 않게 마지막 프레임도 0번 자세로 돌아온다.
- 이 폴더에는 생성 원본(`*_source.png`)과 위 규격의 시안을 함께 둔다. 기존 원화와 나란히 놓은 비교판으로 승인받은 뒤 `assets/npcs/`로 옮기고 SpriteFrames에 연결한다. 출처와 승인 내역은 [에셋 계약](../../asset_contract.json)에 기록한다.

## 생성 원본 받는 방법

GPT가 정확한 픽셀 크기로 그리기 어려우면 **칸 크기의 정수배**(예: 8배)로 받는다. 이때 프레임 칸이 균등하게 나뉘고, 한 논리 픽셀이 같은 크기의 정사각형 블록이어야 한다. 받은 원본은 이 폴더에 둘 변환 스크립트(원본을 받은 뒤 작성)로 최근접 축소한다. 자동 축소 결과를 승인 없이 게임에 넣지 않는다.

## 공통 조건 (모든 프롬프트에 포함)

- 투명 배경, 단일 인물, 바닥 그림자 없음
- 좌상단 광원, 따뜻한 어두운 외곽선, 큰 명암 덩어리
- 선명한 픽셀 경계. 반투명, 안티앨리어싱, 흐림, 미세 격자무늬, 사실적인 피부 질감은 제외한다.
- 프레임 사이에 얼굴, 옷 색, 몸 크기, 발 위치를 바꾸지 않고 움직이는 부위만 바꾼다.
- 움직임은 작게 한다. 숨쉬기와 흔들기는 1~2 논리 픽셀이다.

## 첨부할 참조 이미지

| 순서 | 공통 | 이장님 | 상점 주인 | 우디 |
|---|---|---|---|---|
| 1 | [승인된 화풍 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/farm-shop/shopkeeper_farmer_style_comparison.png) (아래쪽 전신) | | | |
| 2 | | [정면 대기](../../npcs/village_headman.png) | [정면 대기](../../npcs/shopkeeper.png) | [정면 대기](../../npcs/woody.png) |
| 3 | [세 인물 발선 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/proposed_field_lineup.png) | [걷기 시트](../../npcs/village_headman_walk.png) | [걷기 시트](../../npcs/shopkeeper_walk.png) | [걷기 시트](../../npcs/woody_walk.png) |

## 복사해서 쓰는 프롬프트

### 이장님 · 대기 (`headman_idle.png`)

> Tiny Forest의 이장님 필드 정면 대기 애니메이션 4프레임을 가로 한 줄로 그린다. 첫 번째 참조의 아래쪽 전신 화풍과 좌상단 빛을 따르고, 두 번째 참조의 남색 모자, 흰 옆머리, 둥근 안경, 체크 셔츠, 체형을 그대로 유지한다. 느긋하고 정 많은 노인이 뒷짐을 지고 천천히 숨을 쉰다. 1·2번 프레임에서 어깨와 모자가 1픽셀 올라가고 3·4번에서 내려온다. 발은 모든 프레임에서 같은 자리다. 각 칸 48×105px(또는 그 정수배), 투명 배경, 선명한 픽셀 경계, 안티앨리어싱 없음.

### 이장님 · 끄덕임 (`headman_nod.png`)

> 같은 이장님이 마을을 바라보며 흐뭇하게 고개를 천천히 한 번 끄덕이는 4프레임. 0번은 대기 자세, 1번에서 고개를 살짝 숙이고 눈을 가늘게 뜨고, 2번에서 가장 숙이며, 3번에서 원래대로 돌아온다. 몸통과 발은 움직이지 않는다. 그 외 조건은 대기와 같다.

### 상점 주인 · 대기 (`shopkeeper_idle.png`)

> Tiny Forest의 상점 주인 필드 정면 대기 애니메이션 4프레임을 가로 한 줄로 그린다. 첫 번째 참조의 화풍을 따르고, 두 번째 참조의 고동색 묶은 머리, 분홍 셔츠, 앞치마, 체형을 유지한다. 밝고 붙임성 좋은 가게 주인이 앞치마 앞에서 두 손을 모으고 손님을 기다리며 몸을 좌우로 1픽셀씩 가볍게 흔든다. 묶은 머리 끝이 반 박자 늦게 따라온다. 발은 고정한다. 각 칸 48×72px(또는 그 정수배), 투명 배경, 선명한 픽셀 경계, 안티앨리어싱 없음.

### 상점 주인 · 먼지 털기 (`shopkeeper_dust.png`)

> 같은 상점 주인이 짧은 깃털 먼지떨이를 꺼내 앞치마를 탁탁 터는 6프레임. 0번은 대기 자세, 1번에서 먼지떨이를 든 오른손이 올라오고, 2~4번에서 앞치마 앞을 두 번 털며, 5번에서 손을 내리고 웃는다. 먼지 입자는 불투명한 작은 점 2~3개로만 표현한다. 발은 고정한다. 그 외 조건은 대기와 같다.

### 우디 · 대기 (`woody_idle.png`)

> Tiny Forest의 젊은 목수 우디의 필드 정면 대기 애니메이션 4프레임을 가로 한 줄로 그린다. 첫 번째 참조의 화풍을 따르고, 두 번째 참조의 얼굴, 머리, 작업복 색, 체형을 그대로 유지한다. 털털하고 손재주 좋은 청년이 작은 나무토막을 양손으로 들고 이리저리 돌려 보며 살핀다. 나무토막은 통나무 아이템과 같은 따뜻한 갈색 나뭇결이다. 고개가 1픽셀 기울었다 돌아온다. 발은 고정한다. 각 칸 48×88px(또는 그 정수배), 투명 배경, 선명한 픽셀 경계, 안티앨리어싱 없음.

## 검수 순서

1. 각 시트의 0번 프레임을 기존 정면 대기 PNG와 같은 발선에 놓고 얼굴, 색, 키가 같은지 확인한다.
2. 모든 프레임에서 발 픽셀이 움직이지 않는지 확인한다.
3. 반투명 픽셀이나 중간색 테두리가 없는지 확인한다.
4. 게임 배율에서 GIF 미리보기로 움직임 크기와 속도를 확인한다.
5. 기존 원화와 나란히 놓은 비교판으로 사용자 승인을 받는다.
