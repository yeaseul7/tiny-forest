extends SceneTree

var failures := 0
var checks := 0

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
	player.set_physics_process(false)
	var view = scene.get_node("Farm/FarmView")
	var visual = player.get_node("Visual")
	var cell: Vector2i = player.current_cell
	var bounds: Rect2 = scene.grid.fence_rect()
	scene.grid.till(cell)
	scene.grid.water(cell)
	scene.grid.fertilize(cell)
	scene.grid.plant(cell, "lettuce_seed")
	# 새 이미지를 생성하지 않고 표시 메타데이터만 독립 교체한다.
	var original_art: Resource = visual.art
	var original_scale: Vector2 = visual.scale
	var original_offset: Vector2 = visual.offset
	visual.art = original_art.duplicate()
	visual.art.density = 2.0
	visual.art.idle_foot *= 2.0
	visual.art.work_foot *= 2.0
	visual.configure_display(scene.grid.tile_size)
	check(visual.scale.is_equal_approx(Vector2.ONE * 0.6), "원본 밀도 2에서도 주인공 20% 확대 유지")
	check(player.current_cell == cell and player.position == scene.grid.cell_center(cell), "표시 크기와 이동 좌표는 독립")
	visual.art = original_art
	visual.configure_display(scene.grid.tile_size)
	check(visual.scale.is_equal_approx(original_scale) and visual.offset.is_equal_approx(original_offset), "기존 본체 규격 복구")
	var original_farm: Resource = view.art
	var light := preload("res://features/farm/object_light.gd")
	var sample := Sprite2D.new()
	var tree_bounds := Rect2(-48, -102, 96, 112)
	light.apply(sample, tree_bounds)
	var tree_light := sample.material as ShaderMaterial
	light.apply(sample, Rect2(-16, -16, 32, 32))
	check(sample.material != tree_light and tree_light.get_shader_parameter("frame_bounds") == Vector4(-48, -102, 96, 112), "다른 규격의 재질을 적용해도 나무 조명 기준점 유지")
	light.apply(sample, tree_bounds)
	check(sample.material == tree_light, "규격이 같은 나무는 WebGL 인스턴스 변수 없이 조명 재질 재사용")
	sample.free()
	var toned: Array[Texture2D] = []
	for node in view.get_children():
		if node is Sprite2D and node.material is ShaderMaterial and node.material.shader == original_farm.building_material.shader:
			toned.append(node.texture)
			var rect: Rect2 = node.get_rect()
			check(node.material.get_shader_parameter("frame_bounds") == Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y), "건물별 조명 영역 일치 · " + node.name)
	check(original_farm.building_material != null and toned.size() == 8 + original_farm.village_hall_parts.size() and toned.count(original_farm.couple_house) == 3 and toned.has(original_farm.woody_house) and toned.has(original_farm.starter_tent) and toned.has(original_farm.seed_shop) and toned.has(original_farm.headman_house) and toned.has(original_farm.headman_flag), "건물 색 보정은 귀농 부부의 집과 앞 울타리·시작 텐트·상점·우디 집·이장님 댁·마을 깃발에 적용")
	for key: StringName in original_farm.village_hall_parts:
		var part := view.get_node_or_null("VillageHall_" + String(key)) as Sprite2D
		check(part != null and part.texture == original_farm.village_hall_parts[key] and toned.count(part.texture) == 1, "회관 독립 원화와 건물 색 보정 " + String(key))
	view.art = original_farm.duplicate()
	view.art.terrain_density = 2.0
	view.art.structure_density = 3.0
	var region := Rect2(32, 64, 32, 32)
	check(view.art.source_region(view.TILLED, region) == Rect2(64, 128, 64, 64), "지형의 원본 영역만 배율 변환")
	check(view.art.source_region(view.FENCE, Rect2(16, 20, 16, 24)) == Rect2(48, 60, 48, 72), "구조물은 지형과 독립 밀도")
	var crop: Resource = scene.grid.planted_crop(cell)
	check(scene.grid.visual_stage(cell) == crop.Stage.SOWN and crop.stages.get_width() >= crop.stages.get_height() * (crop.Stage.MATURE + 1), "젖은 밭도 작물 성장 시트의 첫 칸에서 파종 표시 시작")
	view.art = original_farm
	check(scene.grid.fence_rect() == bounds, "PNG 표시 설정은 충돌 경계를 변경하지 않음")
	check(scene.grid.is_watered(cell) and scene.grid.is_fertilized(cell) and scene.grid.planted_seed(cell) == "lettuce_seed", "표시 설정 교체는 물·비료·파종 상태를 보존")
	for id in ["hoe", "lettuce_seed", "watering_can", "fertilizer", "iron_hoe", "pitchfork", "wheel_hoe"]:
		var item = load("res://config/items/%s.tres" % id)
		check(item.sprite_frames != null, "아이템별 SpriteFrames: " + id)
		for direction in ["down", "left", "right", "up"]:
			for state in ["idle", "walk", "work"]:
				var name := StringName(state + "_" + direction)
				check(item.sprite_frames.has_animation(name), "방향·상태 납품: " + String(name))
				check(item.sprite_frames.get_frame_count(name) == (6 if state == "work" else 4), "본체와 도구 프레임 동기화")
	for item: Resource in scene.inventory.catalog.values():
		if item.kind not in [item.Kind.SEED, item.Kind.FERTILIZER]:
			continue
		var frames: SpriteFrames = item.sprite_frames
		var ready := frames != null and frames.get_frame_count(&"idle_down") > 0 and frames.get_frame_count(&"work_down") > 0
		check(ready, item.id + " 휴대·작업 프레임 연결")
		if ready:
			var held := frames.get_frame_texture(&"idle_down", 0) as AtlasTexture
			var work := frames.get_frame_texture(&"work_down", 0) as AtlasTexture
			check(held != null and held.atlas != null and work != null and work.atlas != null and work.atlas == item.work_texture, item.id + " 휴대·작업 원화 연결")
	print("Asset binding checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
