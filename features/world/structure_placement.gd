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
var _cancelled_item := ""
var _in_field := true

func bind_inventory(inventory: RefCounted) -> void:
	inventory.quick_slot_selected.connect(_resume_selection)
	inventory.changed.connect(_check_selection)

func _resume_selection() -> void:
	if not _cancelled_item.is_empty():
		_cancelled_item = ""
		work.update_target()

func _check_selection() -> void:
	if player.inventory.selected_id() != _cancelled_item:
		_cancelled_item = ""

func set_field_visible(enabled: bool) -> void:
	_in_field = enabled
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

func target_cell() -> Vector2i:
	if using_mouse():
		if work.tool != null and work.tool.supported_actions.has("lift_post") and not player.grid.is_farmland(player.occupied_cell()):
			return farm.get_node("FarmView").pick_post_or_cell(pointer_in_farm())
		return player.grid.cell_at(pointer_in_farm())
	return player.occupied_cell() + player.facing

func can_preview() -> bool:
	if not _in_field or player.interaction_blocked or player.is_moving:
		return false
	return not using_mouse() or (get_viewport().get_visible_rect().has_point(_pointer) and get_viewport().gui_get_hovered_control() == null)

func active() -> bool:
	if player.inventory == null or not _in_field or selection_cancelled():
		return false
	var item: Resource = player.inventory.selected_item()
	return item != null and item.placement != null and (item.id != Grid.BENCH_ITEM or not player.grid.bench_bounds.has_area())

func can_rotate() -> bool:
	return active() and player.inventory.selected_item().placement.rotatable

func use_facing() -> void:
	_pointer = Vector2.INF

func field_action(aim: Vector2i, work_cell: Vector2i) -> StringName:
	var grid: RefCounted = player.grid
	var id: String = player.inventory.selected_id()
	if work_cell != work.NO_CELL and work_cell == grid.events.pest_cell:
		return &"pest"
	var stored: bool = grid.has_storage_at(aim) and player.occupied_cell().distance_squared_to(aim) == 1 and not grid.crosses_fence(player.position, grid.cell_center(aim))
	var priority_work: bool = grid.forage.has(work_cell) or grid.can_harvest(work_cell)
	if active() and not (stored and id in [Grid.BENCH_ITEM, Grid.Chest.ITEM, Grid.BUNDLE_ITEM]):
		return &"place"
	if stored:
		return &"storage"
	if work_cell != work.NO_CELL and (using_mouse() or work.uses_boundary_target(work_cell) or priority_work or grid.boundary.drops.has(work_cell)):
		return &"work"
	if grid.at_workbench(player.position) and (not using_mouse() or grid.bench_bounds.has_point(pointer_in_farm())):
		return &"bench"
	if grid.at_shop_door(player.position) and (not using_mouse() or grid.shop_bounds.has_point(pointer_in_farm()) or aim == grid.cell_at(grid.shop_door)):
		return &"shop"
	return &"work" if work_cell != work.NO_CELL else &""

func _input(event: InputEvent) -> void:
	if player.interaction_blocked or not _in_field:
		return
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		_pointer = event.position
	elif event.is_action_pressed("cancel_work") and active():
		_cancelled_item = player.inventory.selected_id()
		work.cancel()
		work.update_target()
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
	match inventory.selected_id():
		Grid.BENCH_ITEM:
			grid.place_workbench(target, standing, inventory, rotation_index)
		Grid.Chest.ITEM:
			grid.place_chest(target, standing, inventory)
		Grid.BUNDLE_ITEM:
			grid.place_bundle(target, standing, inventory)
		Grid.SPRINKLER_ITEM:
			grid.place_sprinkler(sprinklers.target_vertex(), standing, inventory)
		Grid.FENCE_ITEM:
			work.try_start()
