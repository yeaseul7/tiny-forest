# 생활 시설과 채집물 상태 5종

[상태 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/compare.png) · [생성 프롬프트](prompts.json) · [ImageGen 원본](sources/)

사용자가 승인한 5종을 게임에 적용했다. 최초 비교판의 첫 줄은 기존 PNG, 둘째 줄은 새 상태다. 아래는 [기존 필드 캡처](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-art/applied/field.png)의 잔디·나무·흙길 위에 각각 왼쪽은 기존, 오른쪽은 시안을 기본 창 배율로 합성했다.

## Godot 4.7.2 실행 검수

[필드 전후 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/comparison.png)는 같은 위치에서 [채취 전](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/field-ready.png)과 [채취 및 확장 후](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/field-collected.png)를 캡처해 나란히 놓았다. 검수용 저장에서 시설과 상자를 모아 배치했다. [실내 상자](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/tent-expanded.png)는 텐트에서 확장 후 옮긴 모습이다.

채취 가능 여부는 LifeField.harvest_state에서 판정하고 LifeView가 같은 판정으로 필드 원화를 고른다. 확장 상자는 저장된 칸 수와 확장 신호를 따른다. 게임용 원화 5장은 승인 PNG와 동일하다.

| 대상 | 상태 | 투명 PNG 크기 |
|---|---|---|
| [토종 벌통](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/hive.png) | 채취할 꿀이 지붕 아래에 맺힌다. | 29×30 |
| [수액통](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/sap_tap.png) | 양철통 가장자리까지 황금빛 수액이 찬다. | 20×30 |
| [산딸기 덤불](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/berry_bush.png) | 수확 후 열매가 사라지고 잎만 남는다. | 30×26 |
| [야생화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/flower_patch.png) | 채집 후 낮은 잎과 짧은 줄기가 남는다. | 30×27 |
| [나무 상자](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/chest_closed.png) | 24칸으로 확장한 상자에 철띠를 두른다. | 40×40 |

## 확장 상자 동작

승인한 정면 닫힘과 기존 상자 12프레임, 마을 참조를 내장 ImageGen에 입력했다. [동작 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/sources/chest_motion.png)에서 정면 닫힘을 제외한 11장을 분리해 [SpriteFrames](../../structures/chest_expanded_frames.tres)에 연결했다. 알파 155 이상을 남기고 기존 방향별 프레임의 불투명 영역에 최근접 축소했다. [비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/life-states/applied/sheet.png)은 위부터 정면, 왼쪽, 뒷면, 오른쪽이며 각 행은 닫힘, 반열림, 열림 순서다. [동작 프롬프트](chest-motion-prompt.txt)

## 최초 5종 제작 기록

내장 ImageGen에 기존 필드 원화의 불투명 영역을 최근접 12배로 확대한 그림과 [마을 참조](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png)의 768×512 축소본을 입력했다. Godot 4.7.2에서 알파 150 이상을 불투명으로 정리하고 투명 여백을 잘라 기존 원화의 접지선과 너비에 맞춰 최근접 축소했다. 야생화는 줄어든 높이를 유지하고, 상자는 기존 40×40 프레임의 (7, 18)에 26×20으로 배치했다.
