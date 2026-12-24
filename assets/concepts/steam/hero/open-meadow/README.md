# Tiny Forest 상점 배너 제목 비교

[기존 봄날 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/tiny-forest-920x430.png)에서 텐트 왼쪽의 작은 벚나무와 농부 오른쪽의 작은 초록 나무를 걷어냈다. 두 안 모두 [같은 풍경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tiny-forest-landscape.png)을 쓴다. 큰 나무와 들꽃, 캐릭터, 농장 소품의 위치는 유지했다.

| 제목 | 가로 배너 | 메인 이미지 | 원본 | 투명 로고 |
| --- | --- | --- | --- | --- |
| A안 둥근 두 줄 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/round/tiny-forest-920x430.png) | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/round/tiny-forest-1232x706.png) | [1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/round/tiny-forest-hero.png) | [580×325](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/round/tiny-forest-logo.png) |
| B안 한 줄 대문자 | [920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tall/tiny-forest-920x430.png) | [1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tall/tiny-forest-1232x706.png) | [1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tall/tiny-forest-hero.png) | [1024×230](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/tall/tiny-forest-logo.png) |

## 제작 과정

- [기존 배치 목록](../field-assets/layers.json)에서 0부터 세어 2~5번인 두 나무와 바닥 그림자를 제외했다. [기존 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/clearing.png)에 Godot 4.7.2의 [오전 9시 햇빛](../../../../../features/world/weather_view.gd)과 [그림자 셰이더](../../../../../features/world/sun_shadow.gdshader)를 적용해 [나무 두 그루의 그림자를 뺀 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/open-meadow/morning-ground.png)을 만들었다. 제목을 제외한 57개 레이어를 원래 순서와 크기로 올렸다.
- 내장 ImageGen으로 각각의 글자를 편집했다. A안은 [기존 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/forest-farm/tiny-forest-logo.png)와 나무를 뺀 기존 제목 배너를, B안은 나무를 뺀 기존 제목 배너를 참고했다. 두 시안의 새싹은 이전 로고에서 잘라 다시 배치했다.
- A안은 원본 좌표 (538, 87)에 580×325로, B안은 (473, 154)에 732×164로 놓았다. 가로 배너는 (0, 48)에서 1655×774를 잘라 축소했다. 메인 이미지는 원본 전체를 축소했다. 게임 실행용 리소스는 변경하지 않았다.

## A안 편집 프롬프트

```text
Tiny Forest 픽셀아트 농장 게임의 실제 상점용 제목 로고를 편집해 줘. 첫 이미지가 원래 투명 로고이고 둘째는 얹힐 자리와 주위 풍경, 정서 참고용 배너다. 출력은 배경이 완전히 투명한 제목 PNG 한 장만. 풍경은 포함하지 마.

바꿀 것은 제목의 글자체 한 가지다. 원래의 서부극 같은 굵은 대문자 슬랩 세리프에서 확실히 벗어나, 동글동글한 소문자가 중심인 단정한 16비트 픽셀 고딕으로 새롭게 디자인. 글자 끝에 돌출된 세리프나 받침은 전혀 없다. 첫 줄에는 정확히 "Tiny" (대문자 T, 소문자 i n y), 둘째 줄에는 정확히 "Forest" (대문자 F, 소문자 o r e s t). 각 글자 획이 연결되지 않는 똑바른 정체. 필기체, 캘리그래피, 흘림, 이탤릭, 붓자국, 기울기 절대 금지. 소문자의 높이가 충분히 크고 두툼하면서 앞 로고에 비해 살짝 가볍고 통통하게. 둥근 정사각형에 가까운 o, 시원하게 열린 e, 짧고 귀엽게 살짝 구부러진 y의 꼬리, T와 F 끝같은 부분은 네모난 픽셀 계단이 두세 번 꺾이는 둥근 끝맺음. 속공간이 시원하고 간격이 고르게 보이게. 아늑하고 소박한 봄날 농사게임에 어울리도록, 원래보다 조금더 포근하고 센스 있는 로고. 작은 상점 썸네일에서도 선명한 레터링 자체가 주인공이 되게.

짧은 윗줄 Tiny가 아랫줄 Forest의 폭 약 70%가 되게 가운데 정렬. 두 줄 사이 간격은 좁고 균형 있게. 모든 글자 수평을 유지. 소문자 i의 점 자리 위에는 원본의 좌우 두 잎짜리 초록 새싹을 원래와 똑같은 단순한 픽셀 형태로 한 포기만 얹고 i의 점은 빼 줘. 글자와 새싹 사이를 1도트 정도로 아주 살짝 띄워줘. 새싹 외에는 일체의 장식이나 별도 그림이 없어야 해.

첫 이미지 색과 단순한 명암 규칙을 지킨다. 크림 아이보리색(#fff3ce) 단색 앞면과 글자 맨 아래 연두색(#90cd70) 한두 픽셀 턱, 고르게 두른 짙은 솔잎색(#0a301f) 외곽선만. 전체 이미지에서 한 픽셀 단위가 같은, 선명한 정사각형 계단식 도트, 균일한 굵기의 외곽선, 매트한 색면. 서너 색으로 깔끔하게, 번쩍이는 광택, 빛, 입체적인 3D 질감, 어두운 그라데이션, 질감 무늬, 반사광, 흐릿한 바깥 그림자, 잎 추가, 꽃, 장식, 간판, 라벨, 주변 사물 일체 금지. 글자 안 구멍과 전체 배경은 완전한 투명 알파. 로고 전체가 한 장에 크게 들어가고 어느 부분도 잘리지 않도록 사방에 5% 여백을 둔다. 가로형 캔버스.
```

