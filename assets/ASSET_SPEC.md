# PNG 에셋 조사·교체 규격

## 현재 상태와 선택

정면 디자인은 **C안**을 선택한 것으로 기록한다. `concepts/farmer-redesign-v2/front-comparison.png`는 디자인 비교판이며 런타임에 쓰지 않는다. 48×64px 원본, 팔레트, 투명 배경, 프레임 정렬을 검증한 에셋이 아니므로 자동 축소·적용하지 않는다. 현재는 C안을 기반으로 별도 이미지 생성 원본에서 후처리한 게임용 시트를 적용했다. 자세한 현재 규격은 player/c_farmer/README.md를 기준으로 한다.

현재 그림은 이전 Python/Pillow 생성기의 픽셀·도형 조합으로 제작됐다. 지형은 FarmView가 이미 만들어진 PNG의 영역을 표시하고, 캐릭터·도구는 AnimatedSprite2D가 AtlasTexture를 재생한다. 게임 UI는 공통 테마의 PNG 9분할과 픽셀 글꼴을 사용한다. 머리 위 작업 게이지는 공통 테마의 목재 테두리와 단계별 명암을 사용한다. 앞으로 원화 제작에 이 방식을 추가·확장하지 않는다.

이전 생성기는 `tools/legacy/*.disabled`로 비활성화되어 있다. `tools/generate_assets.py`는 실행을 거부하는 안내 파일이다. 검증에서는 생성기를 import하거나 PNG를 덮어쓰지 않는다.

## 폴더와 교체 목록

| 분류 | 위치 | 현재 원본·프레임 규격 | 교체 대상 |
|---|---|---|---|
| 캐릭터 | player/ | 대기·걷기 32×48, 작업 48×64 | 본체 전체, 그림자 |
| 지형 | terrain/ | 논리 셀 32×32 | 잔디·흙길·미경작·경작·젖음·연결 경계·비료 상태 |
| 구조물 | structures/ | 나무 96×112, 울타리 아래 표 참고 | 울타리·장식 나무 |
| 농작물 | crops/ | 파종 표시 32×32, 4변형 | 마른/젖은 씨앗 자리; 성장·수확 에셋은 현재 범위 밖 |
| 아이템 | items/ | 아이콘 32×32, 손/작업 48×64 | 호미·씨앗·물뿌리개·비료 |
| UI | ui/ | 인벤토리 64×64, 슬롯 48×48, 명패 48×32, 버튼 48×24 | 공통 테마와 9분할 PNG |
| 효과 | effects/ | 먼지 32×32, 6프레임 | 타격 프레임의 흙먼지 |
| 시안·검수 | concepts/, previews/ | 게임 임포트 제외 | 제작 기록과 비교 이미지 |

파일별 실측 원본 해상도·RGBA·투명도 정책은 `asset_contract.json`에 기록했다. 현재 PNG에 대한 검증 기준이며, 승인한 새 원본의 규격이 달라지면 리소스 설정과 함께 갱신한다. 기존 색상 팔레트로 외부 에셋의 색을 강제로 덮어쓰지 않는다.

## 캐릭터와 도구 프레임

방향 행 순서는 아래·왼쪽·오른쪽·위다. 방향을 자동 반전하지 않는다. 모든 좌표는 원본 PNG 좌상단에서 시작하는 0 기반 픽셀 좌표다.

| 동작 | 방향당 프레임 | 재생 | 원본 프레임 | 원본 발 기준점 |
|---|---:|---|---|---|
| 대기 | 4 | 1fps, 지속시간 1.6 / 0.12 / 0.8 / 0.8 | 32×48 | (16,44) |
| 걷기 | 4 | 10fps × 이동 속도/5 | 32×48 | (16,44) |
| 호미·맨손 경작 | 각 6 | 8fps 반복 | 48×64 | (24,52) |
| 파종·비료 | 6 | 6fps 비반복 | 48×64 | (24,52) |
| 물 주기 | 6 | 6fps 비반복 | 48×64 | (24,52) |
| 손 아이템 대기·걷기 | 각 4 | 본체 프레임과 동기화 | 48×64 | (24,52) |
| 손 아이템 작업 | 6 | 본체 프레임과 동기화 | 48×64 | (24,52) |
| 그림자 | 1 | 정지 | 32×48 | (16,44) |
| 먼지 | 6 | 14fps 비반복 | 32×32 | (16,24) |

