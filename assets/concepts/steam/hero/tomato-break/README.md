# 토마토밭 옆에서 쉬는 오후

사용자가 선택한 [햇살 버전](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/tiny-forest-main-sun-1232x706.png)을 게임 메인 화면에 적용했다. 필드 캐릭터 스프라이트는 그대로 사용한다.

## 내장 ImageGen 제작 지시 요약

- 작은 토마토밭 옆 나무 벤치에 앉아 토마토를 한입 먹는 소녀를 뒤에서 그린다. 한 손은 벤치를 짚고 멀리 산과 하늘이 보인다. 큼직한 픽셀로 나뭇잎 그늘을 표현하고 건물과 다른 주민은 생략한다.
- 손에 든 토마토는 빨간 과육과 초록색 꼭지가 보이도록 한다.
- 마지막 보정에서는 주인공 초상화를 참고한다. 밤갈색 머리를 목덜미부터 허리까지 굵게 한 갈래로 땋는다. 녹색 멜빵 사이로 머리카락이 번갈아 겹치는 모양을 살리고 끝에 작은 빨간 끈을 묶는다. 기존 구도와 소녀의 뒷모습을 유지한다.

## 참조와 출력

- 인물은 `assets/portraits/farmer_thought.png`와 `assets/player/c_farmer/`의 `movement.png`, `seated.png`를 참조했다.
- 소품은 `assets/structures/life/log_bench.png`, `assets/crops/summer/cherry_tomato_stages.png`, `assets/items/seasonal/cherry_tomato_produce.png`를 참조했다.
- [글자 없는 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/tomato-break-source.png)는 햇살을 더하기 전의 시안이다.
- [메인 캡슐](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/tiny-forest-main-1232x706.png)은 원화를 최근접 방식으로 616×353에 맞춘 뒤 2배로 확대했다. [기존 로고](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/spring-hanok/tiny-forest-logo.png)는 518×105로 맞춰 왼쪽 위 (94, 132)에 배치했다.

## 게임 메인 화면

- [햇살 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/sun-source.png)는 기존 구도를 유지하고 머리카락과 어깨, 벤치와 잔디에 나뭇잎 사이로 들어오는 빛을 더했다.
- [빈 벤치](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/empty-bench-source.png)는 햇살 원화의 (726, 190)부터 664×710px 영역을 참조해 소녀에게 가려진 하늘과 산, 잔디를 복원했다. 벤치에 앉은 몸과 신발까지 배경에서 분리했다.
- [왼팔 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/snack-source.png)는 같은 영역을 참조해 뒤에서 본 크림색 소매와 손을 투명 배경에 4열 2행으로 제작했다. 첫 줄은 토마토가 줄어드는 네 단계이고 둘째 줄은 이전 동작의 제작 기록이다.
- 내장 ImageGen으로 생성하고 Godot에서 배경과 가림 영역 분리, 최근접 축소, 알파 정리, 어깨 기준점 정렬을 거쳤다. [실행 리소스](../../../../ui/title/)와 [재생 규격](../../../../ui/README.md)은 메인 화면 전용이다.

## 이전 메인 화면 동작 제작 기록

- [몸과 소품](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/bench-parts-source.png)에서 등과 엉덩이, 머리채, 오른팔, 가죽 주머니를 분리했다. 주머니의 안쪽과 앞감을 따로 배치해 손이 들어갔다 나오도록 했다.
- [던지기 준비](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/throw-poses-source.png), [손 펴기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/throw-hands-source.png), [팔 내리기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/lower-hand-source.png)는 다섯 손가락이 펼쳐지는 모습과 팔꿈치를 굽혔다 펴는 과정을 담는다.
- [토마토 꺼내기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/steam/hero/tomato-break/pocket-poses-source.png)는 주머니에서 열매를 쥐고 입까지 올리는 중간 자세에 사용한다.
- 이전 시트의 0~3번은 먹기, 4~6번은 던진 뒤 팔을 내리는 모습, 7~10번은 주머니에서 꺼내기, 11~12번은 던지기 직전 자세였다. [현재 메인 화면](../../../../../game/title_farm.tscn)에서는 이 동작을 사용하지 않는다.
