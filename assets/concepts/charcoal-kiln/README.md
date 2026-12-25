# 숯과 숯가마

아래는 이전 제작 기록이다. 현재 숯과 생활 설치물은 [농기구와 씨앗 봉투 및 생활 설치물](../art-direction-v2/README.md#농기구와-씨앗-봉투) 기준을 따른다.

[필드와 모닥불 교체 전후](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/comparison.png)를 확인한 사용자가 두 원화의 적용을 승인했다. [가방](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/firewood-kiln-bag.png)과 [모닥불](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/firewood-coal-recipe.png)에서 아이콘을, [생산 중](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/kiln-working.png)과 [생산 완료](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/kiln-ready.png) 화면에서 지면과 표시 위치를 확인했다.

## 제작과 규격

[마을 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png)을 카메라와 색상 기준으로 삼고, 숯에는 [장작](../../items/split_firewood.png), 숯가마에는 [모닥불](../../items/campfire.png)을 함께 참조했다. ImageGen으로 투명 원화 두 장을 따로 제작했다. 원본 ID, 승인 상태와 SHA-256은 [에셋 계약](../../asset_contract.json)에 기록했다.

- 숯은 갈라진 단면이 왼쪽 아래를 향하는 탄 나무 세 토막이다. 검은 결에 청회색 빛을 남겨 갈색 장작과 구별한다.
- 숯가마는 황토 돔 아래에 돌을 두르고 벽돌 아치로 어두운 입구를 낸다. 굴뚝은 오른쪽 위에 둔다.
- 1254×1254 원본에서 알파 238 미만은 투명하게, 나머지는 불투명하게 정리했다. 빈 여백을 자른 뒤 비율을 유지하며 최근접 축소했다. [확대 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/charcoal-kiln/review/sprites.png)는 왼쪽부터 숯, 숯가마, 필드용 숯가마다.

| 게임 파일 | 규격 | 표시 |
|---|---|---|
| [숯](../../items/life/charcoal.png) | 32×32, 그림 26×23 | 모닥불·가방·수령 표시 |
| [숯가마 아이콘](../../items/life/kiln.png) | 32×32, 그림 26×25 | 가방·제작·숙련도 |
| [숯가마](../../structures/life/kiln.png) | 34×32, 아래 중앙 접지 | 배치 미리보기·설치 |

필드용 숯가마는 [생산 시설 5종 원화](../production-states/README.md)로 갱신했다. 굽는 동안 화구에는 불씨가 깜박이고 굴뚝에서 회색 연기가 오른다. 완료 시 입구에 숯을 표시한다. 위 비교 화면과 1254×1254 원본은 최초 적용 기록이다.
