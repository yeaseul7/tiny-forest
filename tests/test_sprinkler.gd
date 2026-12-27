extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Grid := preload("res://features/farm/farm_grid.gd")
const Fixture := preload("res://tests/work_fixture.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)

func click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func capture(label: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--capture-dir":
		return
	await process_frame
	RenderingServer.force_draw(false)
	check(root.get_texture().get_image().save_png(args[1].path_join(label + ".png")) == OK, label + " 실행 화면 기록")

func run() -> void:
	root.size = Vector2i(704, 448)
	var temporary := FileAccess.create_temp(FileAccess.READ_WRITE, "tiny-forest-sprinkler")
	var save_path := temporary.get_path_absolute() + ".save"
	var game = MAIN.instantiate()
	game.save_path = save_path
	game.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	game.grid.events.draw = func(): return 100
	await process_frame
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var world = game.get_node("Farm/Sprinklers")
	var shop = game.get_node("HUD/SeedShop")
	var id: String = grid.SPRINKLER_ITEM
	inv.money = 900
	inv.progression.restore({"levels": {"farming": 3}})
	check(not inv.can_purchase(id), "농사 Lv.3에는 구매 불가")
	var vertex: Vector2i = grid.bed_rect.position + Vector2i.ONE
	var corner: Vector2i = vertex - Vector2i.ONE
	inv.add_item(id)
	inv.assign_slot(0, id)
	check(not grid.place_sprinkler(vertex, corner, inv) and inv.quantity(id) == 1, "레벨 미달 설치 차단과 수량 보존")
	tap(KEY_4)
	inv.progression.restore({"levels": {"installation": 2}})
	check(not inv.can_purchase(id), "설치 레벨만으로 새로 해금되지 않음")
	var legacy: Dictionary = inv.progression.snapshot()
	legacy.erase("sprinkler_access")
	legacy.levels.installation = 2
	inv.progression.restore(legacy)
	check(inv.can_purchase(id), "기존 저장의 구매 자격 보존")
	inv.progression.restore({"levels": {"farming": 4}})
	check(inv.can_purchase(id) and inv.unlock_names("farming", 4).has("스프링클러"), "농사 Lv.4 상점·숙련도 보상 해금")

	# 상점 실내를 지나 계산대에서 거래한다.
	await Fixture.visit_shop(game)
	check(shop.visible, "상점 실내를 지나 계산대 대화 열기")
	click(shop.get_node("%BuyMenu"))
	await process_frame
	click(shop.categories.get_child(4))
	await process_frame
	shop.catalog_view.get_node("%ListScroll").ensure_control_visible(shop.slots[id])
	await process_frame
	click(shop.slots[id])
	check(shop.detail_view.get_node("%DetailName").text == inv.catalog[id].display_name and not shop.controls.get_node("%Submit").disabled, "상점 설치물 탭에서 이름과 구매 버튼 표시")
	var slot: Button = shop.slots[id]
	var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
	check(tip.find_children("*", "Label", true, false).any(func(label): return label.text.contains("2×2")), "스프링클러 툴팁에 급수 범위 유지")
	tip.free()
	click(shop.controls.get_node("%Submit"))
	check(inv.money == 600 and inv.quantity(id) == 2, "상점 버튼으로 300원 결제")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.85).timeout
	await Fixture.leave_shop_room(game)
	tap(KEY_1)

	var outside: Vector2i = vertex + Vector2i.RIGHT
	grid.till(outside)
	grid.till(corner)
	grid.plant(corner, "chives_seed")
	for offset: Vector2i in [Vector2i.UP, Vector2i.LEFT]:
		var cell := vertex + offset
		grid.till(cell)
		grid.plant(cell, "lettuce_seed")
		grid.water(cell)
	grid.till(vertex)
	grid.plant(vertex, "chives_seed")
	grid.water(vertex)
	grid.advance_growth(90.0)
	grid.harvest(vertex)
	grid.fertilize(corner)
	var prior_count: int = inv.progression.history.count("harvest")
	player.position = grid.cell_center(corner) + Vector2(-5, -4)
	Fixture.point_at(game, Vector2(vertex) * grid.tile_size)
	await process_frame
	await process_frame
	check(world.target_vertex() == vertex and world.guide.visible and world.guide.allowed, "가까운 교차점의 2×2 설치 미리보기")
	check(world.guide.bounds.size == Vector2.ONE * grid.tile_size * 2, "미리보기 크기와 급수 범위 일치")
	tap(KEY_I)
	tap(KEY_SPACE)
	check(grid.sprinklers.is_empty(), "가방 열린 중 설치 차단")
	tap(KEY_ESCAPE)
	player.position = grid.cell_center(grid.bed_rect.position - Vector2i.ONE)
	Fixture.point_at(game, Vector2(grid.bed_rect.position) * grid.tile_size)
	tap(KEY_SPACE)
	check(grid.sprinklers.is_empty() and inv.quantity(id) == 2, "밭 네 칸에 맞닿지 않은 꼭짓점은 설치 실패와 아이템 보존")
	Fixture.point_at(game, Vector2(vertex) * grid.tile_size)
	await process_frame
	await capture("placement")
	tap(KEY_SPACE)
	check(grid.sprinklers.has(vertex) and inv.quantity(id) == 1, "밭 밖에서 유효한 교차점을 가리켜 Space로 설치하고 한 개 소비")
	if not world.heads.has(vertex):
		game.free()
		quit(1)
		return
	check(world.heads[vertex].position == Vector2(vertex) * grid.tile_size, "설치 노즐이 실제 격자 꼭짓점에 놓임")
	check(grid.is_watered(corner) and grid.is_fertilized(corner) and not grid.is_watered(outside) and grid.is_watered(vertex), "범위 안 경작지만 급수하고 비료 유지")
	tap(KEY_SPACE)
	check(grid.sprinklers.size() == 1 and inv.quantity(id) == 1, "같은 교차점 중복 설치 차단")
	tap(KEY_4)
	var head = world.heads[vertex]
	check(head.spray.is_playing() and head.spray.sprite_frames.get_animation_loop(&"spray"), "설치한 노즐에서 물살 프레임 반복")
	await check_visible_rotation(head, player, grid)
	grid.advance_growth(90)
	check(grid.can_harvest(corner) and grid.harvest(corner) and grid.harvest_count(corner) == 1 and grid.is_watered(corner), "반복 수확 직후 자동 재급수")
	check(not grid.is_fertilized(corner), "재급수 때 소비된 비료 복원 방지")
	grid.advance_growth(35)
	check(grid.can_harvest(corner) and grid.harvest(corner), "두 번째 수확")
	grid.advance_growth(35)
	check(grid.harvest(corner) and grid.can_plant(corner) and grid.is_watered(corner), "마지막 수확 뒤 빈 경작지 재급수")
	check(inv.progression.history.count("harvest") == prior_count, "자동 급수에 추가 농사 행동 기록 없음")
	tap(KEY_1)
	player.position = grid.cell_center(outside) + Vector2.UP * 6
	Fixture.point_at(game, Vector2(outside) * grid.tile_size)
	tap(KEY_SPACE)
	check(grid.sprinklers.size() == 2 and grid.is_watered(outside) and inv.quantity(id) == 0, "겹치는 이웃 교차점 설치와 새 범위 급수")
	var later := outside + Vector2i.UP
	check(not grid.is_watered(later) and grid.till(later) and grid.is_watered(later) and grid.plant(later, "chives_seed"), "미경작 칸도 추후 경작하면 자동 급수·파종 가능")
	check_save(grid, inv)
	check_all_intersections(grid, inv)
	check(game._save_game(), "실제 저장 파일 기록")
	var reopened = MAIN.instantiate()
	reopened.save_path = save_path
	reopened.legacy_calendar_path = save_path + ".legacy"
	change_scene_to_node(reopened)
	await scene_changed
	check(reopened.grid.sprinklers.size() == 2 and reopened.get_node("Farm/Sprinklers").heads.size() == 2 and reopened.inventory.quantity(id) == 0, "게임 재시작 후 두 노즐 복원과 설치품 차감 유지")
	await create_timer(0.25).timeout
	for restored in reopened.get_node("Farm/Sprinklers").heads.values():
		check(restored.visible and restored.spray.is_playing() and restored.spray.rotation > 0.0, "재접속 후 화면 안의 각 노즐이 급수 입력 없이 회전")
	check(reopened.grid.harvest(vertex) and reopened.grid.is_watered(vertex), "재접속한 농장에서 후속 급수")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	await create_timer(0.15).timeout
	print("농사 Lv.4 스프링클러 · %d건 검증 · 실패 %d건" % [checks, failures])
	quit(1 if failures else 0)

func check_visible_rotation(head: Sprite2D, player: Node2D, grid: RefCounted) -> void:
	var spray: AnimatedSprite2D = head.get_node("Outlet/Spray")
	var origin := spray.global_position
	var previous := spray.rotation
	var swept := 0.0
	var loop_count := [0]
	spray.animation_looped.connect(func(): loop_count[0] += 1)
	for step in 12:
		await create_timer(0.23).timeout
		var turn := angle_difference(previous, spray.rotation)
		check(turn > 0.0, "젖은 밭에서도 물살이 시계 방향으로 계속 회전")
		swept += turn
		previous = spray.rotation
		if step == 1:
			await capture("spraying")
		elif step == 7:
			await capture("rotating")
	check(swept > TAU and loop_count[0] > 1 and spray.global_position.is_equal_approx(origin), "분사구를 고정한 채 한 바퀴 이상 회전하고 물방울 프레임 반복")
	var standing := player.position
	player.position = grid.cell_center(Vector2i.ONE)
	await create_timer(0.25).timeout
	var stopped := spray.rotation
	var frame := spray.frame
	var progress := spray.frame_progress
	await create_timer(0.4).timeout
	check(not head.visible and not spray.is_playing() and is_equal_approx(spray.rotation, stopped) and spray.frame == frame and is_equal_approx(spray.frame_progress, progress), "화면 밖에서 물방울과 회전 일시 정지")
	player.position = standing
	await create_timer(0.35).timeout
	check(head.visible and spray.is_playing() and angle_difference(stopped, spray.rotation) > 0.0, "카메라 재진입 시 새 급수 없이 회전 재개")

func check_all_intersections(grid: RefCounted, inv: RefCounted) -> void:
	for dy in [1, 2]:
		for dx in [1, 2]:
			var farm := Grid.new(grid.size, grid.tile_size, grid.bed_rect.size)
			var origin: Vector2i = farm.bed_rect.position
			var vertex := origin + Vector2i(dx, dy)
			for y in 3:
				for x in 3:
					farm.till(origin + Vector2i(x, y))
			inv.add_item(farm.SPRINKLER_ITEM)
			inv.assign_slot(0, farm.SPRINKLER_ITEM)
			check(farm.place_sprinkler(vertex, vertex, inv), "3×3 밭의 교차점 설치 %s" % vertex)
			for y in 3:
				for x in 3:
					var covered: bool = x in [dx - 1, dx] and y in [dy - 1, dy]
					check(farm.is_watered(origin + Vector2i(x, y)) == covered, "%s 교차점에서 정확히 네 칸만 급수" % vertex)

func check_save(grid: RefCounted, inv: RefCounted) -> void:
	var data: Dictionary = grid.snapshot()
	var restored := Grid.new(grid.size, grid.tile_size, grid.bed_rect.size)
	check(restored.restore_snapshot(data, inv.catalog) and restored.sprinklers == grid.sprinklers, "설치 위치와 개수 복원")
	var crop: Vector2i = grid.bed_rect.position + Vector2i.ONE
	check(restored.is_watered(crop) and restored.can_harvest(crop) and restored.harvest(crop) and restored.is_watered(crop), "복원된 스프링클러에서 중간 수확과 재급수")
	var legacy := data.duplicate(true)
	legacy.erase("sprinklers")
	check(restored.restore_snapshot(legacy, inv.catalog) and restored.sprinklers.is_empty(), "이전 저장의 밭 복원")
	for invalid in [null, [[0, 0]], [data.sprinklers[0], data.sprinklers[0]]]:
		var bad := data.duplicate(true)
		bad.sprinklers = invalid
		check(not restored.restore_snapshot(bad, inv.catalog) and restored.sprinklers.is_empty(), "손상된 좌표와 중복 거부")