본체 기본 시트는 8열×4행=256×192이며 0~3열 대기, 4~7열 걷기다. 작업 본체·도구 시트는 6열×4행=288×256, 손 아이템 대기·걷기는 8열×4행=384×256이다. 본체 애니메이션 이름 idle/walk/hoe/hands/plant/water + 방향 접미사를 유지한다. 아이템은 idle/walk/work + 방향이다.

호미는 3번 프레임에 타격하고 물줄기는 2·3·4번 프레임에만 있다. 마지막 효과 프레임은 투명하다. 이 시점을 바꾸려면 도구 설정·피드백을 검증해야 하므로 PNG 교체 단계에서는 유지한다. 캐릭터 본체에 농기구를 합쳐 그리지 않는다. 손과 자루·손잡이 접점은 같은 원본 좌표로 제작한다.

## 지형·구조물 규격

| 시트 | 규격 및 해석 |
|---|---|
| terrain.png | 128×96: 32px 셀 4열×3행, 잔디/흙/경작 |
| bed_rim.png | 96×96, 바깥 8px를 사용하는 9분할 외곽. 가운데는 투명 |
| footpath.png | 128×32, 길 진행 방향으로 반복하는 다진 흙과 가장자리의 풀잎 |
| untilled.png | 128×32: 4변형 |
| tilled_natural.png, wet_natural.png | 256×1536: 8변형×48행, 47 연결 형태와 미사용 1행 |
| crops의 두 파종 시트, fertilizer_overlay.png | 128×32: 4변형 |
| woodland_trees.png | 192×112: 96×112 두 장, 발 (48,102) |
| wooden_fence.png | 64×72px. 두 줄 가로대 (0,0,48,20), 측면 보 (0,20,8,52), 일반·코너·입구 기둥 (16/32/48,20,16,24) |

47종 이웃 매핑은 `terrain/transition_layout.gd`를 유지한다. 울타리는 기둥·가로대·세로대 영역을 분리해서 기존 표시 위치에 연결한다. 이 위치에서 사용하는 울타리 이동 차단 좌표는 FarmGrid에 있으며 그림을 바꿔도 변경하지 않는다.

## 원본 해상도와 화면 크기 분리

- 캐릭터: `config/art/default_character_art.tres`의 frames, density, idle_foot, work_foot, shadow, shadow_foot, shadow_density.
- 지형·구조물·파종: `config/art/default_farm_art.tres`의 PNG 참조와 terrain_density, structure_density, crop_density.
- 아이템: `config/items/*.tres`의 icon, sprite_frames, art_density, held_foot, work_foot. 수량과 도구 설정 필드는 수정하지 않는다.
- density는 **원본 픽셀/논리 픽셀**이다. 2배 원본이면 density=2, 원본 발 기준점도 2배로 설정하고 AtlasTexture 영역은 실제 원본 좌표로 지정한다. 기본 32px 타일 설정에서 표시 배율은 1/density다. 캐릭터와 도구는 서로 다른 원본 해상도를 사용할 수 있지만 각각 같은 논리 접점에 정렬해야 한다.
- 예: 기본 대기 32×48을 64×96으로 교체할 때 density=2, idle_foot=(32,88)로 설정하면 기존 화면 크기·접지가 유지된다. 새 48×64 캐릭터는 density만으로 가로·세로를 따로 왜곡하지 않는다. 원화 자체의 비율을 확정하고 동일 배율을 사용한다.
- 카메라 줌·게임 격자 크기로 원본 규격을 보정하지 않는다. Nearest, mipmap 끄기, 무손실 임포트를 유지한다.

