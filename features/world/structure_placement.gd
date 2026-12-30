extends Node

signal preview_cleared
signal rotated

const Grid := preload("res://features/farm/farm_grid.gd")

@onready var farm: Node2D = $"../Farm"
@onready var player: Node2D = $"../Farm/Player"
@onready var sprinklers: Node2D = $"../Farm/Sprinklers"
@onready var work: Node = $"../Farm/Player/Tilling"

# 화면 좌표를 보관해야 카메라가 움직여도 같은 마우스 위치의 월드 칸을 찾는다.
var _pointer := Vector2.INF
var rotation_index := 0
var placing_target := Vector2.INF
var editing := false
var shopkeeper_away := false
var _cancelled_item := ""
var _in_field := true
var _finished_item := ""
var _finished_aim := Vector2i.ZERO

func bind_inventory(inventory: RefCounted) -> void:
	$Residents.grid = player.grid
	$Residents.player = player
	player.residents = $Residents
	player.grid.structure_placed.connect(_placement_finished)
	inventory.quick_slot_selected.connect(_resume_selection)
	inventory.changed.connect(_check_selection)
	_update_residents()

func _placement_aim() -> Vector2i:
	return sprinklers.target_vertex() if player.inventory.selected_id() == Grid.SPRINKLER_ITEM else target_cell()

func _placement_finished() -> void:
	_finished_item = player.inventory.selected_id()
	_finished_aim = _placement_aim()
	$Residents.placement_finished()

func _process(_delta: float) -> void:
	_update_residents()

func _update_residents() -> void:
	var placing := active()
	if placing and not _finished_item.is_empty():
		if _finished_aim == _placement_aim():
			placing = false
		else:
			_finished_item = ""
	$Residents.set_placing(placing)

func _resume_selection() -> void:
	_finished_item = ""
	if not _cancelled_item.is_empty():
		_cancelled_item = ""
		work.update_target()
	_update_residents()

func _check_selection() -> void:
	if player.inventory.selected_id() != _cancelled_item:
		_cancelled_item = ""
	if player.inventory.selected_id() != _finished_item:
		_finished_item = ""
	_update_residents()

func set_field_visible(enabled: bool) -> void:
	_in_field = enabled
	_update_residents()
	if not enabled:
		preview_cleared.emit()

func selection_cancelled() -> bool:
	return not _cancelled_item.is_empty() and player.inventory.selected_id() == _cancelled_item

func _ready() -> void:
	player.placement = self
	get_window().mouse_exited.connect(func(): _pointer = Vector2(-1, -1))

func using_mouse() -> bool:
	return _pointer.is_finite()

func pointer_in_farm() -> Vector2:
	return farm.get_global_transform_with_canvas().affine_inverse() * _pointer

func pointer_over_field() -> bool:
	return get_viewport().get_visible_rect().has_point(_pointer) and get_viewport().gui_get_hovered_control() == null

func target_cell() -> Vector2i:
	if using_mouse():
		return player.grid.cell_at(pointer_in_farm())
	return player.occupied_cell() + player.facing

func can_preview() -> bool:
	if not _in_field or player.interaction_blocked or player.is_moving:
		return false
	return not using_mouse() or pointer_over_field()

func pointed_work_cell(ground: Vector2i, candidates: Array[Vector2i]) -> Vector2i:
	# 발밑의 채집물이나 두둑을 직접 가리킨 입력을 보존한다.
	if candidates.has(ground) and not work.is_tree_target(ground):
		return ground
	for cell in candidates:
		if work.is_tree_target(cell):
			var tree: Vector2i = farm.get_node("FarmView").pick_tree(pointer_in_farm())
			if tree != work.NO_CELL:
				return tree if work.is_tree_target(tree) else work.NO_CELL
			break
	return work.NO_CELL if player.grid.tree_feet.has(ground) else ground

func active() -> bool:
	if editing or player.is_seated or player.inventory == null or not _in_field or selection_cancelled():
		return false
	var item: Resource = player.inventory.selected_item()
	return item != null and item.placement != null and (item.id != Grid.BENCH_ITEM or not player.grid.bench_bounds.has_area())

