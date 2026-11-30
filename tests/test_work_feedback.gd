extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	scene.inventory.add_item("hoe")
	scene.inventory.assign_slot(0, "hoe")
	var player = scene.get_node("Farm/Player")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var dust: AnimatedSprite2D = player.get_node("HoeDust")
	var indicator = player.get_node("WorkIndicator")
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	check(not dust.visible and not dust.is_playing(), "No dust while idle")
	check(dust.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Dust uses nearest filter")
	check(not dust.sprite_frames.get_animation_loop(&"puff"), "Dust burst is finite")
	var outline: PackedVector2Array = indicator.progress_outline(1.0)
	check(outline.size() == 120, "Complete perimeter")
	check(indicator.progress_outline(0.5).size() == 60, "Half progress covers half perimeter")
	check(indicator.progress_outline(-1.0).is_empty(), "Empty progress is clamped")
	check(indicator.progress_outline(2.0) == outline, "Full progress is clamped")
	check(outline[0] == Vector2(0, -16), "Progress begins at top center")
	var unique := {}
	for index in range(outline.size()):
		var point := outline[index]
		unique[point] = true
		check(point.x >= -16 and point.y >= -16 and point.x <= 14 and point.y <= 14, "Perimeter stays on working tile")
		check(point.distance_to(outline[(index + 1) % outline.size()]) == 1.0, "Perimeter is continuous including closure")
	check(unique.size() == outline.size(), "Perimeter has no duplicate pixels")
	visual.pause()
	visual.frame = 3
	check(not dust.visible, "Idle animation cannot emit dust")
	for entry in [[Vector2i.DOWN, Vector2(11, 5)], [Vector2i.LEFT, Vector2(-12, 5)],
		[Vector2i.RIGHT, Vector2(14, 0)], [Vector2i.UP, Vector2(11, -8)]]:
		player.configure(scene.grid, 5.0, Vector2i(10, 6))
		player.facing = entry[0]
		check(work.try_start(), "Start work for dust verification")
		visual.pause()
		visual.frame = 2
		check(not dust.visible, "No burst before ground impact")
		visual.frame = 3
		check(dust.visible and dust.is_playing(), "Ground impact starts dust")
		check(dust.position == entry[1], "Dust follows directional hoe contact")
		dust.pause()
		dust.frame = 2
		visual.frame = 3
		check(dust.frame == 2, "Same impact frame does not restart dust")
		visual.frame = 4
		visual.frame = 3
		check(dust.frame == 0 and dust.is_playing(), "Next swing restarts one reusable burst")
		check(work.cancel(), "Cancel active operation")
		check(not dust.visible and not dust.is_playing(), "Cancellation clears particles immediately")
		check(indicator.progress_outline(work.progress).is_empty(), "Cancellation resets perimeter")
	work.try_start()
	visual.pause()
	visual.frame = 3
	await create_timer(0.55).timeout
	check(not dust.visible and not dust.is_playing(), "Burst automatically ends")
	check(scene.grid.can_till(player.current_cell), "Visual effects never commit terrain state")
	visual.frame = 4
	visual.frame = 3
	work.cancel()
	await create_timer(0.55).timeout
	check(not dust.visible, "No delayed burst after cancellation")
	work.try_start()
	visual.pause()
	visual.frame = 3
	player._physics_process(1.5)
	check(not work.is_working() and not dust.visible and not dust.is_playing(), "Completion also clears dust")
	check(scene.grid.surface_at(player.current_cell) == 2, "Work completion still commits soil")
	scene.free()
	print("Work feedback checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
