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

func check_village_depth(scene: Node, view: Node2D, player: Node2D) -> void:
	var farm := scene.get_node("Farm")
	var hall = scene.grid.village_hall
	var pixel: float = scene.grid.tile_size / 32.0
	check(farm.y_sort_enabled and view.y_sort_enabled and farm.get_node("SmallHome").y_sort_enabled, "건물과 방문 주민이 발 높이를 공유")
	for id in ["Headman", "Sundeok", "SmallHome", "SmallHome/Woody", "WoodyGuest", "FarmView/Woody", "FarmView/Shopkeeper"]:
		check(farm.get_node(id).z_index == player.z_index, "주인공과 같은 정렬 층 · " + id)
	var house := view.get_node("VillageHall_house") as Sprite2D
	var stop: Vector2 = scene.grid.walk_to(hall.door + Vector2.DOWN * 30 * pixel, hall.door + Vector2.UP * 15 * pixel)
	check(house.position.y < stop.y and house.position.y > hall.door.y - 39 * pixel, "회관 계단까지 다가가도 앞에 서고 뒤로 돌면 가려짐")
	for key in ["house", "jars", "platform"]:
		var part := view.get_node("VillageHall_" + key) as Sprite2D
		var shadow := part.get_node("GroundShadow") as Sprite2D
		var base := part.get_rect().position.y + part.texture.get_image().get_used_rect().end.y
		var contact := shadow.transform * shadow.get_rect()
		check(contact.position.y <= base and contact.end.y >= base, "원화 밑면과 접지 그림자 연결 · " + key)
		check(base >= 0 and part.has_node("SunShadow"), "햇빛 투영 시작점이 원화 아래로 떨어지지 않음 · " + key)
	for side in ["wall_left", "wall_right"]:
		var edge := view.get_node("VillageHall_" + side) as Sprite2D
		var previous := edge
		for i in [1, 2]:
			var next := view.get_node("VillageHall_%s_%d" % [side, i]) as Sprite2D
			var left := previous.transform * previous.get_rect()
			var right := next.transform * next.get_rect()
			check(Vector2(left.end.x, left.position.y).is_equal_approx(right.position), "담장 원화가 틈 없이 연결 · " + side)
			check((previous.position.y > next.position.y) == (side == "wall_left"), "사선 담장 접지선 순서 · " + side)
			previous = next

func check_exteriors(scene: Node, view: Node2D, player: Node2D) -> void:
	var grid = scene.grid
	var doors := {
		"StarterCabin": grid.cabin_door, "HeadmanHouse": grid.headman_door,
		"WoodyHouse": grid.woody_door, "SeedShop": grid.shop_door,
		"CoupleHouse": grid.couple_home.door_foot(), "GrandmotherHouse": grid.grandmother_home.door,
	}
	for key in doors:
		var door: Vector2 = doors[key]
		var stop: Vector2 = grid.walk_to(door + Vector2.DOWN * 17, door + Vector2.UP * 28)
		var body := view.get_node(key) as Sprite2D
		check(body.z_index == player.z_index and door.y - 36 < body.position.y and body.position.y < stop.y, "문턱 앞뒤 정렬 · " + key)
		var contact := body.get_node("GroundShadow") as Sprite2D
		var sun := body.get_node("SunShadow") as Node2D
		check(sun.position.y == contact.position.y and sun.z_index < 0 and contact.z_index < 0, "주춧돌에 이어지는 바닥 그림자 · " + key)
	var kennel := view.get_node("DogHouse") as Sprite2D
	var home = grid.grandmother_home
	var pixel: float = grid.tile_size / 32.0
	check(kennel.position.is_equal_approx(home.origin + home.KENNEL_FOOT * pixel)
			and kennel.position.y > home.door.y
			and kennel.get_node("SunShadow").global_position.is_equal_approx(kennel.global_position),
			"마루와 분리된 개집 밑면에서 정렬하고 그림자를 붙임")
	var kennel_rect := kennel.transform * kennel.get_rect()
	check(kennel_rect.position.y > home.origin.y + 98.5 * pixel and kennel_rect.end.y < home.origin.y + 129 * pixel,
			"개집 지붕과 받침대가 마루와 앞 울타리에 겹치지 않음")
	check(home.dog_foot.x < kennel_rect.position.x and is_equal_approx(home.dog_foot.y, kennel_rect.end.y),
			"뽀삐가 개집 입구를 가리지 않고 물그릇 왼쪽에 앉음")
	for cell in view._trees:
		var tree: Sprite2D = view._trees[cell]
		var contact := tree.get_node("GroundShadow") as Sprite2D
		var rect := contact.transform * contact.get_rect()
		check(tree.position == grid.tree_feet[cell] and tree.z_index == player.z_index and rect.has_point(Vector2.ZERO) and rect.size.x <= tree.region_rect.size.x / 3.0, "줄기 위치와 뿌리 그림자 · %s" % cell)