func can_rotate() -> bool:
	return active() and player.inventory.selected_item().placement.rotatable

func use_facing() -> void:
	_pointer = Vector2.INF

func _resident_in_reach(actor: Node2D) -> bool:
	if actor == null or not actor.is_visible_in_tree():
		return false
	var grid: RefCounted = player.grid
	return player.position.distance_to(actor.position) <= grid.tile_size * 1.6 and not grid.crosses_fence(player.position, actor.position)

func can_talk_to_headman() -> bool:
	return _in_field and not editing and not player.interaction_blocked and not work.is_working() and not active() and _headman_at_farm() and _resident_in_reach(farm.get_node("Headman"))

## Space로 바로 말을 걸 수 있는 가까운 주민. 이장님을 먼저 고른다.
func resident_in_talk_range() -> StringName:
	if can_talk_to_headman():
		return &"headman"
	if can_talk_to_sundeok():
		return &"sundeok"
	if can_talk_to_woody() and not _points_at_woody_house():
		return &"woody"
	if can_talk_to_couple() and not _points_at_couple_door():
		return &"couple"
	return &""

func can_talk_to_sundeok() -> bool:
	return _in_field and not editing and not player.interaction_blocked and not work.is_working() and not active() and _resident_in_reach(farm.get_node_or_null("Sundeok"))

func can_talk_to_couple() -> bool:
	if not _in_field or editing or player.interaction_blocked or work.is_working() or active():
		return false
	var home = player.grid.couple_home
	if not home.outside() or home.facing != &"seated" or home.sheltered:
		return false
	var position_in_yard: Vector2 = (player.position - home.origin) / home.pixel
	if not home.at_village_bench() and not Rect2(13, 52, 118, 26).has_point(position_in_yard):
		return false
	for foot: Vector2 in home.resident_feet():
		if player.position.distance_to(foot) <= player.grid.tile_size * 1.15 and not player.grid.crosses_fence(player.position, foot):
			return true
	return false

func can_talk_to_woody() -> bool:
	return _in_field and not editing and not player.interaction_blocked and not work.is_working() and not active() and _woody_in_reach()

# 날씨에 따라 우디가 집 안에 있는 동안에는 바깥 작업 자리를 대화 대상으로 잡지 않는다.
func _woody_in_reach() -> bool:
	var grid: RefCounted = player.grid
	if not grid.woody_lot.has_area() or grid.woody_indoors:
		return false
	return player.position.distance_to(grid.woody_foot) <= grid.tile_size * 1.6 and not grid.crosses_fence(player.position, grid.woody_foot)

func _targets_woody(aim: Vector2i) -> bool:
	if not _woody_in_reach():
		return false
	var grid: RefCounted = player.grid
	if not using_mouse():
		return aim == grid.cell_at(grid.woody_foot)
	var body_scale: float = grid.tile_size / 32.0 * preload("res://features/greeting/resident_body.gd").FIELD_SCALE
	return Rect2(grid.woody_foot - Vector2(11, 41) * body_scale, Vector2(22, 44) * body_scale).has_point(pointer_in_farm())

func _headman_at_farm() -> bool:
	var visit = farm.get_node("Headman/Visit")
	return visit.place == visit.Place.FARM

func _points_at_home(aim: Vector2i) -> bool:
	var grid: RefCounted = player.grid
	var visit = farm.get_node("Headman/Visit")
	if visit.place != visit.Place.HOME or not grid.headman_lot.has_area():
		return false
	var door: Vector2 = grid.headman_door
	if player.position.distance_to(door) > grid.tile_size * 1.6 or grid.crosses_fence(player.position, door):
		return false
	if using_mouse():
		var unit: float = grid.tile_size * grid.headman_house_scale
		var door_box := Rect2(door - Vector2(0.55, 1.35) * unit, Vector2(1.1, 1.65) * unit)
		return door_box.has_point(pointer_in_farm())
	return aim == grid.cell_at(door) or (player.occupied_cell() == grid.cell_at(door) and player.facing == Vector2i.UP)

