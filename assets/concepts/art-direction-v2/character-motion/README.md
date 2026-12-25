# 아트 디렉션 v2 인물 동작과 농기구

2026-12-13 승인한 마을 화풍과 기존 C안 농부·주민의 얼굴, 복장, 동작을 참조했다. [원본과 승인 상태](../../../asset_contract.json) · [제작 프롬프트](prompts.json) · [적용 PNG 및 해시](runtime-files.json)

| 대상 | 원화와 정렬 |
|---|---|
| 농부 | 대기·보행, 맨손 경작, 호미, 물주기, 심기, 잡초 뽑기, 나무 흔들기, 착석. 대기·걷기 셀 48×72에서 발 (24,66), 작업 셀 72×96에서 발 (36,78)을 유지한다. density는 모두 1.5다. |
| 호미 | 휴대와 작업을 본체와 분리한다. 손가락으로 자루 일부를 가리고, 네 방향 3번 타격 프레임의 날끝을 기존 흙먼지 접점에 맞췄다. |
| 물뿌리개 | 휴대·작업 모두 72×96 셀, 발 (36,78), density 1.5다. 손잡이는 손바닥, 물줄기는 기울인 주둥이에 붙인다. 6fps의 2·3·4번 프레임에서만 물을 표시한다. |
| 이장님·상점 주인·우디 | 정면 대기, 네 방향 보행, 이장님 끄덕임, 상점 주인 먼지 털기, 우디 대패질과 장작 패기. 대기에서 깜빡임이나 끄덕임이 바뀔 때 장화 부분은 같은 그림을 사용한다. |
| 귀농 부부 | 정면 대기 원화의 얼굴을 창가·평상·걷기·일어서기 정면에 공통으로 사용한다. 돌아보는 얼굴과 옆·뒷모습은 [방향별 원화](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/farm-couple/directional-heads-source.png)를 사용한다. 평상은 한 칸 48×42px로 가로세로 비율을 유지한다. |

`prepare_body.py`는 ImageGen 원본을 분리하고 캔버스와 발선을 맞춘다. 이전 도구 제작에 사용한 `prepare_tools.py`와 [기존 접점](grip-points.json)은 이력으로 보관한다. 현재 도구는 [농기구 원화](../../field-equipment/tools.png)와 [동작별 접점](../../field-equipment/contacts.json)을 따른다. 두 스크립트의 출력은 개별 검수 후 적용하며 게임 실행과 테스트에서 호출되지 않는다.

문턱 전용 높이 오프셋은 다음 보행 프레임에 전달되지 않도록 초기화한다. SpriteFrames의 방향, 프레임 수와 속도, 발 그림자, 실제 이동·작업 시간, 저장과 자원 판정은 기존 계약을 사용한다.

2026-12-16 승인된 [노란 고무줄과 옆으로 땋은 머리](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/farmer-braid-yellow.png)과 ImageGen으로 제작한 [측면·뒷면](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/character-style/farmer-bob-turn.png)을 기존 농부 동작에 맞췄다. 땋은 머리는 왼쪽 어깨 앞으로 내리고 정면과 오른쪽을 바라볼 때 표시한다. 발선과 손의 도구 접점은 유지한다.

## 실행 검수

- [농부 적용 전](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/character-motion/previews/farmer-before.png) · [농부 적용 후](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/character-motion/previews/farmer-after.png)
- [우디의 목공소](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/character-motion/previews/woody-workshop.png)

Godot 4.7.2 관련 테스트 16종과 PNG·아틀라스 검사 13개를 통과했다. 애니메이션 검증 457개에서 농부의 발선·도구 프레임 일치, 주민 자세 검증 150개에서 대기 장화·보행 발선·문턱 보정을 확인했다. 물·비료 검증 216개와 목공소 출입·작업 검증도 통과했다.
