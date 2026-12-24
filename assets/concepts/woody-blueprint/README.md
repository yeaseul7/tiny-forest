# 우디 목공소의 집 설계도

[크기 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/cream-size-comparison.png)에서 오른쪽의 크림색 A안 축소본을 승인받아 [게임용 설계도](../../structures/woody_blueprint.png)로 적용했다. 집 모형 왼편에 여백이 남도록 도면의 가로폭을 25% 줄였다. [최초 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/compare.png)는 왼쪽부터 기존 버튼, 크림색 도면, 청사진이다. 건축 제안 후 착공 전까지 탁자 위에 도면을 표시한다. 도면이나 탁자를 클릭하거나 탁자 근처에서 Space를 누르면 계약 화면이 열린다.

| 시안 | 투명 PNG | 704×448 | 1408×896 |
|---|---|---|---|
| 기존 버튼 | | [기존 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/before.png) | [기존 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/before-2x.png) |
| 크림색 도면 | [108×49](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/blueprint.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/preview.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/preview-2x.png) |
| 크림색 도면 축소안 | [81×37](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/cream-small.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/cream-small-preview.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/cream-small-preview-2x.png) |
| 청사진 | [108×46](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/blue.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/blue-preview.png) | [탁자 위](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/blue-preview-2x.png) |

Godot 4.7.2에서 실제 목공소를 실행해 두 해상도 모두 위 축소안과 캡처가 픽셀 단위로 일치하는지 확인했다. 목공소 배경 원본 기준으로 최초 두 시안은 좌상단 (232, 147)에 가로 64px, 축소안은 (239, 153)에 가로 48px로 놓았다. 축소안은 크림색 원본에서 여백을 자른 뒤 최근접 방식으로 81×37px에 맞췄다. 게임의 계약 조건과 클릭·Space 입력은 그대로다.

## 제작 기록

내장 ImageGen에서 [파란 지붕 집](../../structures/starter_cabin/blue.png)과 [목공소](../../structures/woody_room.png)를 참고해 [크림색 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/source.png)을 제작했다. 이 원본과 목공소를 참고해 [청사진 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/woody-blueprint/blue-source.png)을 제작했다. 두 원본 모두 알파값 170 이상만 남겨 완전 불투명으로 정리하고 투명 여백을 자른 뒤 최근접 방식으로 가로 108px에 맞췄다.

### 크림색 도면 프롬프트

Tiny Forest 게임용 투명 픽셀아트 소품. 첫 번째 참조의 작은 목조 주택을 도면으로 바꾸고, 두 번째 참조인 목공소 오른쪽 탁자 위에 올릴 '펼친 집 설계도' 한 장만 독립 스프라이트로 그린다. 목공소나 탁자는 출력에 그리지 않는다. 최대한 간결한 16비트 도트. 가로로 긴 도면 한 장이 화면 한가운데, 좌우 가장자리만 살짝 말려 양피지의 원통 단면이 보인다. 위에서 거의 수직으로 내려다본 살짝 납작한 가로형, 가로 세로 비율 2.15:1. 좌상단 따뜻한 빛, 연한 버터 크림색 종이 면, 모서리에 꿀색과 갈색 턱, 짙은 밤색 한 픽셀 윤곽. 왼쪽 60%에 단순하고 두꺼운 짙은 남색 잉크로 정면 박공지붕 집 한 채의 도면이 크고 명확하게 그려져 있다. 삼각형 지붕 윤곽, 사각 벽, 문 하나, 작은 창 하나가 또렷하다. 오른쪽 40%에는 청회색 네모 2칸을 연결한 간략한 평면도와 짧은 치수선만. 파란 잉크로 그린 평면 선화이며 집 모형을 올리지 않는다. 실제 게임에서 44x21px로 표시하니 가상 44x21 격자의 굵고 시원한 픽셀 덩어리, 크고 일정한 정사각 계단, 적은 색으로 그려 고해상도로 최근접 확대한다. 종이는 회전하지 않고 수평, 전체 외곽이 안 잘리게 적당한 투명 여백. 글자 숫자 텍스트 로고 서명 캐릭터 테이블 배경 바닥 그림자 도구 빛효과 부드러운 경계 잔무늬 그라데이션과 가는 선은 모두 제외.

### 청사진 프롬프트

첫 번째 이미지의 목조 주택 도면 스프라이트를 Tiny Forest 목공소용 청사진 버전으로 편집한다. 두 번째 이미지는 게임 내 목공소 배경의 팔레트와 탑뷰 시점 참고용이다. 출력은 한 장의 수평 청사진만 투명 배경에. 그림 영역 가로:세로 2.2:1 유지. 펼친 도면이 정면에서 눕혀진 가로 직사각형 한 장이며, 차분한 페트롤 블루와 바랜 짙은 군청색 청사진 용지, 얇은 옅은 청록빛 테두리. 양 끝에만 작게 말린 종이의 담백한 밀짚색 안감과 짙은 밤색 외곽선. 도면에는 따뜻한 아이보리 선으로 그린 커다란 단순한 목조주택 정면도가 왼쪽 60퍼센트를 차지한다. 단선 삼각형 지붕과 사각형 벽, 문 한 개와 한 칸 창문. 오른쪽에는 아이보리 두꺼운 선으로 그린 방 두칸짜리 아주 간단한 평면도와 짧은 치수선 두 개만 보인다. 64 x 29픽셀로 읽을 수 있도록 선의 굵기를 캔버스 가로의 2.5퍼센트 이상으로 굵고 균일하게. 절제된 고전 16비트 도트 그래픽 한 장, 손맛 있는 각진 픽셀 단위, 작은 색상 팔레트와 뚜렷한 픽셀 단차, 최근접 확대. 고운 격자 무늬, 작은 선, 텍스트, 숫자, 추가 소품, 목공소 배경, 인물, 바닥 그림자, 글로우나 그라데이션, 로고 없음. 투명 여백 안으로 온전한 청사진 한 장만 보인다.