func _points_at_woody_house() -> bool:
	var grid: RefCounted = player.grid
	return grid.woody_lot.has_area() and _points_at_door(grid.woody_door, grid.woody_house_scale)

func _points_at_couple_door() -> bool:
	var home = player.grid.couple_home
	return home.lot.has_area() and _points_at_door(home.door_foot(), home.HOUSE_SCALE.x, home.HOUSE_SCALE.y, true)

# 부부네는 대문 중심이 현관보다 왼쪽이고 평상에 앉은 두 사람의 발도 길에 걸친다.
func _on_porch(door: Vector2, walking: bool, couple := false) -> bool:
	var grid: RefCounted = player.grid
	var offset: Vector2 = (player.position - door) / grid.tile_size
	var left := -0.55
	if couple:
		left = (grid.couple_home.gate_foot().x - door.x) / grid.tile_size - 0.08
	var depth := (0.56 if couple else 0.25) if walking else 1.1
	return offset.x >= left and offset.x <= 0.55 and offset.y >= -0.4 and offset.y <= depth and not grid.crosses_fence(player.position, door)

func walk_in_door() -> StringName:
	if not _in_field or editing or active() or work.is_working():
		return &""
	var grid: RefCounted = player.grid
	if grid.cabin_lot.has_area() and _on_porch(grid.cabin_door, true):
		return &"cabin"
	if grid.couple_home.lot.has_area() and _on_porch(grid.couple_home.door_foot(), true, true):
		return &"couple_home"
	if grid.grandmother_home.lot.has_area() and _on_porch(grid.grandmother_home.door, true):
		return &"grandmother_home"
	if grid.woody_lot.has_area() and _on_porch(grid.woody_door, true):
		return &"woody_home"
	if grid.headman_lot.has_area() and _on_porch(grid.headman_door, true):
		var visit = farm.get_node("Headman/Visit")
		if visit.place == visit.Place.HOME:
			return &"headman_home"
	if not shopkeeper_away and grid.shop_bounds.has_area() and _on_porch(grid.shop_door, true):
		return &"shop"
	return &""

func _points_at_door(door: Vector2, house_scale: float, height_scale: float = 0.0, couple := false) -> bool:
	var grid: RefCounted = player.grid
	if not _on_porch(door, false, couple):
		return false
	if not using_mouse():
		return player.facing == Vector2i.UP
	var pixel: Vector2 = Vector2(house_scale, height_scale if height_scale > 0 else house_scale) * (grid.tile_size / 32.0)
	return Rect2(door - Vector2(11, 35) * pixel, Vector2(22, 40) * pixel).has_point(pointer_in_farm())

func _targets_resident(actor: Node2D, aim: Vector2i) -> bool:
	if not _resident_in_reach(actor):
		return false
	var grid: RefCounted = player.grid
	if not using_mouse():
		return aim == grid.cell_at(actor.position)
	var scale_factor: float = grid.tile_size / 32.0
	var body_scale: float = scale_factor * preload("res://features/greeting/resident_body.gd").FIELD_SCALE
	var hitbox := Rect2(actor.position - Vector2(11, 41) * body_scale, Vector2(22, 44) * body_scale)
	return hitbox.has_point(pointer_in_farm())

