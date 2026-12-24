# 생산 시설 5종

[상태별 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/states.gif) · [필드 배치](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/field.gif) · [원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/sources/stations.png) · [제작 지시문](sources/prompt.md)

## 게임 적용

[실행 영상](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/applied/production.gif) · [704×448 기본 배율](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/applied/field.png) · [1408×896 작업 중](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/applied/working-2x.png) · [1408×896 완료](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/production-states/applied/ready-2x.png)

사용자 승인 후 다섯 시설의 필드 PNG와 화구의 숯불을 교체했다. 위 두 시안과 달리 실행 영상은 Godot 4.7.2에서 실제 게임 씬에 다섯 시설을 설치해 촬영했다. 검수용으로 카메라를 1.8배 확대하고 게임 시계를 단계별로 넘겼다. 영상은 4초로 압축했다. 기본 배율 화면은 확대하지 않았다.

[생산 시설 표시](../../../features/progression/production_view.gd)는 모종판과 온실의 남은 시간과 실제 작물 시트를 사용한다. 숯가마의 연기와 완료 반짝임에는 기존 SpriteFrames를 재사용한다. 건조대와 채종대의 가공 동작은 0.9초, 결과 표시는 1.1초다. 교환 성공 시 즉시 지급하며 연출 도중에도 다시 사용할 수 있다. 연출은 저장하지 않는다.

실행 영상 SHA-256 `5fa056268d35781569acc7008741bda4e626b71a6056cbf2ab6850c1674e3bd2`

## 승인 시안

| 시설 | 대기 | 동작 | 결과 |
|---|---|---|---|
| 모종판 | 빈 흙 | 떡잎과 본잎 | 옮겨 심을 시금치 모종 한 포기 |
| 작은 온실 | 빈 유리창 | 양쪽 창에 두 포기씩 표시 | 익은 딸기 네 포기 |
| 숯가마 | 어두운 화구 | 숯불과 회색 연기 | 꺼낼 숯 |
| 건조대 | 두 줄의 빈 끈 | 표고버섯을 차례로 걸기 | 마른 버섯 |
| 채종대 | 빈 투입구 | 시금치 두 포기 투입, 손잡이 회전 | 씨앗 한 봉 |

시트는 가로 3열 세로 2행이다. 각 칸을 분리하고 알파 경계 60%로 정리한 뒤 투명 여백을 제거했다. 윗줄은 모종판 40×18, 온실 44×44, 숯가마 34×32, 아랫줄은 건조대 36×34, 채종대 32×32, 숯불 14×6으로 최근접 축소했다. 게임에서도 동일한 원화 크기를 사용하고 기존 한 칸 점유 규칙을 유지한다. 작물·아이템·연기·반짝임과 주인공은 기존 게임 리소스를 재사용했다.

- 상태 영상 SHA-256 `0554e39c98ef75badf3ecd65b40b630239b3879bedcbec86ea2bf9f2d9205dbd`
- 필드 영상 SHA-256 `da223c36ae2f26d3ba6dea13d99a298cca61d41db3ce82fb67123b18e7b00c3e`
