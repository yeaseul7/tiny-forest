# 벌목 Lv.2~4 에셋 요청서

이 세션에는 이미지 생성 도구가 없어 원화를 만들지 않았다. 아래 규격으로 이미지 생성 도구에서 제작한 뒤, 후처리(셀 분리·투명 배경·Nearest 리사이즈·팔레트 정리)를 거쳐 적용한다.

## 공통 기준

- 품질 기준: `assets/items/axe.png`, `assets/items/wood.png`, `assets/structures/tree_stump.png`, `assets/structures/woodland_trees.png`
- 좌상단 광원, 하드 알파(반투명·안티앨리어싱 금지), 기존 나무와 같은 논리 픽셀 밀도
- 나무 시트: 96×112px 셀, 발 기준점 (48,102), 벌목 절단선 y=94에 줄기를 맞춘다. 셀 크기를 지키면 코드 변경 없이 적용된다.
- 계절 나무는 봄 시트를 기준으로 `seasons/summer|autumn|winter/`에 같은 이름으로 둔다.

## 목록

| 우선 | 파일 | 크기 | 내용 | 쓰는 곳 |
|---|---|---|---|---|
| 1 | `assets/structures/big_trees.png` (+계절 3장) | 192×112 (96×112×2) | 큰 활엽수 2변형. 기존 나무보다 줄기가 확실히 굵고(약 1.5배) 수관이 셀을 가득 채움. 한눈에 "어린 나무와 다르다"가 보여야 함 | Lv.2 큰 나무 |
| 2 | `assets/structures/pine_trees.png` (+겨울 1장, 봄·여름·가을 공용) | 192×112 | 소나무 2변형. 붉은 갈색 비늘 껍질, 층진 짙은 녹색 바늘잎, 줄기에 송진 방울 한두 점 | Lv.3 소나무 |
| 2 | `assets/items/resin.png` | 32×32 | 호박색 송진 덩어리, 하이라이트 1~2px | Lv.3 부산물 |
| 3 | `assets/structures/ancient_trees.png` | 288×112 (96×112×3) | 고목 1종의 3단계: 온전함 → 깊은 도끼 자국 → 거의 베어짐. 이끼 낀 매우 굵은 줄기, 넓게 드러난 뿌리 | Lv.4 고목 나눠 베기 |
| 3 | `assets/items/hard_wood.png` | 32×32 | 짙은 적갈색, 촘촘한 나이테가 보이는 단면 목재. `wood.png`와 색으로 구분 | Lv.4 단단한 목재 |
| 3 | `assets/items/iron_axe.png`, `iron_axe_held.png`, `iron_axe_work.png` | 32×32, 384×256, 288×256 | 회청색 쇠날의 도끼. 손·작업 시트는 `felling_axe_*`와 같은 프레임 배치·접점 | Lv.4 철제 도끼 |

그루터기는 기존 `tree_stump.png`(34×12)를 공유한다. 고목·큰 나무 전용 그루터기는 필요하면 나중에 추가한다.

## 적용 절차

1. 생성 원본을 `assets/concepts/logging/`에 보관한다.
2. 후처리한 PNG를 위 경로에 두고 `assets/asset_contract.json`에 출처·라이선스·승인 내역을 기록한다.
3. 나무 종류 리소스(`config/big_tree.tres` 등)에 원화를 연결한다. 현재 큰 나무는 임시로 `woodland_trees.png` 0번 열을 쓴다.
4. `tests/test_art.py`, `tests/test_asset_binding.gd`, `tests/test_logging.gd`로 검증하고 실제 숲 화면을 캡처해 확인한다.
