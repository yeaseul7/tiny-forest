# Tiny Forest 게임 원화를 사용한 숲속 농장

[기존 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/forest-farm/tiny-forest-hero.png)의 원경과 [새싹 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/forest-farm/tiny-forest-logo.png)를 유지하고 밭 주변에 게임에서 쓰는 PNG를 배치했다. 실제 게임 실행 화면과는 카메라 각도와 사물 크기가 다르다.

- [가로 배너 920×430](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/tiny-forest-920x430.png)는 [원본 1655×950](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/tiny-forest-hero.png)의 (0, 48)부터 1655×774 영역을 잘라 축소했다.
- [메인 이미지 1232×706](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/tiny-forest-1232x706.png)은 전체를 축소했다.
- [제목 없는 풍경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/tiny-forest-landscape.png)은 같은 배치에서 로고만 뺀 이미지다.

## 원화 배치

[기존 풍경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/forest-farm/tiny-forest-landscape.png)을 내장 ImageGen으로 편집해 [빈 배경](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/field-assets/clearing.png)을 만들었다. 하늘, 먼 산과 숲, 양 끝의 큰 나무, 전경 수풀, 길, 잔디와 밭 흙에는 배경 그림을 사용했다. [배치 목록](layers.json)은 아래에서 위로 쌓는 순서다. 경로는 프로젝트 루트 기준이다. 원본 영역은 왼쪽 위 x, y, 너비, 높이 순서이며 생략 시 전체 이미지다. 위치는 왼쪽 위, 크기는 최근접 보간 후의 픽셀 수다. 전체 그림을 다시 그리지 않고 사물별로 교체할 수 있다.

| 대상 | 사용한 원화 |
| --- | --- |
| 텐트 | [게임용 외관](../../../../structures/starter_tent/exterior.png) 70×64 전체를 3배로 확대했다. |
| 상자·마을회관 | [닫힌 상자](../../../../structures/chest_closed.png)와 [회관 본체](../../../../structures/village_hall/house.png)를 배치했다. |
| 주인공·물뿌리개 | [작업 본체](../../../../player/c_farmer/water.png)와 [물뿌리개](../../../../items/watering_can_work.png)에서 왼쪽 물 주기 세 번째 프레임을 같은 발 위치에 4배로 겹쳤다. |
| 작물 | [딸기](../../../../crops/seasonal/strawberry_stages.png)의 새싹과 성숙 단계, [상추](../../../../crops/spring/lettuce_stages.png)의 성숙 단계를 배치했다. |
| 울타리·참새 | [울타리](../../../../structures/wooden_fence.png)의 기둥과 가로 난간을 조합했다. 난간은 축소 시 끊기지 않게 같은 시트의 (32, 0)부터 16×20 부분을 두 번 이었다. [참새](../../../../field_events/sparrow.png)는 첫 프레임이다. |
| 식생·그림자 | 게임의 벚나무, 활엽수, 봄 들꽃, 덤불과 바닥 그림자 원화를 사용했다. |

## 빈 배경 편집 프롬프트

기존 Tiny Forest 상점 그림의 레이어 분리 편집이다. 나중에 원래 게임 스프라이트를 정확하게 합성할 수 있도록 주요 사물을 싹 지운 깨끗한 배경 레이어를 한 장 만들어 줘. 원본 전체 캔버스 가로 1656 세로 950 (1.743:1). 원본과 픽셀 단위로 같은 구도와 시점, 같은 수평선, 배율, 지형, 색과 부드러운 명도를 유지한다. 절대로 새로 확대하거나 재구성하지 않는다. 같은 손으로 찍은 것 같은 정갈하고 명료한 픽셀아트. 왼쪽 큰 벚나무의 줄기와 위에서 뻗은 벚꽃 가지, 오른쪽 끝 큰 나무의 줄기와 녹색 수관, 화면 맨 아래 전경 수풀과 흰 꽃, 푸른 하늘과 멀리 겹겹의 청록색 산, 먼 숲과 풀밭, 중앙의 흙길은 원본 그대로 고정한다.

삭제 및 복원 영역은 다음과 같다.

- 초원에 세워진 초록 텐트와 나무상자, 그 바로 왼쪽의 작은 분홍 벚나무 한 그루, 텐트 뒤 바로 옆의 독립된 초록 나무 한 그루, 오른쪽 끝 중간 풀밭에 홀로 있는 초록 나무 한 그루를 그림자까지 지우고, 연속된 자연스러운 빈 올리브 잔디와 가장자리 숲으로 메운다. 화면 양 끝의 커다란 나무 두 그루와 위로 뻗은 가지는 절대 지우지 않는다.

- 오른쪽 멀리 언덕 위의 기와집을 지우고 뒤에 이어지는 진녹색 숲과 아래의 잔디로 메운다. 기와집이 있었던 자리까지 이어지는 오솔길 끝과 작은 분홍 나무는 남긴다.

- 농부 캐릭터 전신과 발 그림자, 물뿌리개, 물줄기를 완벽하게 지운다. 나무 울타리와 참새를 지우고 잔디로 채워라.

- 화면 아래 중앙의 **갈색 흙밭은 남겨라**. 밭 위에 있는 새싹, 상추와 딸기를 모두 제거. 원본 밭과 동일한 크기와 모양의 비어 있는 맨흙밭만 가운데 한 구획. 가로 34~65%, 세로 61~80% 지점이며 원본처럼 위쪽이 약간 좁은 형태 유지. 낮은 대비의 자연스러운 짙은 갈색 흙결만 있는 평평한 작은 경작지, 흙 위에 아무것도 없는 상태. 밭 주변 잔디와 자연스럽게 연결. 밭에 테두리, 칸, 선을 그리지 않는다.

기존에 있던 들꽃 군락은 남기고 채도나 밝기를 올리지 않는다. 새 사물이나 식물, 등장인물, 건축물, 단어, 글자, 로고, 장식, UI를 절대 추가하지 않는다. 발광이나 빛기둥, 반짝이는 과한 빛, 3D 렌더링, 블러나 복잡한 무늬도 전혀 없이 첫 그림과 같은 차분한 봄 풍경의 빈 배경만.