func check_sites(scene: Node, player: Node2D) -> void:
	var view = scene.field_view
	var grid = scene.grid
	var cell: Vector2i = grid.bed_rect.end + Vector2i.ONE
	var tree: Vector2i = grid.tree_feet.keys().filter(func(c): return grid.tree_at(c).size_class == 2)[0]
	check(view.y_sort_enabled and view.z_index == player.z_index, "생활 시설과 인물의 정렬 층 공유")
	for id in view.Life.ITEMS:
		if view.Life.ITEMS[id].get("kind") != "field" and id != "mulberry":
			continue
		var pos := tree if id in ["treehouse", "sap_tap"] else cell
		var site := {"id": id, "last": 0, "stock": [], "lit": false, "next": 0.0}
		if grid.field_life.Orchard.TREES.has(id):
			site = grid.field_life.Orchard.site_at(id, 0)
		if grid.field_life.Care.handles(id):
			site.planted = 0
		if id == "stall":
			site.stock.append({"id": "spinach"})
		grid.field_life.sites[pos] = site
		view._display_site(grid, scene.inventory, scene.calendar, pos, site)
		var sprite: Sprite2D = view.sprites[pos]
		if id in ["path_stone", "autumn_leaf_pile"]:
			check(sprite.z_index < player.z_index and not sprite.has_node("GroundShadow"), "통행 가능한 바닥 장식은 지면에 고정 · " + id)
		else:
			check(sprite.z_index == player.z_index and sprite.has_node("GroundShadow"), "생활 시설 정렬과 그림자 · " + id)
		if pos == tree:
			check(sprite.position.y > grid.tree_feet[pos].y and sprite.position.y < grid.tree_feet[pos].y + 17, "줄기 앞에 설치하고 지나가는 인물을 가리지 않음 · " + id)
		if id == "stall":
			var icon: Sprite2D = view.sprites[Vector3i(pos.x, pos.y, 0)]
			check(icon.z_index == player.z_index and icon.position.y == sprite.position.y + 1, "좌판 위 상품도 좌판과 함께 가려짐")
		grid.field_life.sites.erase(pos)

func check_interiors(scene: Node) -> void:
	var props := {
		"FirstGreeting/Interior": "Table/Kettle",
		"HUD/GrandmotherRoom": "Table/Guestcup",
		"HUD/CoupleRoom": "Dining/Vase",
		"HUD/WoodyRoom": "Bench/Plan",
		"HUD/ShopRoom": "Counter/Scale",
	}
	for path: String in props:
		var room = scene.get_node(path)
		var group: Node2D = room.furnishings
		var prop: Sprite2D = group.get_node(props[path])
		var base := prop.get_parent() as Sprite2D
		check(group.get_parent() == room.guest.get_parent() and group.y_sort_enabled, "가구와 농부의 접지 정렬 · " + path)
		check(prop.texture != base.texture and base.texture != room.background.texture, "소품·가구·빈 방 원화 분리 · " + path)
		var before := prop.global_position
		base.position.x += 7
		check(prop.global_position.is_equal_approx(before + group.global_transform.x * 7), "가구를 따라가는 상판 소품 · " + path)
		base.position.x -= 7
		var count := 0
		for item: Sprite2D in group.get_children():
			if item.has_meta("footprint"):
				count += 1
				var foot := group.transform * (item.position + Vector2.UP)
				check(not room._can_stand(foot), "가구 바닥 충돌 · " + path + "/" + item.name)
		check(room.furniture.size() == count, "벽걸이와 상판 소품의 추가 충돌 없음 · " + path)
	check(scene.get_node("HUD/CabinRoom").furnishings == null, "건축 전 텐트에 주민 집 가구가 나타나지 않음")

func run() -> void:
	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	check_interiors(scene)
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
			if node.name.begins_with("VillageHall_wall"):
				rect.position -= node.region_rect.position
				rect.size = node.texture.get_size()
			check(node.material.get_shader_parameter("frame_bounds") == Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y), "건물별 조명 영역 일치 · " + node.name)
	check(original_farm.building_material != null and toned.size() == 10 + original_farm.village_hall_parts.size() + 4 and toned.count(original_farm.couple_house) == 5 and toned.has(original_farm.woody_house) and toned.has(original_farm.starter_tent) and toned.has(original_farm.seed_shop) and toned.has(original_farm.headman_house) and toned.has(original_farm.headman_flag), "건물 색 보정은 귀농 부부의 집과 앞·옆 울타리·시작 텐트·상점·우디 집·이장님 댁·마을 깃발에 적용")
	for key: StringName in original_farm.village_hall_parts:
		var part := view.get_node_or_null("VillageHall_" + String(key)) as Sprite2D
		var count := 3 if String(key).begins_with("wall") else 1
		check(part != null and part.texture == original_farm.village_hall_parts[key] and toned.count(part.texture) == count, "회관 원화와 건물 색 보정 " + String(key))
	check_village_depth(scene, view, player)
	check_exteriors(scene, view, player)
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
	check_sites(scene, player)
	scene.free()
	await process_frame
	await create_timer(0.25).timeout
	print("Asset binding checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
