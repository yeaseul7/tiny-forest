extends SceneTree

var checks := 0
var failures := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	player.set_physics_process(false)
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var cell: Vector2i = player.current_cell
	for id in ["hoe", "lettuce_seed", "watering_can", "fertilizer", "iron_hoe", "pitchfork", "wheel_hoe"]:
		var item = scene.inventory.catalog[id]
		check(item.sprite_frames != null, "아이템은 외부 SpriteFrames를 참조한다")
		for working in [false, true]:
			visual.animation = &"hoe_down" if working else &"idle_down"
			visual.frame = 0
			var held = player.get_node("HeldItem")
			held.sync_visual(item, Vector2i.DOWN, false, working, visual)
			var texture: Texture2D = held.sprite_frames.get_frame_texture(held.animation, 0)
			var foot: Vector2 = item.work_foot if working else item.held_foot
			check(foot.x >= 0 and foot.y >= 0 and foot.x <= texture.get_width() and foot.y <= texture.get_height(), "손 아이템 기준점이 원본 프레임 안에 있다")
			var expected_grip := Vector2.ZERO
			if id not in ["hoe", "watering_can"]:
				var art: Resource = visual.get("art")
				var shifts: PackedVector2Array = art.work_grip_shifts[&"hoe"] if working else art.carry_grip_shifts
				expected_grip = shifts[0] * (player.grid.tile_size / 32.0) * 1.2
			var grip: Vector2 = (held.offset - texture.get_size() / 2.0 + foot) * held.scale
			check(grip.is_equal_approx(expected_grip), "원본 크기와 관계없이 도구의 손 접점은 논리 픽셀 기준을 따른다")
	var art = scene.get_node("Farm/FarmView").art.duplicate()
	art.terrain_density = 2.0
	check(art.source_region(art.terrain, Rect2(32, 64, 32, 32)) == Rect2(64, 128, 64, 64), "지형의 2배 원본 좌표와 논리 타일을 분리한다")
	art.structure_density = 3.0
	check(art.source_region(art.fence, Rect2(48, 20, 16, 24)) == Rect2(144, 60, 48, 72), "울타리 원본 크기는 충돌 좌표와 독립적이다")
	check(player.current_cell == cell and not player.is_moving, "그래픽 설정 검증으로 이동 상태가 바뀌지 않는다")
	var ui = scene.get_node("HUD/Inventory")
	var skin := Theme.new()
	var png_style := StyleBoxTexture.new()
	# 기존 PNG 참조로 연결 경로만 검증한다. 새 그림을 만들거나 게임 스킨으로 저장하지 않는다.
	png_style.texture = scene.inventory.catalog["lettuce_seed"].icon
	skin.set_stylebox(&"slot_normal", &"FarmUI", png_style)
	ui.png_skin = skin
	ui.set_inventory_open(true)
	check(ui.quick_slots[1].get_node("Socket").texture == png_style.texture and ui.quick_slots[1].get_node("Socket").visible, "가방에서 지정한 PNG 스킨을 표시한다")
	check(ui.quick_slots[0].get_node("ThinSocket").visible, "미지정 상태는 가방의 기본 얇은 테두리를 사용한다")
	scene.free()
	print("에셋 교체·접지 검증: %d개, 실패: %d" % [checks, failures])
	quit(1 if failures else 0)
