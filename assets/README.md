# 그래픽 에셋 관리

[공식 마을 시안과 아트 디렉션 v2](concepts/art-direction-v2/README.md)에서 화풍, 대표 원화 및 승인 상태를 확인한다. 런타임 교체 규격은 아래 기술 문서를 따른다.

- [에셋 목록·프레임·기준점·해상도·교체 절차](ASSET_SPEC.md)
- [현재 PNG 실측 규격](asset_contract.json)
- [선택한 C 시안 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/farmer-redesign-v2/front-comparison.png)
- `config/art/`: 캐릭터·농지·구조물 PNG와 표시 배율 설정
- `config/items/`: 아이콘·손 아이템 프레임 및 원본 기준점
- `ui/`: 목재 인벤토리 프레임·양피지·일반 및 선택 슬롯 PNG. [원화와 적용 규격](ui/README.md)

현재 실행 화면에는 여러 시기에 제작·승인된 PNG가 연결돼 있다. 주인공은 C안을 기준으로 별도 제작한 게임용 시트를 사용한다. 현재 캐릭터 규격·원본 출처는 [C안 적용 기록](player/c_farmer/README.md)을 따른다.

[아트 디렉션 v2 적용 기록](concepts/art-direction-v2/runtime-rollout.md)에 밭·길·나무·건물·소품·품목·초상화의 새 원본과 실행 화면을 남겼다. 기본 흙과 잔디는 32×32px 변형을 사용한다. 마른 경작토와 급수는 같은 위치의 무늬 여덟 가지와 47가지 연결을 사용한다. 밭 외곽은 전용 9분할로 그리고, 길은 황토색 질감을 공유한다. 위치에 따른 타일 변형, 기존 길 중심선과 입구는 그대로 적용한다.

장식 시트 `terrain/meadow_details.png`의 6열은 풀, 흰 꽃, 자갈, 보라꽃, 낮은 덤불, 큰 덤불 순이다. FarmView가 앞의 네 종류를 고정 시드 57319로 잔디에 배치하고 덤불은 숲 가장자리의 지정 위치에 놓는다. 원화를 교체한 뒤 실제 농장과 계절별 숲에 같은 규정의 리소스가 연결되는지 확인한다.

검증 명령:

```sh
/private/tmp/tiny-forest-art-env/bin/python -m unittest discover -s tests -p test_art.py
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_animation.gd
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_preview.gd
```

검증 스크립트는 PNG를 그리지 않는다. render_preview는 기존 게임을 촬영하는 검수 도구다. .godot/ 캐시는 관리하지 않으며 리소스의 .gd.uid는 함께 관리한다.


## 사계절 품목 원화

성장 시트는 32×32px 셀을 한 줄로 배치한다. 처음 다섯 칸은 파종·발아·새싹·성장·성숙이며, 추가 수확 회차마다 수확 직후·재성장 중·성숙 세 칸이 이어진다. 시금치는 5칸, 상추는 8칸, 쪽파와 미나리는 각 11칸이다. v2 교체 시에도 오이·가을무·봄동의 5칸과 반복 수확 작물의 회차별 표시 규격을 유지한다.

미나리 성장 시트와 꽃미나리 성숙 포기는 `crops/year_round/`, 씨앗과 일반·희귀 수확물 아이콘은 `items/year_round/`에 있다. 개별 아이콘은 32×32px이다. 미나리는 갈라지는 줄기와 작은 잎, 희귀 포기는 흰 꽃차례로 구분한다. [실제 농장 회차 비교](previews/common_regrowth/comparison.png) 그림은 왼쪽부터 상추·쪽파·미나리, 위에서 아래로 첫 성숙과 이후 두 회차의 수확 직후·재성장·성숙 순이다.

냉이·산딸기·도토리·마른 억새 이삭은 `terrain/forage/`의 지면 그림과 `items/forage/`의 가방 아이콘을 사용한다. 산딸기를 따면 같은 자리에서 `raspberry_bush.png`로 열매 없는 덤불을 표시한다. 원본 출처, 해시, 투명 영역과 크기는 [에셋 계약](asset_contract.json)에서 확인할 수 있다. [사계절 실행 화면](previews/level_one/overview.webp)

밭 사건 원화는 `assets/field_events/`에 둔다. 참새는 32×32px 8셀과 착지·도약·쪼기·이륙 SpriteFrames, 회복 중 풋딸기는 32×32px를 사용한다. 잡초 뽑기 전·후 일러스트는 원본 두 장을 보관한다. 참새는 포기 옆에서 머리를 숙였다 들며 계속 쪼고, 쫓기거나 작물이 수확되면 빈 부리로 날아간다. [게임 배율 캡처](previews/field_events/) · [원화 출처와 승인 상태](asset_contract.json)
