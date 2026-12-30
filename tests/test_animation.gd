extends SceneTree

var checks := 0
var failures := 0

# 승인한 7인 라인업 정면 시트에서 추출한 원본 RGBA 영역의 SHA-256.
const EYES_SHA256 := "cba09c2de5712dbc610d0902b73e9078098bf91799fc196b7b256d669828a557"
const TIE_SHA256 := "98dd5bf772f61e264f8b6c49b28f69665c157a5f3586e2fd75170fee05342f2d"

func region_digest(region: Image) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(region.get_data())
	return context.finish().hex_encode()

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
	visual.update_state(Vector2i.DOWN, false, 5.0)
	check(visual.animation == &"idle_down" and visual.frame == 3, "정면 정지 시 마지막 대기 프레임 표시")
	check_ground_rest(player, visual)
	check_walk_cycle(visual)
	check_face_alignment(visual.sprite_frames)
	for direction in [&"idle_down", &"walk_down"]:
		for index in visual.sprite_frames.get_frame_count(direction):
			var face := visual.sprite_frames.get_frame_texture(direction, index).get_image()
			var bob := index % 2 if direction == &"walk_down" else 0
			var tie := face.get_region(Rect2i(28, 40 + bob, 4, 5))
			check(region_digest(tie) == TIE_SHA256, "%s %d 노란 고무줄과 머리 끝 일치" % [direction, index])
			if direction == &"idle_down" and index == 1:
				continue # 눈을 감는 프레임
			var actual := face.get_region(Rect2i(17, 24 + bob, 15, 5))
			check(region_digest(actual) == EYES_SHA256, "%s %d 승인 정면과 양쪽 눈 일치" % [direction, index])
	var farm_view = scene.get_node("Farm/FarmView")
	check(farm_view.bed_rect.size == Vector2i(3, 3), "Default bed is 3 by 3")
	check(farm_view.get_children().all(func(node): return not node is Sprite2D or node.texture != farm_view.FENCE or node.has_meta("bench")), "새 게임 화면에 기둥과 난간이 없다")
	check(preload("res://tests/work_fixture.gd").restore_fenced_bed(scene.grid, scene.inventory.catalog), "울타리가 있는 기존 저장 복원")
	var gate: Vector2i = scene.grid.boundary.gate_cell()
	var ring: Rect2i = scene.grid.bed_rect.grow(1)
	var posts := {}
	var rails := {}
	for sprite in farm_view.get_children():
		if not sprite is Sprite2D or sprite.texture != farm_view.FENCE or sprite.has_meta("bench"):
			continue
		var cell: Vector2i = scene.grid.cell_at(sprite.position)
		if sprite.region_rect.position.x >= 16:
			posts[cell] = sprite.region_rect.position.x
		else:
			var direction := Vector2i.RIGHT if sprite.region_rect.position == Vector2.ZERO else Vector2i.DOWN
			rails[Vector3i(cell.x, cell.y, direction.y)] = true
	check(not posts.has(gate), "밭 출입구에 기둥이 없음")
	for cell: Vector2i in scene.grid.boundary.posts:
		var corner := cell.x in [ring.position.x, ring.end.x - 1] and cell.y in [ring.position.y, ring.end.y - 1]
		var column := 48 if cell.distance_squared_to(gate) == 1 else (32 if corner else 16)
		check(posts.get(cell) == column, "밭 둘레의 입구·모서리·일반 기둥 원화 · %s" % cell)
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			check(rails.has(Vector3i(cell.x, cell.y, direction.y)) == scene.grid.boundary.posts.has(cell + direction), "인접 기둥만 난간으로 연결 · %s %s" % [cell, direction])
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		check(not rails.has(Vector3i(gate.x, gate.y, direction.y)), "출입구에서 시작하는 난간이 없음")
	var path_exit: Vector2 = farm_view.get_node("Footpath").points[-1] / scene.grid.tile_size
	check(scene.grid.near_trail(path_exit, 0.1) and scene.grid.contains(Vector2i(path_exit)), "농장 남쪽 오솔길이 탐험 월드의 길로 연결된다")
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
	check(farm_view.bed_neighbor_mask(farm_view.bed_rect.position) == 6, "Outer corner connects right and down")
	check(farm_view.bed_neighbor_mask(farm_view.bed_rect.position + Vector2i.ONE) == 15, "Center connects on all four sides")
	check(visual.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Player nearest filter")
	check(scene.get_node("Farm/FarmView").texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Terrain nearest filter")
	check(visual.scale.is_equal_approx(Vector2.ONE * 0.8) and visual.art.density == 1.5, "원본 밀도 1.5를 유지하고 필드 주인공을 20% 확대")
	var front := visual.sprite_frames.get_frame_texture(&"idle_down", 3).get_image().get_used_rect()
	check(is_equal_approx(front.size.y * visual.scale.y, 44.8), "정면 대기의 실제 표시 높이는 44.8px")
	for room in ["FirstGreeting/Interior", "HUD/CabinRoom", "HUD/ShopRoom", "HUD/WoodyRoom", "HUD/CoupleRoom", "HUD/GrandmotherRoom"]:
		var guest: AnimatedSprite2D = scene.get_node(room + "/Layout/Actors/Guest")
		check(guest.scale.is_equal_approx(Vector2.ONE * 0.57 * 1.2), room + " 실내 주인공도 20% 확대")
		if room in ["FirstGreeting/Interior", "HUD/ShopRoom", "HUD/WoodyRoom"]:
			var host: Sprite2D = scene.get_node(room + "/Layout/Actors/Host")
			var height := host.texture.get_image().get_used_rect().size.y * host.scale.y
			var farmer_height := front.size.y * guest.scale.y
			check(absf(height / farmer_height - 1.0) <= 0.05, room + " 실내 주민과 주인공의 정면 키 차이 5% 이내")
	var cabin = scene.get_node("HUD/CabinRoom")
	check(cabin.resting_guest.scale == cabin.guest.scale, "텐트에서 눕거나 일어날 때 같은 배율")
	check(visual.animation == &"idle_down", "Initial idle animation")
	check((visual.offset / visual.art.density).is_equal_approx(Vector2(0, -20)), "대기·작업은 같은 발 기준점을 사용한다")
	check(player.get_node("Shadow").texture.get_size() / visual.art.shadow_density == Vector2(32, 48), "반투명 발밑 그림자를 별도 스프라이트로 표시한다")
	check(player.get_node("Shadow").scale.is_equal_approx(Vector2.ONE * 1.2), "발밑 그림자도 본체와 같은 비율로 확대")
	check((player.get_node("Shadow").offset / visual.art.shadow_density).is_equal_approx(visual.offset / visual.art.density), "그림자와 본체의 발 기준점이 같다")
	for entry in [["move_down", "down", Vector2i.DOWN], ["move_left", "left", Vector2i.LEFT],
		["move_right", "right", Vector2i.RIGHT], ["move_up", "up", Vector2i.UP]]:
		player.configure(scene.grid, 5.0, scene.grid.bed_rect.get_center())
		Input.action_press(entry[0])
		player._physics_process(0.01)
		check(visual.animation == StringName("walk_" + entry[1]), "Directional walk animation")
		check(player.facing == entry[2], "Facing matches movement")
		check(visual.sprite_frames.get_frame_count(visual.animation) == 4, "Four walking frames")
		check(visual.sprite_frames.get_frame_texture(visual.animation, 0).get_size() / visual.art.density == Vector2(32, 48), "Frame size")
		check(visual.is_playing(), "Animation is playing")
		var previous := visual.frame
		await create_timer(0.14).timeout
		check(visual.frame != previous, "Engine advances animation frames")
		Input.action_release(entry[0])
		player._physics_process(0.19)
		check(visual.animation == StringName("idle_" + entry[1]), "Stop preserves facing in idle")
		var last_pose := visual.sprite_frames.get_frame_count(visual.animation) - 1
		check(visual.frame == last_pose and not visual.is_playing(), "멈추면 해당 방향의 마지막 대기 자세를 표시한다")
		player._physics_process(4.0)
		check(visual.frame == last_pose and not visual.is_playing(), "대기 상태 갱신 후에도 마지막 자세를 유지한다")
	player.configure(scene.grid, 2.5, Vector2i.ZERO)
	Input.action_press("move_left")
	player._physics_process(0.01)
	Input.action_release("move_left")
	check(visual.animation == &"idle_left" and not player.is_moving, "Boundary turns without walking in place")
	Input.action_press("move_right")
	player._physics_process(0.01)
	Input.action_release("move_right")
	check(is_equal_approx(visual.speed_scale, 0.5), "Walking tempo follows movement speed")
	check_ground_frames(visual)
	var held: AnimatedSprite2D = player.get_node("HeldItem")
	for id in ["hoe", "lettuce_seed", "watering_can", "fertilizer"]:
		var item = load("res://config/items/%s.tres" % id)
		for entry in [[Vector2i.DOWN, "down"], [Vector2i.LEFT, "left"], [Vector2i.RIGHT, "right"], [Vector2i.UP, "up"]]:
			for state in ["idle", "walk", "work"]:
				var prefix := "water" if id == "watering_can" else "hoe" if id == "hoe" else "plant"
				var body_state: String = prefix if state == "work" else state
				visual.animation = StringName(body_state + "_" + entry[1])
				if state == "walk" and entry[0] == Vector2i.RIGHT:
					visual.set_frame_and_progress(0, 0.0)
					held.sync_visual(item, entry[0], true, false, visual)
					if id in ["hoe", "watering_can"]:
						check(held.offset == Vector2(16, -34), id + " 오른쪽 첫걸음에서 앞으로 뻗은 손에 정렬")
				visual.set_frame_and_progress(3, 0.5)
				held.sync_visual(item, entry[0], state == "walk", state == "work", visual)
				check(held.animation == StringName(state + "_" + entry[1]), "아이템별 방향·동작 시트를 선택한다")
				check(held.frame == 3 and is_equal_approx(held.frame_progress, 0.5), "도구가 본체 프레임과 진행률을 따른다")
				if id == "watering_can" and state == "work" and entry[0] == Vector2i.UP:
					var grip: Vector2 = Vector2(45, 58) - item.work_foot
					check(held.rotation < 0 and (held.transform * grip).is_equal_approx(visual.position + grip * held.scale), "위쪽 급수는 손잡이 접점을 고정하고 기울인다")
				else:
					check(held.position == visual.position and held.rotation == 0.0, "나머지 도구 자세는 시트 기준점을 유지한다")
				var atlas: AtlasTexture = held.sprite_frames.get_frame_texture(held.animation, 3)
				check((atlas.get_size() * held.scale).is_equal_approx(Vector2(48, 64) * 1.2), "도구도 본체와 함께 20% 확대한다")
				if id == "watering_can":
					var sheet: Texture2D = item.work_texture if state == "work" else item.held_texture
					check(atlas.atlas == sheet and held.scale == visual.scale and held.offset == Vector2(0, -30), "휴대·급수 물뿌리개를 본체와 같은 밀도와 발 기준점으로 정렬한다")
				if id == "hoe":
					var sheet: Texture2D = item.work_texture if state == "work" else item.held_texture
					check(atlas.atlas == sheet and held.scale == visual.scale, "호미는 본체와 같은 밀도의 동작별 시트를 사용한다")
					check(held.offset == Vector2(0, -30), "호미의 모든 방향과 자세는 발 (36,78)을 기준으로 정렬한다")
	scene.free()
	await process_frame
	await create_timer(0.25).timeout
	print("Animation checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)

func check_ground_rest(player: Node2D, visual: AnimatedSprite2D) -> void:
	var frames := visual.sprite_frames
	var foot := player.position
	var offset := visual.offset
	check(frames.get_frame_count(&"sit_ground") == 4 and not frames.get_animation_loop(&"sit_ground"), "양반다리로 앉는 네 자세를 한 번만 재생")
	player.inventory.select_slot(3)
	check(player.sit_on_ground() and visual.animation == &"sit_ground" and visual.is_playing(), "바닥 전용 동작으로 착석 시작")
	for i in 4:
		visual.frame = i
		player.refresh_visual()
		var frame := frames.get_frame_texture(&"sit_ground", i)
		check(frame.get_size() == Vector2(48, 72) and frame.get_image().get_used_rect().end.y == 66, "바닥 휴식 %d번 발선" % i)
		check(visual.frame == i and visual.offset == offset and player.position == foot, "착석 갱신 중 진행 프레임과 발 기준점 유지")
		check(not player.get_node("HeldItem").visible and not player.get_node("FireSeat").visible, "자세 전환 중 손 도구와 그루터기 숨김")
	visual.pause()
	player.refresh_visual()
	check(visual.frame == 3 and not visual.is_playing(), "양반다리 마지막 자세 유지")
	player.stand_up()
	check(visual.get_playing_speed() < 0 and not player.is_seated, "기립 시 즉시 조작을 허용하고 착석 동작 역재생")
	player.is_moving = true
	player.refresh_visual()
	check(visual.animation == &"walk_down" and player.get_node("HeldItem").visible, "기립 중 이동 시 걷기와 도구 즉시 복원")
	player.is_moving = false
	player.inventory.select_slot(0)
	player.refresh_visual()

func check_ground_frames(visual: AnimatedSprite2D) -> void:
	for direction in ["down", "left", "right", "up"]:
		for state in ["idle", "walk", "hands", "hoe", "water", "plant", "harvest", "hoe_harvest"]:
			var name := StringName(state + "_" + direction)
			var foot: Vector2 = visual.art.idle_foot if state in ["idle", "walk"] else visual.art.work_foot
			var frames := visual.sprite_frames
			if state in ["harvest", "hoe_harvest"]:
				check(frames.get_frame_count(name) == 7 and not frames.get_animation_loop(name), "%s 수확 동작 7프레임 한 번 재생" % name)
			for index in frames.get_frame_count(name):
				var drawn := frames.get_frame_texture(name, index).get_image().get_used_rect()
				check(drawn.end.y == int(foot.y), "%s %d번 발선" % [name, index])

func check_face_alignment(frames: SpriteFrames) -> void:
	for action in frames.get_animation_names():
		var parts := String(action).rsplit("_", true, 1)
		var direction := "down" if parts[0] == "sit" else parts[1]
		var idle := frames.get_frame_texture("idle_" + direction, 3)
		var raised := frames.get_frame_texture("hoe_" + direction, 2)
		var eye: Vector2 = idle.get_meta(&"face_anchor")
		var region := Rect2i(Vector2i(eye) - Vector2i(11, 15), Vector2i(22, 21))
		var reference := idle.get_image().get_region(region).get_data()
		for i in frames.get_frame_count(action):
			var pose := frames.get_frame_texture(action, i)
			check(pose.has_meta(&"face_anchor"), "%s %d 프레임별 눈높이" % [action, i])
			# 대기 깜빡임과 양팔이 눈을 가리는 도구 들기는 원래 표정을 유지한다.
			if (action == &"idle_down" and i == 1) or pose == raised:
				continue
			var point: Vector2 = pose.get_meta(&"face_anchor", eye)
			var rect := Rect2i(region.position + Vector2i(point - eye), region.size)
			check(pose.get_image().get_region(rect).get_data() == reference,
				"%s %d 방향별 대기 얼굴과 윤곽 유지" % [action, i])
		if parts[0] in ["hands", "water", "hoe", "plant", "weed_pull"]:
			var start := frames.get_frame_texture(action, 0)
			var finish := frames.get_frame_texture(action, frames.get_frame_count(action) - 1)
			check(start.get_image().get_data() == finish.get_image().get_data(), "%s 준비와 복귀 자세 일치" % action)

func check_walk_cycle(visual: AnimatedSprite2D) -> void:
	var frames := visual.sprite_frames
	visual.update_state(Vector2i.UP, true, 5.0)
	visual.set_frame_and_progress(2, 0.6)
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP]:
		visual.update_state(direction, true, 5.0)
		check(visual.frame == 2 and is_equal_approx(visual.frame_progress, 0.6), "방향 전환 시 보행 박자 유지 · %s" % direction)
		var idle := StringName(String(visual.animation).replace("walk_", "idle_"))
		var still := frames.get_frame_texture(idle, 3).get_image()
		var region := Rect2i(0, 11, 48, 42 if direction == Vector2i.DOWN else 24)
		var reference := still.get_region(region).get_data()
		for i in 4:
			var step := frames.get_frame_texture(visual.animation, i).get_image()
			var aligned := region
			aligned.position.y += i % 2 - int(direction != Vector2i.DOWN)
			check(step.get_region(aligned).get_data() == reference, "%s %d 대기와 보행의 얼굴 및 정면 손 일치" % [visual.animation, i])
			check(step.get_used_rect().end.y == 66, "%s %d 발선 유지" % [visual.animation, i])
	visual.update_state(Vector2i.DOWN, false, 5.0)
