# 필드 동작 3순위 시안

[4초 반복 영상](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/preview.gif) · [첫 화면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/preview.png) · [원화 제작 지시문](prompts.json)

Godot 4.7.2에서 기존 필드를 촬영해 소품과 동작을 확대 비교했다. 1040×880, 초당 20프레임, 총 80프레임이다. 네 가지 동작 모두 사용자 승인 후 게임에 적용했다.

## 게임 적용

[실행 화면 4초 반복 영상](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/applied/motion.gif)은 실제 게임 씬에서 시설 설치, 공사, 조리 상태를 각각 준비하고 1408×896으로 촬영한 화면을 잘라 나란히 배치했다. 연출 검수 중에는 게임 시계를 고정했다.

- 벌은 겨울을 제외하고 세 칸 이내에서 가장 가까운 야생화나 화단을 왕복한다. 채취 여부와 꿀 생산 조건은 그대로 유지한다.
- 수액은 빈 통과 찬 통 모두에서 2초마다 떨어진다. 방울과 꼭지는 기존 원화에서 분리했으며 줄기의 실제 위치를 따른다.
- 우디는 집을 지을 때 두 번 내리치고 잠시 쉰다. 망치 타격음과 나무 조각이 같은 순간에 나온다. 첫 텐트 설치와 공방 동작은 유지한다.
- 완공된 집에 주방을 배치하면 굴뚝이 보인다. 실내 불꽃과 실외 연기는 같은 가열 조건을 사용한다. 주방을 회수하면 굴뚝도 숨긴다.

벌과 연기는 [공용 프레임](../../effects/field_motion/frames.tres)을 사용한다. 실행 영상 SHA-256 `db20b3a53df0490a58f5f18a5d3a6ed1f5d2d73d539fc980ff904740036d5569`

## 승인 시안

| 장면 | 시안 연출 | 원본 |
|---|---|---|
| 벌통과 야생화 | 두 마리가 서로 다른 높이로 왕복한다. 날개 두 자세를 번갈아 표시한다. | 기존 hive_ready, flower_patch와 [벌 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/sources/bee.png) |
| 수액 채취기 | 꼭지 끝에 맺힌 수액이 커지다 가속하며 통으로 떨어진다. 보이도록 꼭지와 통 사이를 벌렸다. | 기존 sap_tap의 꼭지, 방울, 통 분리 |
| 우디의 망치질 | 두 번 두드리고 잠시 쉰다. 망치가 골조에 닿을 때 나무 조각이 튄다. | small_home의 Build 6자세와 망치 접점, 기존 walls와 wood_chip |
| 굴뚝 연기 | 아궁이를 사용할 때를 가정했다. 붉은 지붕에 작은 벽돌 굴뚝을 얹어 연기가 오른쪽으로 퍼지며 사라진다. | 기존 red 지붕, 새 [굴뚝](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/sources/chimney.png)과 [연기](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/field-motion/sources/smoke.png) |

새 원화는 프로젝트용 ImageGen 투명 PNG다. 투명 영역 정리와 최근접 축소 후 벌 12×14·13×10, 굴뚝 12×18, 연기 7×7·11×8·15×7로 비교했다. 개별 원화와 비교판의 해시는 [에셋 계약](../../asset_contract.json)에 기록했다.

반복 영상 SHA-256 `37a28383b5a1ac191081975398a93cffaca7c09707267efc8e89f1116090f5d9`
