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
	check(not indicator.visible and not indicator.is_processing(), "대기 중에는 스핀이 숨겨지고 재생하지 않는다")
	check(indicator.position - visual.position == Vector2(0, -46), "작은 스핀은 머리 위에 배치한다")
	check(indicator.DOTS.size() == 8, "스핀은 작은 8개 점으로 표시한다")
	visual.pause()
	visual.frame = 3
	check(not dust.visible, "Idle animation cannot emit dust")
	for entry in [[Vector2i.DOWN, Vector2(5, 7)], [Vector2i.LEFT, Vector2(-16, 5)],
		[Vector2i.RIGHT, Vector2(17, 0)], [Vector2i.UP, Vector2(11, -8)]]:
		player.configure(scene.grid, 5.0, Vector2i(10, 6))
		player.facing = entry[0]
		check(work.try_start(), "Start work for dust verification")
		check(indicator.visible and indicator.is_processing(), "작업 시작 시 스핀을 표시한다")
		indicator._process(0.11)
		check(indicator.spin_frame == 1, "작업 중 스핀이 시계 방향으로 회전한다")
		var progress: float = work.progress
		indicator._process(0.2)
		check(work.progress == progress, "스핀은 실제 작업 시간을 변경하지 않는다")
		visual.pause()
		visual.frame = 2
		check(not dust.visible, "No burst before ground impact")
		visual.frame = 3
		check(dust.visible and dust.is_playing(), "Ground impact starts dust")
		check(dust.position - visual.position == entry[1], "Dust follows directional hoe contact")
		dust.pause()
		dust.frame = 2
		visual.frame = 3
		check(dust.frame == 2, "Same impact frame does not restart dust")
		visual.frame = 4
		visual.frame = 3
		check(dust.frame == 0 and dust.is_playing(), "Next swing restarts one reusable burst")
		check(work.cancel(), "Cancel active operation")
		check(not dust.visible and not dust.is_playing(), "Cancellation clears particles immediately")
		check(not indicator.visible and not indicator.is_processing() and indicator.spin_frame == 0, "취소하면 스핀을 즉시 숨기고 초기화한다")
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
	check(not indicator.visible and not indicator.is_processing(), "완료하면 스핀을 즉시 숨긴다")
	check(scene.grid.surface_at(work.work_cell) == 2, "Work completion still commits soil")
	scene.free()
	print("Work feedback checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