func field_action(aim: Vector2i, work_cell: Vector2i) -> StringName:
	var grid: RefCounted = player.grid
	var standing: Vector2i = player.occupied_cell()
	if not active():
		if grid.cabin_lot.has_area() and _points_at_door(grid.cabin_door, grid.cabin_scale):
			return &"cabin"
		if _points_at_couple_door():
			return &"couple_home"
		if grid.grandmother_home.lot.has_area() and _points_at_door(grid.grandmother_home.door, 1.0):
			return &"grandmother_home"
		if _points_at_woody_house():
			return &"woody_home"
		if _points_at_home(aim):
			return &"headman_home"
		if _headman_at_farm() and _targets_resident(farm.get_node("Headman"), aim):
			return &"headman"
		if _targets_resident(farm.get_node_or_null("Sundeok"), aim):
			return &"sundeok"
		if _targets_woody(aim):
			return &"woody"
		if using_mouse() and can_talk_to_couple():
			var home = grid.couple_home
			var size: Vector2 = home.SEATED_SIZE * home.pixel
			var seated := Rect2(home.foot - Vector2(size.x * 0.5, size.y), size)
			if seated.has_point(pointer_in_farm()):
				return &"couple"
		var door: Vector2 = grid.shop_door
		var porch := Rect2(door - Vector2(0.48, 0.4) * grid.tile_size, Vector2(0.96, 1.20) * grid.tile_size)
		if not shopkeeper_away and grid.shop_bounds.has_area() and porch.has_point(player.position):
			var unit: float = grid.tile_size * grid.shop_scale
			var entrance := Rect2(door - Vector2(0.43, 1.75) * unit, Vector2(0.86, 2.3) * unit)
			if not using_mouse() or entrance.has_point(pointer_in_farm()):
				return &"shop"
	if grid.is_farmland(standing) or (aim == standing + player.facing and grid.is_farmland(aim)):
		if active():
			return &"place"
		return &"work" if work_cell != work.NO_CELL else &""
	var id: String = player.inventory.selected_id()
	# 장작 받침대는 열지 않고, 도끼 작업 대상으로만 쓴다.
	var stored: bool = grid.has_storage_at(aim) and not grid.blocks.has(aim) and standing.distance_squared_to(aim) == 1 and not grid.crosses_fence(player.position, grid.cell_center(aim))
	var priority_work: bool = grid.forage.has(work_cell) or grid.can_harvest(work_cell) or grid.blocks.has(work_cell)
	if active() and not (stored and id in [Grid.BENCH_ITEM, Grid.Chest.ITEM, Grid.BUNDLE_ITEM]):
		return &"place"
	if stored:
		return &"storage"
	if work_cell != work.NO_CELL and (using_mouse() or work.uses_boundary_target(work_cell) or priority_work or grid.boundary.drops.has(work_cell)):
		return &"work"
	if grid.at_workbench(player.position) and (not using_mouse() or grid.bench_bounds.has_point(pointer_in_farm())):
		return &"bench"
	return &"work" if work_cell != work.NO_CELL else &""

func _input(event: InputEvent) -> void:
	if player.interaction_blocked or not _in_field:
		return
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		_pointer = event.position
		_update_residents()
	elif editing:
		return
	elif event.is_action_pressed("cancel_work") and active():
		_cancelled_item = player.inventory.selected_id()
		work.cancel()
		work.update_target()
		_update_residents()
		preview_cleared.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("rotate_placement") and can_rotate() and work.field_action != &"storage":
		rotation_index = (rotation_index + 1) % 4
		rotated.emit()
		get_viewport().set_input_as_handled()

func confirm() -> void:
	if not active() or not can_preview() or work.is_working():
		return
	var grid: RefCounted = player.grid
	var inventory: RefCounted = player.inventory
	var standing: Vector2i = player.occupied_cell()
	var target := target_cell()
	if inventory.selected_id() == Grid.FENCE_ITEM:
		# 울타리는 설치 작업이 완료될 때 Tilling에서 차감한다.
		work.try_start()
		return
	if not player.stamina.can_afford(player.stamina.PLACE):
		return
	var placed := false
	placing_target = grid.cell_center(target)
	if inventory.selected_id() in Grid.PLOT_ITEMS:
		placed = grid.place_plot_item(target, inventory)
	match inventory.selected_id():
		Grid.BENCH_ITEM:
			placed = grid.place_workbench(target, standing, inventory, rotation_index)
		Grid.Chest.ITEM:
			placed = grid.place_chest(target, standing, inventory, rotation_index)
		Grid.BUNDLE_ITEM:
			placed = grid.place_bundle(target, standing, inventory)
		Grid.BLOCK_ITEM, Grid.CAMPFIRE:
			placed = grid.place_block(target, standing, inventory)
		Grid.SPRINKLER_ITEM:
			var vertex: Vector2i = sprinklers.target_vertex()
			placing_target = Vector2(vertex) * grid.tile_size
			placed = grid.place_sprinkler(vertex, standing, inventory)
	placing_target = Vector2.INF
	if placed:
		player.stamina.spend(player.stamina.PLACE)
