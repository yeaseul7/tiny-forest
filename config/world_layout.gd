extends Resource

@export_range(4, 64) var chunk_size: int = 16
@export_range(0, 100) var forage_limit: int = 32
@export_range(0, 16) var extra_vine_slots: int = 8
@export_range(0, 16) var extra_pebble_slots: int = 12
@export_range(1, 3600) var vine_respawn_seconds: int = 30
@export_range(1, 3600) var pebble_respawn_seconds: int = 10
@export_range(1, 3600) var seasonal_respawn_seconds: int = 120
@export_range(1, 3600) var forage_respawn_seconds: int = 60
# 시작 밭 둘레 몇 칸에는 채집물이 저절로 생기지 않는다. 첫 제작대·울타리 자리를 비워 둔다.
@export_range(0, 8) var start_field_clearance: int = 2
@export_range(1, 8) var generation := 1
@export var main_path_width := 0.90
@export var side_path_width := 0.48
@export var shop_door_offset := Vector2i.ZERO
@export_range(-8, 16) var shop_west_tiles: int = 5
# 새 게임 시작 집 2×2 집터의 왼쪽 위 칸. 처음 밭 중심 기준이며 기본은 밭 서쪽이다.
@export var starter_cabin_offset := Vector2i(-6, -1)
# 플레이어가 집을 옮길 수 있는 범위. 처음 3×3 밭 가장자리에서 가로(x)·세로(y)로 떨어질 수 있는 칸 수다.
# 집터와 문 앞 한 줄이 모두 이 범위와 농장 구역 안에 있어야 한다.
@export var cabin_move_margin := Vector2i(6, 4)
@export var couple_home_offset := Vector2i(-9, -8)
@export_range(0.5, 1.25, 0.01) var woody_exterior_scale := 0.78
@export var woody_house_offset := Vector2i(4, -4)
# 마을 남쪽 출구와 기준 중심선이 처음 밭 동쪽 끝에서 떨어진 칸 수.
@export_range(0.0, 4.0) var lane_clearance: float = 0.42
@export var headman_house_offset := Vector2i(8, 2)
@export var home_size := Vector2i(20, 12)
# 마을 구역의 왼쪽 위를 기준으로 지정한 나무 칸과 원화 열.
@export var village_groves: Array[Vector3i] = []
# 마을의 동쪽 경계 바깥에서 시작하는 숲. 세 번째 값은 나무 원화 열이다.
@export var east_groves: Array[Vector3i] = []
@export_range(1.5, 6.0, 0.1) var village_grove_spacing := 3.0
@export_range(3, 10) var canopy_spacing: int = 3
# 숲 나무 후보 확률 배율. 실제 간격은 canopy_spacing이 제한한다.
@export_range(0.5, 4.0) var tree_density: float = 1.0
@export_range(0.0, 1.0) var minimum_grove_weight := 0.0
@export_range(0.01, 0.3) var grove_frequency: float = 0.075
# 공터 중심과 반지름은 각각 월드 너비·높이에 대한 비율이다.
@export var clearings: PackedVector2Array
@export var clearing_radius := Vector2(0.075, 0.06)
# 농장 동쪽·남쪽에 남은 거리 중 오솔길이 지나는 비율.
@export var trail_offsets := Vector2(0.47, 0.42)
@export_range(0.0, 0.2) var trail_bend: float = 0.055
@export_range(0.05, 0.5) var forest_edge_width: float = 0.23