## B안 편집 프롬프트

```text
첨부한 농장 게임 배너를 위한 대체 제목 원화. 첫 번째 그림은 제목 위치와 주변 풍경, 팔레트 참고용이다. 그림의 제목 부분만 새로운 서체의 투명 PNG로 따로 출력해 줘. 투명 배경 캔버스는 최대한 넓고 낮은 가로 약 3:1, 한 줄짜리 로고 하나만 크게 가운데 위치해야 한다. 그림 전체, 하늘, 풍경, 배경색은 절대 출력하지 않는다.

정확히 "TINY FOREST" 대문자 10글자와 두 단어 사이 보통 띄어쓰기 한 번. 반드시 가로로 한 줄. T I N Y (띄고) F O R E S T. 두 줄 금지. 나중에 이전 새싹을 직접 붙일 것이므로 이번에는 새싹, 잎, 장식, 부가 그림을 하나도 그리지 않는다.

이 게임을 위해 차분하면서도 개성있는 레트로 16비트 픽셀아트 디스플레이 서체를 새로 디자인한다. 기존 글자와 확연하게 다른, 세리프 없는 살짝 길쭉한 중굵기의 활자체 대문자. 90년대 일본 콘솔 전원생활 시뮬레이션 게임 로고의 정취, 숲의 나무줄기처럼 길쭉하고 담백하게. 굵기는 각 글자 높이의 약 1/5, 글자 폭은 높이의 약 60퍼센트. T 윗획 끝에는 어떤 갈고리나 장식도 없다. I는 위쪽, 아래쪽 가로 끝이 튀어나오지 않은 단순하고 똑바른 기둥 하나다. 폭이 좁고 키 큰 O 외곽은 계단식으로 둥글린 직사각형, 가운데 넉넉하고 시원한 속공간. E와 F의 가운데 가로획은 짧게. R의 다리는 경쾌하고 선명한 사선. 살짝 개성있게 바깥쪽 코너만 깎아낸 픽셀 모서리. 외곽끼리 닿지 않도록 여유 있는 자간, 단어 간격은 명확하게. 글자의 맨 아래와 위는 가지런한 수평선. 기울기, 곡선 배치, 원근감, 필기체, 판타지 세리프, 흘림, 손글씨, 슬랩 세리프 전부 금지.

색은 원본과 같은 따스한 연한 크림 아이보리(#fff3ce)색 앞면, 글자 아랫단의 연두색(#90cd70) 두 도트, 전체 실루엣을 말끔하게 잡아주는 진한 소나무색(#0a301f) 중간 굵기의 외곽선 두 도트와 그 아래 짧은 한 도트의 진녹색 깊이감. 일정한 정사각 도트로 이루어진 그림. 픽셀아트답게 단단하고 깔끔한 단색 면. 명암 추가, 질감, 목재 무늬, 그림자 번짐, 장식, 광택, 그라데이션, 광원, 빛, 입체 3D 렌더링 절대 없음. 글자 구멍과 배경 완전히 투명하게. 좌우에 4% 안전 여백을 두고 가로로 캔버스를 다 쓰되 로고의 어떤 부분도 잘려나가지 않게.
```
