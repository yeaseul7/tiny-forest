# Tiny Forest 봄날의 첫 밭

Steam 상점 검토용 시안이다. 텐트와 회관 사이에 작은 밭을 가꾸는 첫봄을 그렸다. 게임 시작 화면과 라이브러리 히어로는 변경하지 않았다.

| 용도 | 완성본 | 원본 | 로고 좌상단 | 로고 크기 |
| --- | --- | --- | --- | --- |
| 헤더 캡슐 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/tiny-forest-header-920x430.png) | [1833×858](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/header-source.png) | (226, 39) | 382×77 |
| 메인 캡슐 | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/tiny-forest-main-1232x706.png) | [1657×949](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/main-source.png) | (291, 54) | 646×131 |
| 작은 캡슐 | [462×174](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/tiny-forest-small-462x174.png) | [2042×770](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/small-source.png) | (13, 34) | 326×66 |

[Steamworks 상점 이미지 규격](https://partner.steamgames.com/doc/store/assets/standard)에 따라 세 비율로 별도 제작했다. 작은 캡슐의 제목은 184×69와 120×45로도 점검했다. [라이브러리 히어로](https://partner.steamgames.com/doc/store/assets)는 3840×1240의 별도 이미지다.

## 제작과 배치

내장 ImageGen으로 배경 세 장과 로고를 분리 제작했다. [투명 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/tiny-forest-logo.png)는 [생성 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/logo-source.png)의 알파를 128 기준으로 정리하고 (77, 151)부터 2019×409 영역을 잘랐다. Godot 4.7.2에서 배경과 투명 로고를 각각 최근접 방식으로 위 표의 크기에 맞춘 뒤 배치했다. 각 배경은 전 영역을 사용했다. 완성본은 투명도 없는 RGB PNG다.

## 참조 자료

- 사용자가 첨부한 920×430 봄 배너와 [기존 한 줄 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/single-line/tiny-forest-logo.png)
- [주인공 얼굴](../../../../portraits/farmer_thought.png)과 [필드 동작](../../../../player/c_farmer/movement.png)
- [마을회관](../../../../structures/village_hall/house.png), [텐트](../../../../structures/starter_tent/exterior.png), [이장님](../../../../npcs/village_headman.png)

## 생성 프롬프트 요약

### 로고

한 줄 영문 Tiny Forest를 아이보리색 굵은 픽셀 글씨로 쓴다. T와 F의 가로획 양끝은 한옥 처마처럼 들어 올리고 y의 꼬리는 오솔길처럼 짧게 굽힌다. i의 점은 두 잎 새싹으로, 마지막 t 끝은 작은 분홍 꽃으로 장식한다. 꿀빛 윗면과 올리브색 아랫면, 짙은 솔잎색 외곽선으로 글자 형태를 단순하게 유지한다. 배경은 투명하게 하고 별도 문구나 명패를 두지 않는다.

### 헤더

첨부한 원안의 봄 색감과 좌우 나무를 유지한다. 중앙 상단은 로고를 놓을 하늘로 비운다. 주인공은 갈색 땋은 머리, 크림 셔츠와 올리브색 멜빵바지 차림으로 왼쪽 앞을 향한다. 두 눈과 웃는 표정이 잘 보이게 하고 청록색 물뿌리개로 어린 작물에 물을 준다. 왼쪽 텐트에서 오른쪽 기와 회관으로 흙길이 이어진다. 항아리와 낮은 돌담, 평상을 둔다. 봄동과 파, 꽃과 열매가 섞인 딸기밭, 작은 울타리에 앉은 참새를 담는다. 나뭇잎 사이로 햇빛이 드는 맑은 아침이다. 회관 앞에서 손을 흔드는 이장님은 추가 편집으로 남색 모자, 흰 옆머리, 둥근 안경, 수염 없는 얼굴과 크림 체크 셔츠를 맞춘다.

### 메인

헤더의 같은 장면을 1232×706으로 다시 구성한다. 상단에는 산 능선과 벚꽃 가지 사이 하늘을 충분히 둔다. 아래에는 밭, 텐트와 황토길, 회관 순으로 깊이를 주고 원경의 이장님과 전경의 주인공이 서로 겹치지 않게 한다. 작물 사이에는 젖은 흙이 보이게 하고 어린 모종과 수확할 작물의 크기를 다르게 한다.

### 작은 캡슐

메인을 참조하되 오른쪽에 웃는 주인공을 허리까지 크게 보여 주고 왼쪽 하늘을 제목 자리로 넓게 남긴다. 텐트와 기와 회관을 아래쪽 풀밭에 놓고 인물 앞에 딸기와 물뿌리개를 둔다. 작은 크기에서도 바로 읽히도록 새와 울타리, 이장님은 생략한다.
