extends SceneTree

const Grid := preload("res://features/farm/farm_grid.gd")
const Settings := preload("res://config/default_settings.tres")
var failures := 0
var checks := 0

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var grid := Grid.new(Vector2i(64,64),32)
	var home := grid.couple_home
	var art := preload("res://config/art/default_farm_art.tres")
	var inventory := preload("res://features/inventory/inventory.gd").new(Settings.inventory_settings)
	check(home.lot.has_area() and Rect2i(Vector2i.ZERO, grid.size).encloses(home.lot) and grid.home.has_point(grid.cell_at(home.gate_foot())) and home.lot.position.x == grid.woody_lot.end.x + 3, "우디 집 오른쪽에 잔디 여백을 둔 집터")
	check(not grid.footprint_obstacle_reason(home.lot).is_empty(), "집과 산책길에 시설 설치 차단")
	home.advance(60.0, Vector2.ZERO)
	check(home.facing == &"seated" and home.foot == home.origin + home.SEAT and art.couple_frames.has_animation(&"seated"), "맑은 날에는 평상에 계속 앉아 있음")
	var seat_foot := home.foot
	home.set_weather(true)
	home.advance(home.RISE_SECONDS * 0.5, Vector2.ZERO)
	check(home.facing == &"rise" and home.foot == seat_foot and art.couple_frames.get_frame_count(&"rise") == 6, "비가 오면 평상의 발선을 고정하고 여섯 자세로 일어남")
	var rising_save := grid.snapshot()
	var restored := Grid.new(Vector2i(64, 64), 32)
	var former := rising_save.duplicate(true)
	former.couple_origin = grid.bed_rect.get_center() + Vector2i(9, -7)
	check(restored.restore_snapshot(former, inventory.catalog) and restored.couple_home.lot == home.lot, "8세대의 기존 윗줄 집터도 두 칸 동쪽으로 이동")
	check(restored.restore_snapshot(rising_save, inventory.catalog) and is_equal_approx(restored.couple_home.time, home.time) and restored.couple_home.facing == &"rise", "일어나는 중간 프레임을 저장하고 복원")
	home.set_weather(false)
	home.advance(home.RISE_SECONDS * 0.25, Vector2.ZERO)
	check(is_equal_approx(home.time, home.RISE_SECONDS * 0.25) and home.foot == seat_foot and home.facing == &"rise", "일어나는 도중 비가 그치면 같은 자리에서 다시 앉음")
	home.advance(1.0, Vector2.ZERO)
	check(home.facing == &"seated" and home.foot == seat_foot, "다시 앉은 뒤 평상 대기로 복귀")
	var directions := {}
	for rainy in [true, false]:
		home.set_weather(rainy)
		for step in 40:
			home.advance(0.1, Vector2.ZERO)
			directions[home.facing] = true
		check(home.indoors == rainy and home.outside() != rainy, "날씨에 따라 문과 평상 도착")
	for facing: StringName in [&"left", &"right", &"down", &"up"]:
		check(directions.has(facing) and art.couple_frames.get_frame_count(facing) == 4, "부부 4박 보행 " + facing)
	var blocker := home.origin + Vector2(20,101)
	check(grid.walk_to(blocker, blocker - Vector2(0,36)).y > home.origin.y + 80, "닫힌 울타리 구간을 통과하지 않음")
	var gate := home.origin + Vector2(72,92)
	check(grid.walk_to(gate, gate - Vector2(0,22)).is_equal_approx(gate - Vector2(0,22)), "열린 문 중앙은 통행 가능")
	home.set_weather(true)
	home.advance(home.RISE_SECONDS + 1.0, Vector2.ZERO)
	var feet := home.resident_feet()
	check(feet.size() == 2 and feet[1] - feet[0] == Vector2.RIGHT * 24, "두 주민의 발 높이와 좌우 간격 유지")
	var stationary := home.foot
	home.advance(0.1, feet[1] + Vector2(6, 0))
	check(home.foot == stationary and home.waiting_for_player, "앞이 막히면 부부가 함께 멈춤")
	home.advance(0.1, Vector2.ZERO)
	check(home.foot != stationary and home.facing == &"right" and not home.waiting_for_player, "길이 열리면 함께 다시 걷기")
	home.advance(5.0, Vector2.ZERO)
	check(not home.outside() and home.resident_feet().is_empty(), "악천후에는 두 사람 모두 실내에 머묾")
	var legacy := grid.snapshot()
	legacy.erase("couple_rise_time")
	legacy["couple_porch_time"] = 3.15
	check(restored.restore_snapshot(legacy, inventory.catalog) and restored.couple_home.indoors, "이전 저장에서 실내에 있던 부부는 실내로 복원")
	home.set_weather(false)
	home.advance(0.1, home.door_foot() + Vector2.RIGHT * home.PARTNER_OFFSET)
	check(home.indoors, "현관에 플레이어가 있으면 함께 기다렸다가 나옴")
	for step in 3:
		home.advance(0.1, Vector2.ZERO)
	check(home.outside() and home.facing == &"down", "날이 개면 자기 집 문에서 함께 나옴")
	var snapshot := grid.snapshot()
	var next := Grid.new(Vector2i(64,64),32)
	check(next.restore_snapshot(snapshot, inventory.catalog) and next.couple_home.lot == home.lot and next.couple_home.foot.is_equal_approx(home.foot), "집 위치와 산책 위치 복원")
	var old_origin := grid.bed_rect.get_center() + Vector2i(-9, -8)
	snapshot["couple_origin"] = old_origin
	check(next.restore_snapshot(snapshot, inventory.catalog) and next.couple_home.lot == home.lot and next.couple_home.foot.is_equal_approx(home.foot), "기존 북서쪽 집을 옮기고 부부의 이동 진행 복원")
	check(next.restore_snapshot(snapshot, inventory.catalog, {home.lot.position: true}) and next.couple_home.lot.position == old_origin, "새 집터가 점유된 저장은 기존 집터 유지")
	check(next.restore_snapshot(snapshot, inventory.catalog, {}, home.lot.position) and next.couple_home.lot.position == old_origin, "새 집터에 플레이어가 있는 저장은 기존 집터 유지")
	snapshot.erase("couple_origin")
	snapshot.erase("couple_porch_time")
	snapshot.erase("couple_rise_time")
	check(next.restore_snapshot(snapshot, inventory.catalog, {home.lot.position: true}) and next.couple_home.lot.has_area() and not next.couple_home.lot.has_point(home.lot.position), "이전 저장의 점유 칸을 피해 배치")
	check_village_outing()
	await check_waiting_bubble()
	print("귀농 부부 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_village_outing() -> void:
	var grid := Grid.new(Vector2i(64, 64), 32)
	var home := grid.couple_home
	var bench := grid.village_bench_cell
	check(grid.yard_props.get(bench) == "bench" and grid.village_paths.square_center(grid).distance_to(grid.cell_center(bench)) <= grid.tile_size * 3.0, "광장 가까운 길가에 벤치 배치")
	const Period = preload("res://game/game_calendar.gd").Period
	check(not home.wants_village_bench(0, Period.MORNING, true), "첫날 아침에는 광장 산책을 나가지 않음")
	check(home.wants_village_bench(3, Period.MORNING, true) and not home.wants_village_bench(4, Period.MORNING, true) and home.wants_village_bench(6, Period.MORNING, true), "4일차부터 사흘 간격으로 산책")
	check(not home.wants_village_bench(3, Period.MORNING, false) and not home.wants_village_bench(3, Period.DAY, true), "맑은 날 아침에만 방문")
	var porch := home.foot
	home.advance(0.4, Vector2.INF, grid, true)
	check(home.facing == &"rise" and home.foot == porch, "집 앞 평상에서 일어나 출발")
	home.advance(4.0, Vector2.INF, grid, true)
	var stopped := home.foot
	var direction: Vector2 = stopped.direction_to(home._outing_foot(home._outing_time + 0.1))
	home.advance(0.1, home.resident_feet()[0] + direction * 9.0, grid, true)
	check(home.foot == stopped and home.facing == &"idle" and home.waiting_for_player, "광장으로 가다 플레이어가 길을 막으면 기다림")
	home.advance(30.0, Vector2.INF, grid, true)
	check(home.at_village_bench() and home.facing == &"seated" and home.foot.is_equal_approx(grid.yard_prop_foot(bench) + Vector2.DOWN), "광장 벤치에 도착해 나란히 착석")
	home.advance(30.0, Vector2.INF, grid, false)
	check(not home.at_village_bench() and home.facing == &"seated" and home.foot == porch, "방문 시간이 끝나면 집 앞 평상으로 귀가")
	home.advance(30.0, Vector2.INF, grid, true)
	home.set_weather(true)
	home.advance(30.0, Vector2.INF, grid, false)
	home.advance(5.0, Vector2.INF, grid, false)
	check(home.indoors and not home.at_village_bench(), "광장에 있다가 비가 오면 돌아와 실내로 들어감")

func check_waiting_bubble() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	preload("res://tests/work_fixture.gd").finish_first_greeting(game)
	game.set_process(false)
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	var home = game.grid.couple_home
	home.advance(4.4, Vector2.INF, game.grid, true)
	var stopped: Vector2 = home.foot
	var direction := stopped.direction_to(home._outing_foot(home._outing_time + 0.1))
	player.position = home.resident_feet()[0] + direction * 9.0
	home.advance(0.1, player.position, game.grid, true)
	var view = game.get_node("Farm/FarmView")
	view.show_couple()
	var couple: AnimatedSprite2D = view._couple
	check(couple.animation == &"idle" and couple.is_playing() and couple.sprite_frames.get_frame_count(&"idle") == 4, "길이 막히면 네 프레임의 눈 깜빡임 재생")
	var bubble = game.get_node("HUD/CoupleAmbient")
	var line = bubble.get_node("Line")
	game._update_couple_ambient(0.5)
	check(not bubble.visible, "잠깐 스치는 동안에는 말풍선을 숨김")
	game._update_couple_ambient(0.25)
	var story: Array = game._couple_ambient_story[1]
	check(bubble.visible and line.text == story[0] and not player.interaction_blocked, "고른 대화의 첫 대사를 조작을 잠그지 않고 표시")
	for index in range(1, story.size()):
		game._update_couple_ambient(5.0)
		check(bubble.visible and line.text == story[index], "고른 이야기의 대사를 차례로 표시")
	game._update_couple_ambient(5.0)
	game._update_couple_ambient(30.0)
	check(not bubble.visible and home.foot == stopped, "한 번의 대기는 한 대화만 재생")
	player.position = stopped + Vector2(0, 80)
	home.advance(0.1, player.position, game.grid, true)
	game._update_couple_ambient(0.1)
	view.show_couple()
	check(couple.animation == home.facing and couple.animation != &"idle" and couple.is_playing(), "길이 비면 대기 동작에서 보행으로 전환")
	check(not bubble.visible and home.foot != stopped, "길이 비면 말풍선을 숨기고 함께 걷기 재개")
	game.free()
	await process_frame
