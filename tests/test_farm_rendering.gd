extends SceneTree

const Grid = preload("res://features/farm/farm_grid.gd")
const Layout = preload("res://assets/terrain/transition_layout.gd")
var checks := 0
var failures := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var view = scene.get_node("Farm/FarmView")
	var grid = scene.grid
	var center: Vector2i = grid.size / 2
	var variants := {}
	for y in range(grid.bed_rect.position.y, grid.bed_rect.end.y):
		for x in range(grid.bed_rect.position.x, grid.bed_rect.end.x):
			var cell := Vector2i(x, y)
			variants[cell] = view.texture_variant(cell)
	check(grid.bed_rect.size == Vector2i(3, 3), "실제 기본 밭은 3×3 그대로다")
	var gate_cell: Vector2i = grid.boundary.gate_cell()
	check(grid.surface_at(gate_cell) == Grid.Surface.SOIL and grid.surface_at(gate_cell + Vector2i.RIGHT) == Grid.Surface.SOIL, "밭 동쪽 출입구에서 한 칸 샛길로 중심길에 닿는다")
	for y in range(gate_cell.y + 1, grid.home.end.y):
		var path_width := 0
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if not grid.is_farmland(cell) and grid.surface_at(cell) == Grid.Surface.SOIL:
				path_width += 1
		check(path_width == 1, "밭 입구에서 남쪽까지 중심길은 한 칸 폭이다")
	var first_layout := []
	for detail in view.ground_details.get_children():
		first_layout.append([detail.position, detail.region_rect])
		check(grid.surface_at(grid.cell_at(detail.position)) == Grid.Surface.GRASS, "바닥 장식은 잔디 위에만 놓인다")
	view.configure(grid)
	var next_layout := []
	for detail in view.ground_details.get_children():
		next_layout.append([detail.position, detail.region_rect])
	check(not first_layout.is_empty() and next_layout == first_layout, "같은 맵은 장식 종류와 위치를 동일하게 재구성한다")
	grid.till(center)
	check(view.cultivated_neighbor_mask(center) == 0, "단일 경작지는 미경작 이웃과 구분한다")
	grid.till(center + Vector2i.UP)
	grid.till(center + Vector2i.RIGHT)
	check(view.cultivated_neighbor_mask(center) == 3, "오목한 모서리에서는 대각선 흙을 채우지 않는다")
	var concave_index: int = Layout.INDEX_BY_MASK[view.cultivated_neighbor_mask(center)]
	grid.till(center + Vector2i(1, -1))
	check(view.cultivated_neighbor_mask(center) == 19, "대각선 경작 시 안쪽 모서리를 연결한다")
	check(concave_index != Layout.INDEX_BY_MASK[19], "오목한 모서리와 채워진 모서리는 다른 이미지를 사용한다")
	grid.water(center)
	check(view.cultivated_neighbor_mask(center, true) == 0, "마른 경작 이웃은 물자국의 이웃으로 세지 않는다")
	grid.water(center + Vector2i.UP)
	check(view.cultivated_neighbor_mask(center, true) == 1, "이웃 물자국은 하나의 젖은 표면으로 연결한다")
	check(view.cultivated_neighbor_mask(center) == 19, "수분 변화는 경작 범위 연결을 바꾸지 않는다")
	grid.plant(center, "lettuce_seed")
	grid.fertilize(center)
	check(grid.is_watered(center) and grid.is_fertilized(center) and grid.planted_seed(center) == "lettuce_seed", "기존 파종·비료·수분 상태를 함께 유지한다")
	for cell in variants:
		grid.till(cell)
		view.queue_redraw()
		check(view.texture_variant(cell) == variants[cell], "경작과 재그리기로 무늬가 바뀌지 않는다")
		grid.water(cell)
		grid.plant(cell, "lettuce_seed")
		check(view.texture_variant(cell) == variants[cell], "물·파종 후에도 같은 좌표의 흙덩이는 같은 위치다")
	check(view.cultivated_neighbor_mask(center) == 255, "연속된 밭의 중앙은 사방과 대각선까지 이어진다")
	check(view.cultivated_neighbor_mask(grid.bed_rect.position) == 38, "바깥 모서리는 오른쪽·아래·우하단만 연결한다")
	# 확장은 검수용 모델만 사용하며 실제 설정과 게임 기능은 바꾸지 않는다.
	var expanded = Grid.new(Vector2i(30, 18), 32, Vector2i(7, 5))
	view.configure(expanded)
	var origin: Vector2i = expanded.bed_rect.position
	for offset in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3)]:
		expanded.till(origin + offset)
	check(view.cultivated_neighbor_mask(origin + Vector2i(1, 1)) == 6, "확장된 L자 경작지도 실제 이웃에 따라 연결한다")
	check(not expanded.can_plant(origin + Vector2i(2, 2)), "모양 안쪽의 미경작 빈칸은 파종 가능한 땅으로 바뀌지 않는다")
	var observed := {}
	for y in range(5):
		for x in range(7):
			observed[view.texture_variant(origin + Vector2i(x, y))] = true
	check(observed.size() >= 3, "확장된 밭에서도 최소 세 종류 이상의 무늬를 사용한다")
	scene.free()
	print("농지 그래픽 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)
