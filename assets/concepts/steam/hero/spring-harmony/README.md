# Tiny Forest 봄날의 숲속 농장

[이전 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/tiny-forest-920x430.png)의 구도와 [새싹 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/forest-farm/tiny-forest-logo.png), 게임 원화 14종을 유지했다. 잔디의 노란빛을 줄이고 양쪽 나무의 잎과 나무껍질을 게임 원화의 작은 픽셀 묘사에 맞췄다. 그림자는 맑은 날 오전 9시 기준이다. 상점용 시안으로만 보관한다.

- [가로 배너 920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/tiny-forest-920x430.png)는 [원본 1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/tiny-forest-hero.png)의 왼쪽 위 (0, 48)부터 1655×774 영역을 잘라 축소했다.
- [메인 이미지 1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/tiny-forest-1232x706.png)은 원본 전체를 축소했다.
- [제목 없는 풍경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/tiny-forest-landscape.png)은 로고를 올리기 전의 모습이다.

## 배경과 원화 배치

1. 내장 ImageGen에 [기존 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/clearing.png), [공식 마을 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png), [농장 실행 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/runtime-preview/farm-1.00.png)을 순서대로 입력해 [빈 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/clearing.png)을 편집했다.
2. Godot 4.7.2에서 [게임의 태양 위치 계산](../../../../../features/world/weather_view.gd) `sun_at(9.0, 0.0)`과 [그림자 셰이더](../../../../../features/world/sun_shadow.gdshader)를 사용해 [그림자가 있는 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-harmony/morning-ground.png)을 저장했다. 오전 9시, 10시, 11시를 비교해 텐트와 주인공의 그림자가 잔디에서 잘 보이는 9시를 골랐다.
3. 그림자가 있는 배경 위에 [기존 배치 목록](../field-assets/layers.json) 순서대로 원본 영역, 크기, 위치, 불투명도를 유지해 최근접 보간으로 게임 원화와 로고를 배치했다. 물체의 위치를 바꿀 때는 빈 배경에서 그림자도 다시 맞춘다.

## 배경 편집에 사용한 프롬프트

```text
첫 번째 이미지의 빈 농장 배경만 편집한다. 이 위에 게임의 개별 스프라이트를 그대로 올릴 예정이므로 첫 번째 이미지에 있는 지형의 위치와 형태는 픽셀 단위로 고정하고, 그림을 그린 방식과 색만 **두 번째에 제공한 우리 게임의 공식 마을 픽셀아트 원화**와 아주 가깝게 통일한다. 세 번째 실제 게임 화면은 잔디의 덩어리, 땅과 길의 색 참고용이다. 2, 3번에 있는 캐릭터, 건물, 물체와 UI를 1번 그림에 가져오지 않는다. 완성본은 정확히 1번과 같은 비어 있는 풍경 한 장이어야 한다.

전체 1655×950 가로 비율 약 1.742:1. 구도, 시점과 중앙 위의 열린 여백, 카메라 거리, 좌우 나무 프레임, 중앙 하단의 빈 맨흙 밭 한 구획, 그 뒤로 이어지는 오솔길, 오른쪽 오솔길이 끝나는 작은 풀밭의 정확한 위치와 크기를 변경하지 마라. 가장 중요한 위치는 왼쪽 위를 원점으로 아래 중앙 갈색 흙밭. 위 꼭짓점은 (618,587) (1047,587), 아래는 (532,760) (1085,760)으로 그대로 둔다. 화단처럼 튀어나오지 않고 평평하고 따뜻한 흙. 밭에 식물이나 울타리가 전혀 없는 상태. 오른쪽 길 끝 (1360,406) 자리는 평평한 풀밭을 유지한다.

두 번째 이미지의 고전 16비트 픽셀 아티스트가 한 세트로 그린 봄날의 농장 배경처럼. 같은 아티스트의 정교하고 작은 2~3px 사각 도트로, 드문드문 찍은 밝은 잎 몇 덩어리와 풍부한 중간톤으로 그린다. 투박하게 뭉친 색과 벡터처럼 단순한 실루엣을 없애고, 섬세한 게임 스프라이트와 같은 어두운 밤색, 짙은 녹색의 무게감 있는 가장자리. 손으로 엄선한 작은 색면끼리 맞물리게 하고 공기 원근감이 있는 정갈한 구도. 너무 복잡하지 않은 편안한 농장 생활 게임.

1. 1번의 형광 노랑 잔디를 2번 마을에서 쓰는 햇살 머금은 풀빛과 자연스러운 올리브빛 잔디로 크게 바꾼다. 잔디 중간색은 이끼색 #708036 부근, 그늘은 #42552B, 햇볕 받는 곳은 부드러운 #93A448. 특히 캐릭터와 소품이 서게 될 왼쪽 중단과 오른쪽 중단, 밭 주변은 저채도 올리브색의 고요한 넓은 바닥. 잔디 무늬는 낮은 대비의 짧은 풀과 자그마한 들꽃 몇 군락만. 중앙부는 편안하게 비우고 양 끝 나무 아래에서 중심을 향해 나뭇잎이 드리운 차분한 초록 그림자가 자연스럽게 번지도록. 빛은 좌측 상단. 발광 금지. 길은 연한 노란 띠 대신 2번처럼 잘 다져진 따뜻한 황토 #BC884C, 밭은 #835332 중심의 중간 명도에 짙은 갈색, 자잘한 덩어리와 짧은 흙결로 질감을 살린다. 잔디와 맞닿은 가장자리에는 불규칙한 잔풀 도트 몇 개로 낮게 이어지게 하고 검은 테두리 선은 없다.

2. 화면을 감싸는 왼쪽 위 벚꽃 큰 가지와 오른쪽 위 활엽수와 하단의 수풀을 특히 2번의 실제 벚나무와 나무의 화풍으로 다시 그린다. 나무껍질은 고동색 그늘과 황갈색으로 깊이가 보이고 벚꽃은 작은 진달래색 그늘과 따스한 연분홍 꽃송이 덩어리로 부드럽게. 오른쪽 잎은 2번 그림처럼 깊은 숲 그늘과 부드러운 올리브빛 윗면으로 볼륨을 준다. 과장된 네온색 연두와 새하얀 윤곽은 모두 제거. 중앙 하늘을 가리지 않는다.

3. 멀리에는 한국 산골의 굽이치는 겹산. 청록색, 부드러운 회청색으로 점점 밝아져 파란 봄 하늘과 어울리게 한다. 먼 숲도 손으로 찍은 작고 정돈된 나무 군집으로 읽히도록. 봄날의 맑은 공기와 따뜻한 빛의 조화를 살리고 전체에 노란 필터를 씌우지 않는다. 옅고 부드러운 구름 두어 개. 하늘과 산은 글자 들어갈 여백이므로 간결하게.

절대 금지: 사람, 작물, 새싹, 농기구, 텐트, 상자, 집, 말뚝, 울타리, 동물, 표지판, 길 추가, 물, 별도 소품, 글씨, 로고, UI, 격자, 회화적인 붓자국, 그레인, 블러, 과한 그림자, 암부가 뭉개진 비네트, 줄기처럼 보이는 햇살, 반짝이 효과, 과하게 밝은 하이라이트, HDR, 3D. 단일 풀블리드 풍경 배경만 출력.
```
