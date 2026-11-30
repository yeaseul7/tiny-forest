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
	var player = scene.get_node("Farm/Player")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	player.set_physics_process(false)
	var farm_view = scene.get_node("Farm/FarmView")
	check(farm_view.bed_rect.size == Vector2i(3, 3), "Default bed is 3 by 3")
	var bed_center_x: float = farm_view.bed_rect.get_center().x * scene.grid.tile_size + scene.grid.tile_size / 2.0
	var north_rails := 0
	var south_rails := 0
	var gate_open := true
	for sprite: Sprite2D in farm_view.get_children():
		if sprite.texture != farm_view.FENCE or sprite.region_rect.position != Vector2.ZERO:
			continue
		if sprite.position.y < player.position.y:
			north_rails += 1
		else:
			south_rails += 1
			if sprite.position.x <= bed_center_x and bed_center_x < sprite.position.x + sprite.region_rect.size.x:
				gate_open = false
	check(north_rails > 0 and south_rails > 0 and gate_open, "낮은 울타리가 밭을 두르고 남쪽 중앙이 열려 있다")
	var path_exit := Vector2i(15, -1)
	check(farm_view.surface_at(path_exit) == 1 and not scene.grid.contains(path_exit), "화면 밖으로 이어지는 흙길은 이동 범위를 넓히지 않는다")
	var bed_count := 0
	for y in range(scene.grid.size.y):
		for x in range(scene.grid.size.x):
			if scene.grid.is_farmland(Vector2i(x, y)):
				bed_count += 1
	check(bed_count == 9, "Exactly nine farmland cells")
	check(scene.grid.can_till(farm_view.bed_rect.position), "Initial farmland is untilled")
	# 연결 타일 검수에 필요한 경작 상태만 fixture로 만든다.
	for y in range(farm_view.bed_rect.position.y, farm_view.bed_rect.end.y):
		for x in range(farm_view.bed_rect.position.x, farm_view.bed_rect.end.x):
			scene.grid.till(Vector2i(x, y))
	check(farm_view.tilled_neighbor_mask(farm_view.bed_rect.position) == 6, "Outer corner connects right and down")
	check(farm_view.tilled_neighbor_mask(farm_view.bed_rect.position + Vector2i.ONE) == 15, "Center connects on all four sides")
	check(visual.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Player nearest filter")
	check(scene.get_node("Farm/FarmView").texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Terrain nearest filter")
	check(visual.scale == Vector2.ONE, "32px native scale")
	check(visual.animation == &"idle_down", "Initial idle animation")
	for entry in [["move_down", "down", Vector2i.DOWN], ["move_left", "left", Vector2i.LEFT],
		["move_right", "right", Vector2i.RIGHT], ["move_up", "up", Vector2i.UP]]:
		player.configure(scene.grid, 5.0, Vector2i(10, 6))
		Input.action_press(entry[0])
		player._physics_process(0.01)
		check(visual.animation == StringName("walk_" + entry[1]), "Directional walk animation")
		check(player.facing == entry[2], "Facing matches movement")
		check(visual.sprite_frames.get_frame_count(visual.animation) == 4, "Four walking frames")
		check(visual.sprite_frames.get_frame_texture(visual.animation, 0).get_size() == Vector2(32, 32), "Frame size")
		check(visual.is_playing(), "Animation is playing")
		var previous := visual.frame
		await create_timer(0.14).timeout
		check(visual.frame != previous, "Engine advances animation frames")
		Input.action_release(entry[0])
		player._physics_process(0.19)
		check(visual.animation == StringName("idle_" + entry[1]), "Stop preserves facing in idle")
		visual.set_frame_and_progress(2, 0.4)
		visual.update_state(player.facing, false, 5.0)
		check(visual.frame == 2 and is_equal_approx(visual.frame_progress, 0.4), "Idle is not restarted each tick")
		check(visual.sprite_frames.get_frame_count(visual.animation) == 4, "Four idle frames")
	player.configure(scene.grid, 2.5, Vector2i.ZERO)
	Input.action_press("move_left")
	player._physics_process(0.01)
	Input.action_release("move_left")
	check(visual.animation == &"idle_left" and not player.is_moving, "Boundary turns without walking in place")
	Input.action_press("move_right")
	player._physics_process(0.01)
	Input.action_release("move_right")
	check(is_equal_approx(visual.speed_scale, 0.5), "Walking tempo follows movement speed")
	scene.free()
	print("Animation checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
