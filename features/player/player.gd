extends Node2D

signal tile_changed(cell: Vector2i)

var current_cell := Vector2i.ZERO
var target_cell := Vector2i.ZERO
var is_moving := false
var grid: RefCounted
var tiles_per_second: float
var facing := Vector2i.DOWN
var inventory_open := false
var inventory: RefCounted
var _bare_hands: Resource = preload("res://config/bare_hands.tres")
var _equipped_id: String = ""

func _ready() -> void:
	$Visual.frame_changed.connect(_sync_held_item)

func configure(farm_grid: RefCounted, speed: float, start_cell: Vector2i, equipment: Resource = null) -> void:
	assert(speed > 0.0 and farm_grid.contains(start_cell))
	grid = farm_grid
	tiles_per_second = speed
	current_cell = start_cell
	target_cell = start_cell
	is_moving = false
	position = grid.cell_center(start_cell)
	facing = Vector2i.DOWN
	$Tilling.configure(self, grid, equipment if equipment != null else selected_equipment())
	$Visual.scale = Vector2.ONE * grid.tile_size / 32.0
	$WorkIndicator.scale = $Visual.scale
	refresh_visual()
	tile_changed.emit(current_cell)

func bind_inventory(model: RefCounted, bare_hands: Resource) -> void:
	inventory = model
	_bare_hands = bare_hands
	inventory.changed.connect(_sync_equipment)
	_sync_equipment()

func selected_equipment() -> Resource:
	if inventory == null or inventory.selected_id().is_empty():
		return _bare_hands
	return inventory.selected_item().tilling_tool

func _sync_equipment() -> void:
	var id: String = inventory.selected_id()
	if id != _equipped_id or $Tilling.tool != selected_equipment():
		$Tilling.set_tool(selected_equipment())
		_equipped_id = id
	refresh_visual()

func input_direction() -> Vector2i:
	if inventory_open:
		return Vector2i.ZERO
	var horizontal := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var vertical := int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up"))
	if horizontal != 0:
		return Vector2i(horizontal, 0)
	return Vector2i(0, vertical)

func _physics_process(delta: float) -> void:
	if $Tilling.is_working():
		$Tilling.advance(delta)
	else:
		_advance_movement(delta)
	refresh_visual()

func refresh_visual() -> void:
	var work = $Tilling
	var prefix: StringName = work.work_animation if work.is_working() else &"hands"
	$Visual.update_state(facing, is_moving, tiles_per_second, work.is_working(), prefix)
	_sync_held_item()
	$HoeDust.sync_working()
	$WorkIndicator.queue_redraw()

func _sync_held_item() -> void:
	if grid == null:
		return
	$HeldItem.sync_visual(inventory.selected_item() if inventory != null else null, facing, is_moving, $Tilling.is_working(), $Visual)

func _advance_movement(delta: float) -> void:
	if grid == null:
		return
	# Carry remaining time across tiles so movement speed is independent of frame rate.
	var remaining_distance: float = tiles_per_second * grid.tile_size * delta
	while remaining_distance > 0.0:
		if not is_moving:
			var direction := input_direction()
			var next_cell := current_cell + direction
			if direction == Vector2i.ZERO:
				return
			facing = direction
			if not grid.contains(next_cell):
				return
			target_cell = next_cell
			is_moving = true
		var destination: Vector2 = grid.cell_center(target_cell)
		var distance := position.distance_to(destination)
		if remaining_distance < distance:
			position = position.move_toward(destination, remaining_distance)
			return
		position = destination
		remaining_distance -= distance
		current_cell = target_cell
		is_moving = false
		tile_changed.emit(current_cell)

func occupied_cell() -> Vector2i:
	return grid.cell_at(position)
