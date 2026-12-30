extends SceneTree

const NatureRules := preload("res://config/art/undergrowth_rules.gd")

var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var view = scene.get_node("Farm/FarmView")
	var grid = scene.grid
	scene.set_process(false)
	scene.get_node("Farm/Player").set_physics_process(false)
	var before: Dictionary = grid.tree_feet.duplicate()
	var cherries := 0
	var flowers := 0
	var grove_cover := {}
	var layout := []
	var grove_cells: Array = grid._grove_trees.keys()
	# 기존 16자리 중 농장 기준 (8, 0)은 순덕 할머니 댁 대문 앞 여백으로 남긴다.
	var gate_clearance: Vector2i = grid.home.position + Vector2i(8, 0)
	check(grid.grandmother_home.blocks_tree(gate_clearance) and not grid.tree_feet.has(gate_clearance), "할머니 댁 대문 앞 나무 자리를 비운다")
	check(grove_cells.size() >= 15, "집과 길을 비우면서 외곽과 건물 주변의 나무 군집 유지")
	check(grove_cells.any(func(cell): return grid.tree_feet[cell] != grid.cell_center(cell)), "군집에서 줄기 위치를 칸 중앙과 어긋나게 배치")
	check(grove_cells.any(func(cell): return grid.village_tree_scale(cell) < 1.0) and grove_cells.any(func(cell): return grid.village_tree_scale(cell) == 1.0), "중간 크기와 큰 나무를 함께 배치")
	for cell: Vector2i in grove_cells:
		check(not grid.grandmother_home.blocks_tree(cell), "나무 군집이 할머니 댁과 진입로를 가리지 않는다")
		check(not view.near_home_path(cell, grid.tile_size * 0.5) and not grid.bed_rect.grow(2).has_point(cell) and not grid.farm_meadow.has_point(cell), "나무줄기가 길과 농사 공간을 침범하지 않는다")
	for cell: Vector2i in view._trees:
		var tree: Sprite2D = view._trees[cell]
		if tree.texture == view.art.cherry_trees:
			cherries += 1
			check(tree.position == grid.tree_feet[cell], "벚꽃의 줄기 위치가 기존 충돌 기준점과 같다")
			check(tree.region_rect.size == Vector2(96, 112), "벚꽃도 기존 벌목 시트 규격을 사용한다")
	check(cherries > 0, "농장 주변에 벚꽃나무가 표시된다")
	for sprite: Sprite2D in view.ground_details.get_children():
		layout.append([sprite.position, sprite.texture, sprite.region_rect])
		if sprite.is_visible_in_tree() and sprite.has_meta("grove_cover"):
			var index: int = sprite.get_meta("grove_cover")
			var category := NatureRules.SHORT_GRASS
			if index < NatureRules.BUSHES:
				category = NatureRules.FLOWERS
			elif index < NatureRules.SHORT_GRASS:
				category = NatureRules.BUSHES
			grove_cover[category] = true
			check(not view.near_home_path(grid.cell_at(sprite.position), grid.tile_size * 0.65), "추가 초화는 길 주변에 여백을 남긴다")
		if sprite.texture == view.art.spring_flowers:
			flowers += 1
			check(grid.surface_at(grid.cell_at(sprite.position)) == grid.Surface.GRASS, "야생화는 잔디에만 배치한다")
			check(not grid.fence_rect().has_point(sprite.position) and not grid.shop_bounds.has_point(sprite.position), "야생화가 밭과 상점을 침범하지 않는다")
			check(not view._on_shop_path(sprite.position), "상점 통로를 비운다")
	check(flowers > 0, "봄 야생화가 농장 주변에 표시된다")
	check(grove_cover.size() == 3, "덤불·풀·들꽃을 함께 배치")
	view.configure(grid)
	var next := []
	for sprite: Sprite2D in view.ground_details.get_children():
		next.append([sprite.position, sprite.texture, sprite.region_rect])
	check(layout == next, "다시 구성해도 꽃 위치와 종류가 유지된다")
	check(grid.tree_feet == before, "봄 그래픽으로 나무의 수와 충돌 위치를 바꾸지 않는다")
	check(grid.bed_rect.size == Vector2i(3, 3), "기존 3×3 밭을 유지한다")
	for y in range(grid.bed_rect.position.y, grid.bed_rect.end.y):
		for x in range(grid.bed_rect.position.x, grid.bed_rect.end.x):
			check(grid.can_till(Vector2i(x, y)), "초기 농사 상태를 바꾸지 않는다")
	var stream = scene.get_node("Farm/WorldStream")
	check(stream._tiles.get_source(2).texture == view.art.spring_flowers, "스트리밍 숲의 야생화가 마을과 같은 계절 원화를 사용한다")
	var camera := scene.get_node("Farm/Camera2D") as Camera2D
	for tree: Sprite2D in view._trees.values():
		if tree.texture == view.art.cherry_trees:
			camera.position = tree.global_position + Vector2.UP * 64
			camera.force_update_scroll()
			break
	scene.calendar.advance(10 * scene.calendar.DAY_SECONDS)
	check(view._drift_clock.is_stopped(), "경칩에는 꽃비가 내리지 않는다")
	scene.calendar.advance(5 * scene.calendar.DAY_SECONDS)
	check(not view._drift_clock.is_stopped() and view._petals, "춘분부터 꽃잎이 날린다")
	view._drift_from_tree()
	var petals := false
	for tree in view._trees.values() + view.forest_trees.values():
		for child in tree.get_children():
			if child is CPUParticles2D and child.texture == view.art.cherry_leaf:
				petals = true
				check(tree.texture == view.art.cherry_trees and child.one_shot, "벚꽃나무에서만 잠시 날리는 꽃잎")
	check(petals and grid.tree_feet == before, "꽃잎은 나무 위치를 바꾸지 않는다")
	scene.calendar.advance(10 * scene.calendar.DAY_SECONDS)
	check(view._drift_clock.is_stopped(), "곡우부터 꽃비 종료")
	scene.calendar.advance(50 * scene.calendar.DAY_SECONDS)
	check(not view._drift_clock.is_stopped() and not view._petals, "추분부터 낙엽이 날린다")
	scene.calendar.advance(15 * scene.calendar.DAY_SECONDS)
	check(view._drift_clock.is_stopped(), "입동부터 낙엽 종료")
	scene.free()
	print("봄 장식 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)