## UI PNG 연결

InventoryPanel과 각 슬롯은 NinePatchRect에 목재·양피지 PNG를 표시한다. 선택 상태에서는 금테 시트를 사용한다. 아이콘·키 번호·수량과 마우스 입력은 슬롯 씬에서 관리한다. 인벤토리를 열면 같은 빠른 슬롯 네 칸이 인벤토리의 상단으로 이동한다.

기본 PNG와 원화 출처는 [UI 에셋 기록](ui/README.md)에 있다. 선택적으로 Inventory의 `png_skin` Theme에서 `FarmUI`의 `inventory_panel`, `quickslot_frame`, `slot_normal`, `slot_selected`에 StyleBoxTexture를 지정하면 해당 PNG를 교체할 수 있다.

## 교체 절차

1. 승인할 디자인과 대상 파일을 확정한다. 선택된 C 시안을 게임용 PNG라고 간주하지 않는다.
2. 별도 제작한 PNG를 분류 폴더에 넣는다. Python은 자르기·배경 제거·프레임 분리·RGBA/알파/영역 검증에만 쓴다.
3. 원본 프레임·발 기준점·방향·프레임 수·접점을 확인한다. 고정 저해상도 이미지로 검수하며 확대 그림만으로 판단하지 않는다.
4. Art 리소스·SpriteFrames·ItemDefinition의 그래픽 필드와 asset_contract.json을 갱신한다.
5. `test_asset_binding.gd`와 `test_art.py`와 Godot의 animation/inventory/tilling/work_feedback/farm_care/planting/movement/farm_rendering 테스트를 수행한다. render_preview.gd로 실행 화면을 확인한다.
6. 승인 PNG와 리소스·uid·검증 문서를 함께 관리한다. 생성기를 실행하지 않는다.

Godot의 draw_texture_rect_region은 외부 PNG를 화면에 배치하는 표시 경로로 유지한다. 이를 사용해 도형·픽셀 원화를 새로 만드는 것은 금지한다. 현재 수치·라벨과 입력 UI는 게임 인터페이스이며 PNG 교체를 위해 게임 상태 로직에 연결하지 않는다.

울타리의 표시 기준점은 가로대 (0,18), 측면 (4,14), 기둥 (7,22)이다. 두 가로대 사이에는 풀이 비치고, 남쪽 입구에는 나이테가 보이는 끝기둥 한 쌍을 배치한다. 출처·라이선스·승인 내역은 승인 PNG 적용 시 asset_contract.json에 함께 기록한다.

## C안 적용 이후의 실제 규격

캐릭터는 `player/c_farmer/frames.tres`를 사용한다. 대기·걷기 원본 48×72px, 발 (24,66), 작업 원본 72×96px, 발 (36,78), density=1.5다. 표시용 논리 규격은 기존 32×48 / 48×64와 같다. 원화는 image_gen, Python은 분리·알파·팔레트·접지 정렬 후처리에만 사용했다. 호미 PNG는 새 손 접점에 맞춰 평행 이동했으며 타격 접점은 CharacterArt의 hoe_contacts에 지정한다. 이전 표의 32×48/48×64는 호환·논리 규격으로 보존한다.

## 비료 아이콘

세 비료는 윗단을 봉합한 같은 농업용 포대 형태다. 소똥은 갈색 바탕에 밝은 소 얼굴, 뼛가루는 아이보리색 바탕에 갈색 뼈, 박쥐똥은 짙은 보라색 바탕에 밝은 박쥐를 크게 인쇄한다. 기존 씨앗 봉투에 맞춰 좌상단을 밝히고 따뜻한 어두운 외곽선을 사용한다. 세 아이콘은 32×32px 투명 PNG이며 인벤토리·상점·보상에서 같은 품목 이미지를 사용한다. 원화는 `assets/concepts/fertilizers/`, 표시용 PNG는 `assets/items/`에 둔다. 손에 든 모습과 시비 동작은 공통 비료 작업 시트를 사용한다.

## 희귀 작물

