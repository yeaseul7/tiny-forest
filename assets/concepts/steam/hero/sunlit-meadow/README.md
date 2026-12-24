# Tiny Forest 아침 햇살과 픽셀 제목

[이전 시안](../open-meadow/README.md)의 양쪽 작은 나무를 뺀 구도, 아이보리와 연두색의 두 줄 및 한 줄 제목, 두 잎 새싹을 유지했다. 상점용 시안이며 게임 실행 화면에는 적용하지 않았다.

| 제목 | 가로 배너 | 메인 이미지 | 원본 | 투명 로고 |
| --- | --- | --- | --- | --- |
| A안 글씨체 한 줄 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/single-line/tiny-forest-920x430.png) | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/single-line/tiny-forest-1232x706.png) | [1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/single-line/tiny-forest-hero.png) | [1084×208](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/single-line/tiny-forest-logo.png) |
| A안 둥근 두 줄 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/round/tiny-forest-920x430.png) | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/round/tiny-forest-1232x706.png) | [1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/round/tiny-forest-hero.png) | [616×352](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/round/tiny-forest-logo.png) |
| B안 한 줄 대문자 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tall/tiny-forest-920x430.png) | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tall/tiny-forest-1232x706.png) | [1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tall/tiny-forest-hero.png) | [860×184](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tall/tiny-forest-logo.png) |

## 햇빛과 수확 표시

[이전 풍경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tiny-forest-landscape.png)을 Godot 4.7.2에서 불러와 [날씨 씬](../../../../../features/world/weather_view.tscn)과 [상추와 딸기의 수확 표시](../../../../effects/ripe_glint_frames.tres)를 적용했다. [제목 없는 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tiny-forest-landscape.png)은 두 안에 공통으로 쓴다.

그림자와 같은 맑은 날 오전 9시로 설정했다. 배너에서 벚꽃 사이의 햇살이 텐트까지 닿도록 [빛줄기 효과](../../../../../features/world/light_shafts.gdshader)를 높이 120%로 두 겹 겹쳤다. 표시 영역의 왼쪽 위는 (−95, 52), 폭은 510이다. 빛 입자의 순간 위치는 캡처 시각에 따라 달라진다.

## 제목

내장 ImageGen에 각 안의 이전 투명 로고와 가로 배너를 차례로 입력했다. 도트가 선명하게 보이도록 A안은 154×88, B안은 215×46으로 맞췄다. B안은 원화의 글자 사이를 한 도트씩 띄웠다. 알파를 정리하고 최근접 보간으로 가로 배너에는 2배, 투명 로고에는 4배로 확대했다.

가로 배너는 배경의 (0, 48)부터 1655×774를 잘라 축소한 다음 제목을 올렸다. 메인 이미지는 전체 배경을 축소한 다음 제목을 배치했다. 각 해상도별 제목 위치와 크기는 [에셋 목록](../../../../asset_contract.json)에 기록했다.

## A안 글씨체 한 줄

내장 ImageGen으로 [A안 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/round/tiny-forest-logo.png)와 [B안 배너](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/sunlit-meadow/tall/tiny-forest-920x430.png)를 참고해 배치를 살폈다. 최종 투명 로고는 A안에서 새싹을 포함한 Tiny를 왼쪽으로 84px, Forest를 오른쪽으로 468px, 위로 148px 옮겨 조합했다. 두 단어 사이의 여백은 36px이다. 원본의 불투명 픽셀 122,336개가 모두 일치하며, 배너의 제목 영역 밖은 B안과 동일하다.

### 배치 참고용 프롬프트

