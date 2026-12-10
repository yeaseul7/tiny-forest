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
	check(home.lot.has_area() and grid.home.encloses(home.lot) and home.lot.end.x <= grid.bed_rect.position.x, "마을 북서쪽 집터")
	check(not grid.footprint_obstacle_reason(home.lot).is_empty(), "집과 산책길에 시설 설치 차단")
	var directions := {}
	var left_home := false
	var entered := false
	var returned := false
	for step in 260:
		home.advance(0.1, Vector2.ZERO)
		if home.indoors:
			entered = true
		elif entered:
			left_home = true
		if left_home and home.facing == &"idle":
			returned = true
		directions[home.facing] = true
	check(entered and left_home and returned, "집으로 귀가하고 다시 부부가 함께 산책")
	for facing: StringName in [&"left", &"right", &"down", &"up"]:
		check(directions.has(facing) and art.couple_frames.get_frame_count(facing) == 4, "부부 4박 보행 " + facing)
	var blocker := home.origin + Vector2(20,101)
	check(grid.walk_to(blocker, blocker - Vector2(0,36)).y > home.origin.y + 80, "닫힌 울타리 구간을 통과하지 않음")
	var gate := home.origin + Vector2(72,92)
	check(grid.walk_to(gate, gate - Vector2(0,22)).is_equal_approx(gate - Vector2(0,22)), "열린 문 중앙은 통행 가능")
	var snapshot := grid.snapshot()
	var next := Grid.new(Vector2i(64,64),32)
	check(next.restore_snapshot(snapshot, inventory.catalog) and next.couple_home.lot == home.lot and next.couple_home.foot.is_equal_approx(home.foot), "집 위치와 산책 위치 복원")
	snapshot.erase("couple_origin")
	snapshot.erase("couple_time")
	check(next.restore_snapshot(snapshot, inventory.catalog, {home.lot.position: true}) and next.couple_home.lot.has_area() and not next.couple_home.lot.has_point(home.lot.position), "이전 저장의 점유 칸을 피해 배치")
	print("귀농 부부 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
