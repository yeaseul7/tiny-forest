# 그래픽 에셋 관리

앞으로 원화는 별도로 제작한 PNG 픽셀아트를 사용한다. Python·Pillow·SVG·Godot Drawing API로 그림을 조합하는 제작은 중단했다. Python은 후처리와 규격 검증에만 사용한다.

- [에셋 목록·프레임·기준점·해상도·교체 절차](ASSET_SPEC.md)
- [현재 PNG 실측 규격](asset_contract.json)
- [선택한 C 시안 비교판](concepts/farmer-redesign-v2/front-comparison.png)
- `config/art/`: 캐릭터·농지·구조물 PNG와 표시 배율 설정
- `config/items/`: 아이콘·손 아이템 프레임 및 원본 기준점
- `ui/`: 목재 인벤토리 프레임·양피지·일반 및 선택 슬롯 PNG. [원화와 적용 규격](ui/README.md)

현재 실행 화면의 PNG는 이전 프로그램 생성 결과를 임시로 유지한 것이다. C안은 이제 image_gen으로 새 원본을 제작하고 후처리해 게임에 적용했다. 현재 캐릭터 규격·원본 출처는 [C안 적용 기록](player/c_farmer/README.md)을 따른다.

밭에는 환경 원화에서 분리한 흙덩이와 사용자 제공 흙 원화의 가장자리를 사용한다. 기본 흙은 낮은 대비의 네 가지 변형, 경작·급수는 같은 위치의 무늬 여덟 가지와 47가지 이웃 연결을 사용한다. 외곽은 9분할로 모서리를 유지하고 열린 가장자리만 반복한다. [흙 질감 원화](concepts/terrain-environment-v1.png) · [흙 가장자리 원화](concepts/soil/reference.png)

잔디와 황토길에는 [잔디와 다진 황토의 원화](concepts/rested-ground/source.png)에서 분리한 32×32px 변형을 각각 4종 사용한다. 밭 외곽은 전용 9분할 경계로 그리고, 오솔길은 입구 중앙을 지나 맵 하단의 길 중심까지 휘어진다. 중심선의 법선 방향으로 폭을 0.9칸으로 유지하고 전용 시트 `terrain/footpath.png`를 길이 방향으로 반복한다. 장식 시트 `terrain/meadow_details.png`의 6열은 풀, 흰 꽃, 자갈, 보라꽃, 낮은 덤불, 큰 덤불 순이다. FarmView가 앞의 네 종류를 고정 시드 57319로 잔디에 배치하고 덤불은 숲 가장자리의 지정 위치에 놓는다.

경작 타일 중앙에는 심는 자리를 나타내는 낮은 두둑을 둔다. 마른 흙과 젖은 흙은 두둑의 위치를 공유하고 흙의 명암으로 구분한다. [두둑 원화](concepts/planting-mounds/source.png)

검증 명령:

```sh
/private/tmp/tiny-forest-art-env/bin/python -m unittest discover -s tests -p test_art.py
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/test_animation.gd
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/render_preview.gd
```

검증 스크립트는 PNG를 그리지 않는다. render_preview는 기존 게임을 촬영하는 검수 도구다. .godot/ 캐시는 관리하지 않으며 리소스의 .gd.uid는 함께 관리한다.


## 사계절 품목 원화

쪽파·오이·가을무·봄동의 성장 시트는 `crops/year_round/`에 둔다. 한 줄에 32×32px 셀 다섯 개를 파종·발아·새싹·성장·성숙 순으로 배치한다. 각 씨앗·씨쪽파와 일반 수확물은 `items/year_round/`, 희귀 수확물은 `crops/rare/`의 32×32px 원화를 사용한다.

냉이·산딸기·도토리·마른 억새 이삭은 `terrain/forage/`의 지면 그림과 `items/forage/`의 가방 아이콘을 사용한다. 산딸기를 따면 같은 자리에서 `raspberry_bush.png`로 열매 없는 덤불을 표시한다. 원본 출처, 해시, 투명 영역과 크기는 [에셋 계약](asset_contract.json)에서 확인할 수 있다. [사계절 실행 화면](previews/level_one/overview.webp)
