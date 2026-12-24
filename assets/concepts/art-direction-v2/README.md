# Tiny Forest 아트 디렉션 v2

**2026-12-13 아트 디렉션과 대표 시안 승인.** 사용자가 제공한 [마을 전체 시안](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/village-reference.png)을 최상위 화풍 기준으로 등록했다. 봄 환경과 대표 원화 11종의 방향을 승인받아 같은 기준으로 게임용 원화를 제작한다. 원본 출처, 승인 상태와 해시는 [에셋 계약](../../asset_contract.json)에 기록한다.

[게임 적용 기록과 실행 화면](runtime-rollout.md)에서 이번 교체 범위와 적용 보류 대상을 확인할 수 있다. 아래는 최초 비교판과 기준 검수 기록이다.

## 화풍과 소재

완만한 탑뷰와 좌상단 광원을 공통으로 사용한다. 잔디는 넓은 올리브색 면에 풀과 꽃을 군락으로 두고, 황토길은 모서리에서 잔디와 짧고 불규칙하게 맞물리게 한다. 목재는 황갈색 윗면, 적갈색 옆면과 짙은 접합부로 읽히게 한다. 식생은 진녹색 그늘과 황록색 끝으로 부피를 잡고 통행로와 농장 앞은 비워 둔다. 청회색과 적갈색 지붕은 같은 광원에서 목재 벽과 구분한다.

| 소재 | 기준 어두운 색 | 중간 색 | 밝은 색 |
|---|---|---|---|
| 잔디 | `#2E4628` | `#42552B` | `#606B30` |
| 흙길 | `#A67E40` | `#BA934C` | `#CD975A` |
| 밭 흙 | `#7E522F` | `#905F32` | `#A16E38` |
| 목재 | `#483022` | `#A16630` | `#F1B347` |
| 잎 | `#243A23` | `#577329` | `#7D8E29` |
| 석재 | `#3C4236` | `#6A5D55` | `#A8917B` |
| 청회색 지붕 | `#282527` | `#363F52` | `#4E5261` |
| 적갈색 지붕 | `#412B21` | `#924733` | `#D8874F` |

[전체 팔레트와 추출 좌표](palette.json)는 공식 이미지에서 추출한 소재별 표본이다. 젖은 흙은 시안의 마른 흙과 같은 흙덩이 배치를 쓰고 더 깊은 적갈색 중간색으로 표현하는 방향이다. 생산 시트의 최종 색은 게임 배율에서 작물과의 대비를 확인한 뒤 확정한다.

## 대표 원화와 비교

- [대표 원화 11종 비교판](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/compare-assets.png)은 각 칸의 위가 기존 원화, 아래가 ImageGen 후보다. 왼쪽 위부터 잔디·길, 마른·젖은 경작토, 집, 상점, 나무·그루터기, 통나무·도끼, 꽃·수풀, 울타리·벤치, 제작대, 주인공 정면, 시금치·씨앗 봉투 순이다. 슬롯마다 보기 좋은 크기로 맞췄다.
- [주인공 정면 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/compare-farmer.png)는 좌측 기존 C안과 우측 후보의 양발을 같은 선에 맞췄다. 위는 필드 논리 키로, 아래는 최근접 4배로 배치했다.
- [봄 마을 화면 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/compare-spring.png)는 왼쪽이 기존 Godot 실행 화면, 오른쪽이 같은 704×448 프레임에 맞춘 환경 조합 시안이다. 시안은 건물 색과 간판 위치, 빈 공간, 식생 밀도를 검토하는 이미지다. 배치와 명암을 검토한 후 게임용 픽셀 그리드, 충돌과 출입구를 따로 확인한다.
- [지형·소품 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/candidates/terrain-and-props.png), [건물·인물·아이콘 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/candidates/buildings-and-character.png), [봄 조합 원본](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/candidates/spring-village.png), [제작 프롬프트 원문](generation-prompts.json)을 보관한다. 스크립트는 추출, 참조 조사, 크롭과 비교판 배치에 사용한다.

건물 후보는 판재와 기둥을 구분하는 따뜻한 명암이 읽힌다. 상점은 간판, 초록 문, 창 진열품의 식별성이 유지되어 두 후보를 기준으로 세부 조정할 수 있다. 경작토 후보는 마른 흙과 젖은 흙의 구분이 잘 보인다. 반복 배치에 들어갈 두둑은 높이와 간격을 다양화하고 대비를 낮춰야 한다. 주인공 후보는 두건과 작업복이 읽히며, 축소 화면에서 땋은 머리 끝과 앞뒤 볼륨은 다시 다듬어야 한다. 봄 조합의 우측 하단 벤치는 현재 밀도와 동선 가독성을 비교하기 위한 소품 예시다.

## 실행 리소스 조사

[전체 PNG 조사표](runtime-inventory.tsv)는 조사 당시 `project.godot`의 씬과 스크립트 참조를 따라간 결과다. 정리한 구형 파일은 조사표에서 삭제했다. 현재 원화 등록은 [에셋 계약](../../asset_contract.json)에서 확인한다. 조사표에는 직접 참조 리소스, 원본 크기, 알파, 압축, mipmap과 해시가 있다.

