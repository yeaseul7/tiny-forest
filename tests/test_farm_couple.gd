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
	check(home.lot.has_area() and grid.home.encloses(home.lot) and home.lot.position.x >= grid.woody_lot.end.x and home.lot.position.x <= grid.woody_lot.end.x + 1, "우디 집 오른쪽에 잔디 여백을 둔 집터")
	check(not grid.footprint_obstacle_reason(home.lot).is_empty(), "집과 산책길에 시설 설치 차단")
	home.advance(60.0, Vector2.ZERO)
	check(home.facing == &"seated" and home.foot == home.origin + home.SEAT and art.couple_frames.has_animation(&"seated"), "맑은 날에는 평상에 계속 앉아 있음")
	var seat_foot := home.foot
	home.set_weather(true)
	home.advance(home.RISE_SECONDS * 0.5, Vector2.ZERO)
	check(home.facing == &"rise" and home.foot == seat_foot and art.couple_frames.get_frame_count(&"rise") == 6, "비가 오면 평상의 발선을 고정하고 여섯 자세로 일어남")
	var rising_save := grid.snapshot()
	var restored := Grid.new(Vector2i(64, 64), 32)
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
	check(home.foot == stationary, "앞이 막히면 부부가 함께 멈춤")
	home.advance(0.1, Vector2.ZERO)
	check(home.foot != stationary and home.facing == &"right", "길이 열리면 함께 다시 걷기")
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
	print("귀농 부부 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
