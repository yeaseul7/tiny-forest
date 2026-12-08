extends Resource

## 벌목 기록과 미션에서 쓰는 나무 종류 ID.
@export var id := "young_tree"
@export var display_name := "어린 나무"
## 숲 원화 시트의 열. 같은 열의 나무는 재생해도 같은 종류로 남는다.
@export_range(0, 9) var art_variant := 0
@export var product: Resource
@export_range(1, 99) var yield_quantity := 1

## 도구의 max_tree_size가 이 값 이상이어야 벨 수 있다.
@export_range(1, 10) var size_class := 1
## 도구 기본 벌목 시간에 곱한다.
@export_range(0.1, 5.0, 0.05) var chop_time_scale := 1.0

@export_range(0, 100) var twig_drop_percent := 60
@export var twig_drop_quantity := Vector2i(1, 2)
@export_range(1, 600) var shake_cooldown_seconds := 60
@export_range(1, 3600) var regrowth_seconds := 60
