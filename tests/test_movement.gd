extends SceneTree

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const MainScene = preload("res://game/main.tscn")
var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func release_input() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(action)

func run() -> void:
	var scene = MainScene.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var grid = scene.grid
	check(grid.size == Vector2i(20, 12), "Default farm dimensions")
	check(player.current_cell == Vector2i(10, 6), "Spawn at farm center")
	for y in range(grid.size.y):
		for x in range(grid.size.x):
			var cell := Vector2i(x, y)
			check(grid.cell_at(grid.cell_center(cell)) == cell, "Cell center round trip")
	check(not grid.contains(Vector2i(-1, 0)), "Negative x boundary")
	check(not grid.contains(Vector2i(0, -1)), "Negative y boundary")
	check(not grid.contains(Vector2i(20, 0)), "Positive x boundary")
	check(not grid.contains(Vector2i(0, 12)), "Positive y boundary")
	check(grid.cell_at(Vector2(-0.1, -0.1)) == Vector2i(-1, -1), "Negative coordinates use floor")

	Input.action_press("move_right")
	player._physics_process(0.05)
	check(player.position.is_equal_approx(grid.cell_center(Vector2i(10, 6)) + Vector2(grid.tile_size * 0.25, 0)), "Smooth movement before tile center")
	check(player.current_cell == Vector2i(10, 6) and player.is_moving, "Committed tile stays until arrival")
	Input.action_release("move_right")
	player._physics_process(0.15)
	check(player.current_cell == Vector2i(11, 6), "Key release completes exactly one tile")
	check(player.position == grid.cell_center(player.current_cell), "Exact center on arrival")
	player._physics_process(1.0)
	check(player.current_cell == Vector2i(11, 6), "No movement without input")

	for entry in [["move_left", Vector2i.LEFT], ["move_right", Vector2i.RIGHT], ["move_up", Vector2i.UP], ["move_down", Vector2i.DOWN]]:
		var start: Vector2i = player.current_cell
		Input.action_press(entry[0])
		player._physics_process(0.2)
		release_input()
		check(player.current_cell == start + entry[1], "Four directional single tile movement")

	player.configure(grid, 5.0, Vector2i(5, 5))
	Input.action_press("move_right")
	Input.action_press("move_up")
	check(player.input_direction() == Vector2i.RIGHT, "Diagonal input chooses horizontal")
	player._physics_process(0.6)
	check(player.current_cell == Vector2i(8, 5), "Held input moves three tiles without diagonal")
	Input.action_release("move_right")
	player._physics_process(0.2)
	check(player.current_cell == Vector2i(8, 4), "Direction changes at tile center")
	Input.action_press("move_down")
	check(player.input_direction() == Vector2i.ZERO, "Opposite keys cancel")
	release_input()

	for entry in [[Vector2i.ZERO, "move_left"], [Vector2i.ZERO, "move_up"], [Vector2i(19, 11), "move_right"], [Vector2i(19, 11), "move_down"]]:
		player.configure(grid, 5.0, entry[0])
		Input.action_press(entry[1])
		player._physics_process(2.0)
		release_input()
		check(player.current_cell == entry[0] and not player.is_moving, "Blocked at farm edge")
		check(player.position == grid.cell_center(entry[0]), "Boundary keeps exact position")

	player.configure(grid, 5.0, Vector2i.ZERO)
	Input.action_press("move_right")
	for frame in range(60):
		player._physics_process(1.0 / 60.0)
		check(player.occupied_cell() == grid.cell_at(player.position), "Physical tile matches current position")
	check(player.current_cell == Vector2i(5, 0), "60 FPS movement speed")
	release_input()

	for action in ["move_left", "move_right", "move_up", "move_down"]:
		var bindings := InputMap.action_get_events(action)
		check(bindings.size() == 2, "Each direction binds letter and arrow key")
		for binding in bindings:
			var event := InputEventKey.new()
			event.physical_keycode = binding.physical_keycode
			event.pressed = true
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(Input.is_action_pressed(action), "Physical key activates direction")
			event = event.duplicate()
			event.pressed = false
			Input.parse_input_event(event)
			Input.flush_buffered_events()
			check(not Input.is_action_pressed(action), "Physical key release")

	scene.free()
	var resized = MainScene.instantiate()
	resized.settings = load("res://config/default_settings.tres").duplicate()
	resized.settings.farm_width = 3
	resized.settings.farm_height = 2
	resized.settings.tile_size = 24
	resized.settings.tiles_per_second = 2.0
	root.add_child(resized)
	resized.set_process(false)
	var other = resized.get_node("Farm/Player")
	other.set_physics_process(false)
	check(resized.grid.size == Vector2i(3, 2), "Custom dimensions reach main scene")
	check(other.position == Vector2(36, 36), "Custom tile size and spawn")
	Input.action_press("move_left")
	other._physics_process(0.5)
	release_input()
	check(other.current_cell == Vector2i(0, 1), "Custom movement speed")
	resized.free()
	print("Movement checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
