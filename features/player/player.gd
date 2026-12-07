extends Node2D

signal tree_grip_changed(cell: Vector2i, lean: float)

signal tile_changed(cell: Vector2i)

var current_cell: Vector2i:
	get: return occupied_cell()
var is_moving := false
var displayed_foot: Vector2:
	get: return position + $Visual.position
var grid: RefCounted
var tiles_per_second: float
var facing := Vector2i.DOWN
var diagonal_aim := Vector2i.ZERO
var inventory_open := false
var crafting_open := false
var storage_open := false
var shop_open := false
var pest_game_open := false
var greeting_open := false
var interaction_blocked: bool:
	get: return storage_open or inventory_open or shop_open or pest_game_open or crafting_open or greeting_open
var inventory: RefCounted
var placement: Node
var bare_hands_tool: Resource = preload("res://config/bare_hands.tres")
var _gripping_tree := false
var _equipped_id: String = ""

func _ready() -> void:
	$Visual.frame_changed.connect(_sync_held_item)
	$Visual.frame_changed.connect($Tilling.on_work_frame_changed)

func configure(farm_grid: RefCounted, speed: float, start_cell: Vector2i, equipment: Resource = null) -> void:
	assert(speed > 0.0 and farm_grid.contains(start_cell))
	grid = farm_grid
	tiles_per_second = speed
	is_moving = false
	position = grid.cell_center(start_cell)
	diagonal_aim = Vector2i.ZERO
	facing = Vector2i.DOWN
	$Tilling.configure(self, grid, equipment if equipment != null else selected_equipment())
	$Visual.configure_display(grid.tile_size)
	$WorkIndicator.scale = Vector2.ONE * grid.tile_size / 32.0
	refresh_visual()
	tile_changed.emit(current_cell)

func bind_inventory(model: RefCounted, bare_hands: Resource) -> void:
	inventory = model
	bare_hands_tool = bare_hands
	inventory.changed.connect(_sync_equipment)
	_sync_equipment()

func selected_equipment() -> Resource:
	if inventory == null or inventory.selected_id().is_empty():
		return bare_hands_tool
	return inventory.selected_item().tilling_tool

func _sync_equipment() -> void:
	var id: String = inventory.selected_id()
	if id != _equipped_id or $Tilling.tool != selected_equipment():
		if id != _equipped_id:
			$Tilling.cancel()
		$Tilling.set_tool(selected_equipment())
		_equipped_id = id
	refresh_visual()

func input_direction() -> Vector2i:
	if interaction_blocked:
		return Vector2i.ZERO
	var horizontal := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var vertical := int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up"))
	return Vector2i(horizontal, vertical)

func _physics_process(delta: float) -> void:
	if grid == null:
		return
	var direction := input_direction()
	if direction != Vector2i.ZERO:
		if $Tilling.is_working():
			$Tilling.cancel()
		$Tilling.clear_mouse_target()
		diagonal_aim = direction if direction.x != 0 and direction.y != 0 else Vector2i.ZERO
		if diagonal_aim == Vector2i.ZERO:
			facing = direction
		elif Vector2i(direction.x, 0) != facing and Vector2i(0, direction.y) != facing:
			facing = Vector2i(direction.x, 0)
	var before := position
	var previous_cell := occupied_cell()
	position = grid.walk_to(position, position + Vector2(direction).normalized() * tiles_per_second * grid.tile_size * delta)
	is_moving = not position.is_equal_approx(before)
	if occupied_cell() != previous_cell:
		tile_changed.emit(occupied_cell())
	if $Tilling.is_working():
		$Tilling.advance(delta)
	refresh_visual()

func refresh_visual() -> void:
	if grid == null:
		return
	$Tilling.update_target()
	var work = $Tilling
	var prefix: StringName = work.work_animation if work.is_working() else &"hands"
	$Visual.update_state(facing, is_moving, tiles_per_second, work.is_working(), prefix)
	if prefix == &"shake" and grid.tree_feet.has(work.work_cell):
		var lean: float = $Visual.pose_tree_grip(facing, grid.tree_feet[work.work_cell] - position)
		_gripping_tree = true
		tree_grip_changed.emit(work.work_cell, lean)
	elif _gripping_tree:
		_gripping_tree = false
		$Visual.position = Vector2.ZERO
		$Visual.skew = 0.0
		tree_grip_changed.emit(work.work_cell, 0.0)
	$Shadow.position = $Visual.position
	$WorkIndicator.position = $Visual.position + Vector2(0, -42) * $WorkIndicator.scale
	_sync_held_item()
	$HoeDust.sync_working()
	$WorkIndicator.sync_progress(work.is_working(), work.state == work.State.COMPLETED, work.progress)

func _sync_held_item() -> void:
	if grid == null:
		return
	var item: Resource = inventory.selected_item() if inventory != null else null
	if $Tilling.is_working() and $Tilling.active_tool == bare_hands_tool:
		item = null
	$HeldItem.sync_visual(item, facing, is_moving, $Tilling.is_working(), $Visual)

func occupied_cell() -> Vector2i:
	return grid.cell_at(position)
