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
	var held: AnimatedSprite2D = player.get_node("HeldItem")
	var dust: AnimatedSprite2D = player.get_node("HoeDust")
	var indicator = player.get_node("WorkIndicator")
	var work = player.get_node("Tilling")
	player.set_physics_process(false)
	check(not dust.visible and not dust.is_playing(), "No dust while idle")
	check(dust.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Dust uses nearest filter")
	check(not dust.sprite_frames.get_animation_loop(&"puff"), "Dust burst is finite")
	check(not indicator.visible and not indicator.is_processing(), "대기 중에는 게이지가 숨겨지고 재생하지 않는다")
	check(indicator.position - visual.position == Vector2(0, -42), "작업 게이지는 머리 위에 배치한다")
	var meter: ProgressBar = indicator.get_node("%Meter")
	check(indicator.get_node("Frame").size == Vector2(22, 6), "머리 위 22×6 논리 픽셀")
	visual.pause()
	visual.frame = 3
	check(not dust.visible, "Idle animation cannot emit dust")
	for entry in [[Vector2i.DOWN, Vector2(5, 7)], [Vector2i.LEFT, Vector2(-16, 5)],
		[Vector2i.RIGHT, Vector2(17, 0)], [Vector2i.UP, Vector2(11, -8)]]:
		player.configure(scene.grid, 5.0, scene.grid.bed_rect.get_center())
		player.facing = entry[0]
		check(work.try_start(), "Start work for dust verification")
		check(indicator.visible and meter.value == 0.0, "시작하면 빈 게이지 표시")
		player._physics_process(0.75)
		check(meter.value == 0.5 and meter.value == work.progress, "호미 0.75초에 절반")
		check(not indicator.is_processing(), "진행률은 작업의 시간만 사용한다")
		visual.pause()
		visual.frame = 2
		check(not dust.visible, "No burst before ground impact")
		visual.frame = 3
		check(dust.visible and dust.is_playing(), "Ground impact starts dust")
		check(dust.position - visual.position == entry[1], "Dust follows directional hoe contact")
		var strike := held.sprite_frames.get_frame_texture(held.animation, held.frame).get_image()
		var blade_tip := Vector2i(((dust.position - held.position) / held.scale - held.offset + Vector2(strike.get_size()) / 2.0).floor())
		var contact_pixels := strike.get_region(Rect2i(blade_tip - Vector2i.ONE, Vector2i(3, 3)))
		check(contact_pixels.get_used_rect().has_area(), "타격 시 호미날의 불투명 픽셀이 먼지 접점에 닿는다")
		dust.pause()
		dust.frame = 2
		visual.frame = 3
		check(dust.frame == 2, "Same impact frame does not restart dust")
		visual.frame = 4
		visual.frame = 3
		check(dust.frame == 0 and dust.is_playing(), "Next swing restarts one reusable burst")
		check(work.cancel(), "Cancel active operation")
		check(not dust.visible and not dust.is_playing(), "Cancellation clears particles immediately")
		check(not indicator.visible and not indicator.is_processing() and meter.value == 0.0, "취소하면 게이지를 즉시 숨기고 초기화한다")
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
	check(indicator.visible and meter.value == 1.0 and meter.theme_type_variation == &"WorkGaugeComplete", "완료하면 꽉 찬 금색 게이지 표시")
	await create_timer(0.3).timeout
	player.refresh_visual()
	check(not indicator.visible and not indicator.is_processing(), "완료 효과는 한 번만 재생한다")
	check(scene.grid.surface_at(work.work_cell) == 2, "Work completion still commits soil")
	scene.free()
	print("Work feedback checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
