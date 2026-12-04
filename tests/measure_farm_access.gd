extends SceneTree

const FarmGrid := preload("res://features/farm/farm_grid.gd")
const SETTINGS := preload("res://config/default_settings.tres")

func _initialize() -> void:
	var sides := OS.get_cmdline_user_args()
	if sides.is_empty():
		sides.append(str(SETTINGS.bed_size.x))
	var failed := false
	for side in sides:
		if not side.is_valid_int() or side.to_int() < 1 or side.to_int() > mini(SETTINGS.farm_width, SETTINGS.farm_height):
			push_error("월드 안에 들어가는 정사각형 밭의 한 변을 지정하세요.")
			quit(2)
			return
		var size := Vector2i.ONE * side.to_int()
		var grid := FarmGrid.new(Vector2i(SETTINGS.farm_width, SETTINGS.farm_height), SETTINGS.tile_size,
			size, SETTINGS.inventory_settings, SETTINGS.world_seed, SETTINGS.world_layout)
		if not inspect_layout(grid):
			failed = true
	quit(int(failed))

func inspect_layout(grid: FarmGrid) -> bool:
	var inv := preload("res://features/inventory/inventory.gd").new(SETTINGS.inventory_settings)
	inv.assign_slot(0, grid.BENCH_ITEM)
	var target := grid.home.position + Vector2i(3, 2)
	grid.place_workbench(target, target + Vector2i.DOWN, inv)
	var bounds := grid.fence_rect()
	var half_tile := grid.tile_size * 0.5
	var gate := Vector2(bounds.get_center().x, bounds.end.y)
	var delta := Vector2.DOWN * half_tile
	var open := grid.walk_to(gate - delta, gate + delta).is_equal_approx(gate + delta) and grid.walk_to(gate + delta, gate - delta).is_equal_approx(gate - delta)
	var solid := true
	for wall in grid.fence_segments():
		var middle: Vector2 = (wall[0] + wall[1]) * 0.5
		var across: Vector2 = wall[0].direction_to(wall[1]).orthogonal() * half_tile
		for direction: Vector2 in [across, -across]:
			if grid.walk_to(middle - direction, middle + direction).is_equal_approx(middle + direction):
				solid = false

	# 좁은 제작대 접근 영역과 농장 바깥을 우회하는 경로도 포함한다.
	var stride := grid.tile_size * 0.25
	var walk_area := grid.home.expand(grid.cell_at(grid.shop_door)).grow(2).intersection(Rect2i(Vector2i.ZERO, grid.size))
	var origin := grid.cell_center(grid.bed_rect.get_center())
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var seen := {Vector2i.ZERO: true}
	var cursor := 0
	var shop := false
	var bench := false
	while cursor < queue.size() and not (shop and bench):
		var cell := queue[cursor]
		cursor += 1
		var foot := origin + Vector2(cell) * stride
		shop = shop or grid.at_shop_door(foot)
		bench = bench or grid.at_workbench(foot)
		for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := cell + step
			var to := origin + Vector2(next) * stride
			if seen.has(next) or not walk_area.has_point(grid.cell_at(to)):
				continue
			if grid.walk_to(foot, to).is_equal_approx(to) and grid.walk_to(to, foot).is_equal_approx(foot):
				seen[next] = true
				queue.append(next)
	print("밭 %s · 남문 왕복 %s · 울타리 충돌 %s · 상점 배치/접근 %s/%s · 제작대 배치/접근 %s/%s" % [
		grid.bed_rect.size, open, solid, grid.shop_bounds.has_area(), shop, grid.bench_bounds.has_area(), bench])
	return open and solid and shop and bench