성숙한 모습과 수확물 아이콘은 `assets/crops/rare/`의 32×32px 투명 PNG를 공유한다. 거대 상추의 겹잎, 붉은 시금치의 가지와 잎맥, 쌍둥이 열무의 갈라진 흰 뿌리, 황금 완두콩의 열린 꼬투리로 구분한다. 파종부터 성장 중까지는 기존 단계 시트를 사용한다.

## 봄 고정 장식

`cherry_blossom_trees.png`는 structures/의 192×112px 시트(96×112 셀 2개, 발 48,102), `spring_wildflowers.png`는 terrain/의 128×32px 시트(32×32 셀 4개)다. FarmArt의 cherry_trees/spring_flowers에서 참조하며 나무는 structure_density, 꽃은 terrain_density를 따른다. 기존 나무 후보·충돌 위치 중 좌표 해시로 일부만 벚꽃 외형을 사용한다. 꽃은 잔디 바닥에 배치하고 밭·상점·통로를 피한다. 월드 청크에도 같은 외형 선택과 별도 꽃 아틀라스를 사용해 재방문 순서와 무관하게 유지한다. 같은 좌표의 수종은 사계절 유지된다.

출처·라이선스·요청 기록은 asset_contract.json, 제작 원본·프롬프트와 검수 조건은 concepts/spring-sources/README.md에 있다. tests/test_spring_scenery.gd로 밭·충돌·배치 유지, tests/render_spring_preview.gd로 농장·숲을 검수한다.

## 사계절 월드 원화

봄 기준 PNG는 기존 위치에 둔다. 같은 디렉터리의 `seasons/summer`, `seasons/autumn`, `seasons/winter`에 같은 파일명으로 각 계절 원화를 둔다. 달력의 계절 ID와 텍스처 연결은 `config/art/default_farm_art.tres`에서 관리한다.

| 종류 | 원본 파일 | 시트와 기준점 |
|---|---|---|
| 바닥 | terrain.png | 128×96, 32px 셀 4열. 첫 줄 잔디를 교체하고 아래 흙 두 줄은 원본을 복사한다. |
| 오솔길·밭 경계 | footpath.png, bed_rim.png | 128×32 가로 반복, 96×96 외곽 8px 9분할. 봄의 알파 마스크를 유지한다. |
| 일반 나무·벚나무 | woodland_trees.png, cherry_blossom_trees.png | 192×112, 96×112 두 변형. 발 (48,102), 벌목 절단선 y=94에 줄기를 맞춘다. |
| 초지 장식 | meadow_details.png | 192×32, 기존 6열 순서. 세 번째 자갈 칸은 봄과 픽셀 단위로 동일하다. |
| 들꽃 | spring_wildflowers.png | 128×32, 32px 셀 4종. 각 셀의 바닥 높이를 보존한다. |
| 착지 입자 | oak_leaf.png, cherry_petal.png | 4×3. 여름 잎, 가을 낙엽, 겨울 눈가루와 눈 조각이다. |
| 바닥 덩굴 | forage/vine.png | 32×32, 기존 접지·여백. 소지품 아이콘은 별도 리소스다. |

내장 이미지 생성 도구에 각 봄 시트를 개별 참조로 제공했다. 제작 지시는 좌상단 광원의 픽셀 아트, 같은 원근과 실루엣 비율, 여름 녹음·가을 단풍·겨울 맨가지와 눈, 오솔길 중앙 및 밭 안쪽의 노출된 흙이다. 생성 시트는 셀 분리, 투명 배경 정리, Nearest 리사이즈와 팔레트 정리 후 배치했다. 실행 화면은 `tests/render_spring_preview.gd -- --seasons`로 재현한다.

구형 `grass_soil.png`와 `grass_corners.png`의 런타임 사본과 가져오기 설정을 정리했다. 실제 밭 경계는 `bed_rim.png`를 사용한다. 경작 및 수분 표시용 47종 시트, 제작 시안, 참조 이미지와 기존 테스트 기준은 유지한다.