```text
첫 번째 PNG의 게임 제목을 한 줄로 재배치한 투명 로고를 만들어 줘. 첫 번째 이미지의 글자는 이미 완성된 픽셀 원화다. 위에 있는 "Tiny"를 새싹까지 통째로 왼쪽으로 옮기고 아래 "Forest"를 오른쪽으로 옮겨 같은 발선에 맞춘다. 두 단어 사이를 한 획 너비만큼 띄워 정확히 "Tiny Forest" 가로 한 줄로 만든다. 두 번째 배너는 단지 '한 줄'의 배치와 간격을 보기 위한 참고 이미지다. 모든 글자 모양과 색상은 오직 첫 번째 원본을 사용한다.

왼쪽은 Tiny, 오른쪽은 Forest. 원래대로 T와 F만 대문자이고 i n y o r e s t는 소문자다. 특히 소문자 i 위 연녹색 두 잎 새싹의 모습, 크기, 흰 하이라이트와 모양을 원본 그대로 유지하고 i에서 떼지 않는다. 원본의 둥글고 두꺼운 픽셀 활자와 계단식 윤곽선, 크림색 앞면에 비치는 버터빛 광택, 아래쪽 연두색 명암, 어두운 솔잎색 외곽선과 y와 F 모서리의 작은 반짝임 전부 원래대로. 픽셀을 보존하는 레이아웃 작업이다. 새로운 장식, 효과, 기호, 테두리, 배경, 추가 그림이나 문구를 만들지 말 것. 글자와 새싹이 잘리지 않도록 양옆 여백을 둔다. 투명 배경의 가로로 긴 로고 한 장만 출력한다.
```

## A안 편집 프롬프트

```text
첫째 이미지인 내 게임의 투명 로고를 정교한 픽셀 아트 게임 타이틀로 편집한다. 두 번째 이미지는 이 타이틀이 놓이는 게임 배경과 픽셀 질감 참고용이다. 결과물은 배경이 완전히 투명한 PNG 로고 한 개만. 풍경을 넣지 않는다.

원래와 똑같이 위에는 'Tiny', 아래에는 'Forest' 두 줄. 대문자 T와 F, 나머지 소문자, 양쪽 단어 중앙 정렬. i 위에 이미 있는 초록 두 잎 새싹 하나를 그대로 살린다. 한 줄과 두 줄 사이의 글자들이 닿지 않게 하고 첫 줄 너비는 아랫줄의 70퍼센트. 모서리를 도트로 둥글린 굵고 편안한 레트로 픽셀 활자체의 골격을 유지하고 각 글자의 생김새를 더 정돈한다. y의 짧은 꼬리, r의 어깨, e와 o의 구멍이 작아도 잘 읽히게. 필기체나 기울임은 금지한다.

수정의 핵심은 단순하고 단조로운 큰 색면의 로고에, 16비트 슈퍼패미컴 시대의 게임 타이틀처럼 규칙적인 네모 픽셀 광택과 층진 얕은 테두리를 손으로 한 칸씩 정성껏 그려 넣는 것이다. 로고 전체가 가상 해상도 가로 128픽셀 세로 72픽셀 정도의 선명한 저해상도 도트 아트로 보이게 한다. 1도트 단위의 균일한 계단이 확실히 눈에 보이도록, 끊긴 픽셀이나 지저분한 자잘한 점은 없게. 원본의 크림 아이보리 앞면, 연둣빛 아랫면, 짙은 숲 녹색 윤곽은 유지한다. 각 글자의 왼쪽 위 가장자리가 아침 햇살을 받아 우윳빛 흰색 1도트의 짧은 ㄱ자 반사광이 반짝인다. 밝은 아이보리와 부드러운 버터 옐로우 두 색을 계단식으로 나눠서 맑은 햇빛이 글자의 윗부분을 따뜻하게 스친 듯한 매력을 준다. 하단은 연한 꿀색 1픽셀과 연두색에서 중간 잎초록색으로 2~3칸 또렷하게 꺾이는 짧은 돌출부. 두꺼운 진한 솔잎색 외곽선으로 선명하게 마무리. 입체감은 단정하고 적당히, 따뜻하고 사랑스러운 힐링 농장 게임의 느낌으로. 몇몇 획의 모퉁이에 맑은 빛이 닿은 듯한 조그만 4갈래 네모 도트 하이라이트를 외곽선에 살짝 걸치도록 2개까지만 넣어도 된다.

크림색 앞면이 대부분으로 보이게, 금속과 금색 덩어리 느낌은 피한다. 그라데이션, 부드러운 에어브러시, 네온, 발광 번짐, 블러, 베벨 필터, 사진, 3D 효과 금지. 단순하고 선명한 7~9가지 색의 계단식 픽셀 면을 사용한다. 첫 이미지 외에 새로운 잎이나 추가 장식, 기호, 별도 그림, 배경, 표지판, 꽃, 리본은 일절 넣지 않는다. 모든 글자 사이와 글자 구멍, 주변은 투명. 가로형 캔버스 안에 하나의 완성된 로고만 위치, 사방에 투명 여백 5%를 두고 가장자리 잘림이 없어야 한다.
```