| 검토 범위 | 기술 계약과 대상 |
|---|---|
| 지형·식생·채집 | 지형 PNG 35개와 구조물 시트 내 나무·그루터기 포함. 논리 타일 32×32, 풀과 흙의 좌표별 변형 유지. 마른·젖은 흙의 47종 연결, 경작 8변형, 일반 흙 4변형, 작물 성장 시트 첫 칸의 파종 표시, 밭 테두리 9분할을 검증한다. 계절 설정은 `config/art/default_farm_art.tres`와 연결된 계절 리소스를 참조한다. |
| 외부 건물·실내·설치물·소품 | 구조물 PNG 38개. 출입구, 문턱, 충돌, 설치 회전, 주민 동선, 가구 앞뒤 순서를 씬과 모델 기준으로 대조한다. 수리 전후 상점 작업대는 둘 다 검토한다. |
| 주인공·주민·초상화 | 주인공 11개, 주민 19개, 초상화 3개. C안 대기·이동 원본은 48×72에 발점 (24,66), 작업 원본은 72×96에 발점 (36,78), density는 1.5다. 주민별 포즈, 발점과 프레임은 [런타임 규격](../../ASSET_SPEC.md)과 리소스 참조를 함께 본다. 손과 도구는 별도 레이어다. |
| 작물·씨앗·도구·재료·비료 | 작물 PNG 42개와 아이템 103개. 작물 시트의 32×32 셀, 성장 순서, 반복 수확, 희귀 상태를 유지한다. 수확물·씨앗 봉투·필드 원화는 세 가지 표시 크기에서 대조한다. |
| 동물·사건·효과 | 필드 사건 3개, 효과 18개. 참새, 풋딸기 상태, 성장 반짝임, 작업 먼지, 물줄기와 계절 효과를 검토한다. 재생 순서와 타격·물줄기 접점을 보존한다. |
| 인터페이스 | UI PNG 39개. 승인된 Compact UI와 Warm & Dark 패널, 모달 크기 및 6칸 배열을 유지 기준으로 삼는다. 인벤토리에서 아이콘 식별성과 색의 조화를 검토한다. |

기존 에셋은 모두 현재 게임에 연결된 상태로 유지한다. 별도 제작을 우선할 대상은 잔디·흙 경계, 마른·젖은 흙, 집과 상점 외관, 나무와 생활 소품이다. 나머지 자산의 교체 여부는 각 작업 단계에서 승인된 대표 원화를 적용한 실행 화면을 보고 결정한다. 기존 PNG의 역할, 인물과 아이템을 알아보는 특징, 충돌 및 논리 표시 규격은 후속 제작의 기준이다.

## 농지와 카메라

측정 기준은 기본 신작의 64×64 월드와 농장 영역 `(19,24), 26×16`이다. 초기 농지 `(31,31), 3×3`에서 상하좌우로 기존 개간 조건을 적용한 메모리 검수는 **초기 9칸 포함 224칸**에 닿았다. 바운딩 박스는 `(19,24), 18×16`이며, 남서쪽 9×7 잔디 공터에서는 58칸이 이 탐색에 포함됐다. 설치물, 통행로, 채집물과 나무 위치에 따라 실제 개간 가능한 형태가 달라진다. 이 측정과 [배치 확인용 실행 캡처](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/baseline/village-overview.png)를 바탕으로 메인 길과 고정 장식을 배치하기 전에 확장 동선과 간격을 검토한다.

[세 배율 비교](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/compare-zoom.png)의 왼쪽부터 [현재 1.00×](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/baseline/farm-1.00.png), [1.25×](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/baseline/farm-1.25.png), [1.50×](https://github.com/yeaseul7/tiny-forest/blob/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts/art-direction-v2/baseline/farm-1.50.png)이다. 모두 같은 704×448 실행 창이며 상대 비율을 비교한다. 현재 엔진 줌은 이 창에서 약 1.618이다. 1.25×에서는 주인공과 식생이 더 잘 읽히면서 밭 옆 통로가 보인다. 1.50×는 가구와 작물 확인에 유리하고 양쪽 건물 및 길 분기가 더 잘린다. 봄 월드에 반영한 뒤 1.25×를 첫 비교 후보로 재검증한다.

## 검증과 후속 적용

Godot 4.7.2와 PNG 테스트로 기존 실행 기준 18종을 확인했다. 애니메이션, 아트, 에셋 연결, 농지 렌더링과 확장, 물·비료, 작업 효과, 이동, 인벤토리, 저장, 계절, 채집, 벌목, 경작, 주민 포즈, 우디 실내까지 16종 통과했다. `test_planting.gd`는 초기 씨앗 5개를 기대하지만 실행 설정은 6개다. `test_spring_scenery.gd`는 시작 농장 주변에 벚나무가 보여야 한다는 기존 기대에서 실패했다. 두 실패는 시안 작업 전에 재현됐다. 실행 캡처는 정상 저장됐으며 Godot 종료 시 기존 씬의 CanvasItem 및 ObjectDB 해제 경고가 있었다.

맵, 카메라 기본값, PNG, SpriteFrames, UI와 플레이 로직은 위 최초 비교의 실행 기준이다. 승인 뒤 게임용으로 제작한 원화와 시즌·실내·농지 검증 화면은 [실행 적용 기록](runtime-rollout.md)에 이어서 정리했다.
