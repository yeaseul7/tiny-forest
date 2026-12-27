extends "res://tests/test_life_field.gd"

const Night := preload("res://features/progression/night_forage.gd")
const CLEAR := preload("res://config/weather/clear.tres")
const RAIN := preload("res://config/weather/rain.tres")

func at_seconds(seconds: float, weather := CLEAR) -> void:
	clock.played_seconds = 30 * clock.DAY_SECONDS + seconds
	grid.season_id = clock.season_id
	game.weather = weather
	player.stamina.weather = weather
	grid.set_raining(weather == RAIN)
	game.field_view._process(0.25)

func find_spot(id: String) -> Vector2i:
	for y in range(grid.home.position.y + 1, grid.home.end.y - 1):
		for x in range(grid.home.position.x + 1, grid.home.end.x - 1):
			var cell := Vector2i(x, y)
			if Night.habitat(grid, cell, clock.elapsed_days) == id and grid.can_move(cell + Vector2i.UP, cell):
				return cell
	return Vector2i(-1, -1)

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "night-forage")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.select_slot(9)
	at_seconds(clock.NIGHT_START)
	inv.progression.restore({"levels":{"foraging":6}})
	var flower := find_spot("evening_primrose")
	check(flower.x >= 0 and field.target(grid, inv, flower, clock, CLEAR).is_empty(), "7레벨 이전 미해금")
	inv.progression.restore({"levels":{"foraging":7}})
	var forest_regions := {}
	for y in grid.size.y:
		for x in grid.size.x:
			var cell := Vector2i(x, y)
			if not grid.home.has_point(cell) and Night.habitat(grid, cell, clock.elapsed_days) in Night.COLLECT:
				forest_regions[cell / grid.layout.chunk_size] = true
	check(forest_regions.size() >= 4, "마을 밖 여러 구역에서도 밤 채집물 발견")
	var mushroom := Vector2i(-1, -1)
	for trunk: Vector2i in grid.tree_feet.keys():
		if grid.home.has_point(trunk) and grid.fell_tree(trunk, player.position, true):
			mushroom = find_spot("glow_mushroom")
			if mushroom.x >= 0:
				break
	check(mushroom.x >= 0, "그루터기 근처 야광버섯")
	for id in Night.COLLECT:
		var cell := find_spot(id)
		check(cell.x >= 0, id + " 출현")
		Fixture.stand_by(player, cell)
		at_seconds(clock.EVENING_START - 1)
		check(field.target(grid, inv, cell, clock, CLEAR).is_empty(), id + " 낮 채집 불가")
		at_seconds(clock.EVENING_START)
		check((field.target(grid, inv, cell, clock, CLEAR) == id) == (id == "evening_primrose"), id + " 일몰 구분")
		if id == "night_dew":
			at_seconds(clock.NIGHT_START, RAIN)
			check(field.target(grid, inv, cell, clock, RAIN).is_empty() and not game.field_view.sprites.has(cell), "비 오는 밤 이슬 없음")
		at_seconds(clock.NIGHT_START)
		var xp: int = inv.progression.xp.foraging
		check(game.field_view.sprites[cell].texture == Night.PLANTS[id][1], id + " 활성 원화")
		tap()
		tap()
		game.field_view._process(0.25)
		check(inv.quantity(id) == 1 and field.picked.has(cell), id + " 한 번만 채집")
		check(inv.progression.xp.foraging == xp + (1 if id == "night_dew" else 3), id + " 채집 점수")
		check(game.field_view.sprites[cell].texture == Night.PLANTS[id][2], id + " 채집 후 원화")
	var fly := find_spot("firefly")
	check(fly.x >= 0, "여름 풀숲")
	Fixture.stand_by(player, fly)
	at_seconds(clock.NIGHT_START - 1)
	check(game.field_view._insect(fly).is_empty(), "해질 무렵 반딧불이 없음")
	at_seconds(clock.NIGHT_START)
	var before: int = inv.progression.xp.foraging
	tap()
	check(game.field_view.observing == "firefly" and game.field_view._sample.visible, "관찰병 표시")
	tap(false, KEY_ESCAPE)
	check(game.field_view.observing.is_empty(), "관찰 중 닫기")
	tap()
	game.field_view._process(3)
	check(game.field_view.observing.is_empty() and inv.progression.history.count("observe","firefly") == 1, "자동 방생과 중복 방지")
	check(before == inv.progression.xp.foraging and not inv.catalog.has("firefly"), "관찰 보상 없음")
	var lamp := free_cell(true)
	put("garden_lamp", lamp)
	hold("candle")
	tap()
	tap()
	check(game.field_view.observing == "night_moth", "점등 후 밤나방 관찰")
	tap()
	check(field.sites[lamp].lit and inv.progression.history.count("observe", "night_moth") == 1, "방생 후 등불 유지")
	check(game._save_game(), "야간 채집 저장")
	await open_game(path)
	check(inv.progression.history.count("observe","night_moth") == 1 and inv.progression.history.count("observe","firefly") == 1, "도감 기록 복원")
	check(field.picked.size() >= 3 and inv.quantity("night_dew") == 1, "채집 기록 복원")
	clock.played_seconds = 60 * clock.DAY_SECONDS + clock.NIGHT_START
	check(not Night.active("firefly", clock, CLEAR), "가을밤 반딧불이 없음")
	field.refresh_day(grid, clock.elapsed_days)
	check(field.picked.is_empty(), "다음 날 초기화")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("야간 채집 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