## B안 편집 프롬프트

```text
첫 번째 이미지는 편집 대상인 투명 게임 타이틀 로고다. 두 번째는 원래 게임 배너와 배경색의 참고 자료이다. 완성된 투명 로고 한 개만 따로 출력한다.

같은 'TINY FOREST' 한 줄을 훨씬 더 완성도 높은 클래식 16비트 픽셀 게임의 타이틀 아트로 편집한다. 반드시 가로 한 줄에 T I N Y (한 칸 띄우고) F O R E S T 대문자 10개. 2줄 배치 금지. 기존에 I 위에 돋아 있는 연녹색 두 잎 새싹 한 포기를 정확히 유지하고 위치도 동일하다. 간결하고 힘 있는 곧은 대문자 픽셀 고딕, 키가 크고 적당히 두꺼운 획, 작은 상점 썸네일로 줄여도 시원하게 보이는 큰 속공간. 군더더기 없는 90년대 일본 도트 게임의 수작업 느낌. 장식적인 글자, 서부극 세리프, 필기체 금지. 직선과 계단으로 이뤄진 정교한 글자 획을 가져야 한다.

기존 글자의 외곽선과 받침의 도트 단위를 좀 더 명확히 느낄 수 있도록 한다. 진짜 낮은 해상도에서 사각 픽셀로 찍어 놓은, 가상 해상도 166×38 정도의 날카롭고 고른 도트. 1도트 간격으로 각지게 꺾이는 모서리. 선명하고 깨끗한 팔레트. 기존의 우유빛 아이보리 앞면과 연두색 그늘, 솔잎처럼 어두운 진녹색 외곽선을 유지하며 왼쪽 위에서 비추는 맑은 아침 햇살을 더해라. 우유빛 크림색 넓은 글자 앞면의 왼쪽 상단 모서리에 따뜻한 흰색 1픽셀 ㄱ자 하이라이트. 글자 몸통 중간을 비스듬하게 스치는 한 줄의 반사광을 두세 곳에 담백한 도트 계단으로 표현한다. 앞면 하단 1/4은 따뜻한 옅은 버터색, 그 밑으로 1단의 밝은 라임빛 연두, 이어서 1단의 풀색을 계단식으로 넣어 살짝 도톰해 보이는 플랫 픽셀 레터링. 앞면은 절대적인 크림색이다. 중간 굵기의 균일한 진녹색 외곽선과 맨 아래쪽 짙은 솔잎색 1픽셀 턱. I 위 새싹에도 작은 빛 하나. 한두 군데 글자 모퉁이에만 햇빛이 반사된 듯한 흰 네 갈래의 작은 픽셀 반짝임을 넣어도 좋다. 전체는 과하지 않게, 단순하고 잘 읽히고 또렷해야 한다.

추가 오브젝트, 배경, 간판, 잎 추가, 리본이나 박스, 태양 그림, 장식은 금지. 블러, 광원 번짐, 3D 렌더링, 금속광, 사진 필터, 안티앨리어싱, 그라데이션, 지저분한 디더링 금지. 오직 단단한 픽셀 색면과 하이라이트. 알파가 완전히 투명한 가로로 긴 캔버스, 한 줄 로고를 가운데 최대한 크게 놓고 양옆에 3% 여백, 어떤 모서리도 잘리지 않게 한다.
```
