extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Calendar := preload("res://game/game_calendar.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func run() -> void:
	var clock := Calendar.new()
	check(clock.date_text() == "1년차 · 봄 1일차", "새 달력")
	clock.advance(899)
	check(clock.day == 1, "14분 59초")
	clock.advance(1)
	check(clock.day == 2 and clock.season == "봄", "15분에 날짜 전환")
	clock.advance(71999 - 900)
	check(clock.season == "봄" and clock.day == 80, "19시간 59분 59초")
	clock.advance(1)
	for season: String in ["여름", "가을", "겨울"]:
		check(clock.season == season and clock.day == 1 and clock.year == 1, season + " 첫날")
		clock.advance(72000)
	check(clock.date_text() == "2년차 · 봄 1일차", "겨울 뒤 다음 해 봄")

	var path := "user://test-calendar-%d.dat" % OS.get_process_id()
	var game = MAIN.instantiate()
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(game)
	await scene_changed
	game.set_process(false)
	check(game.calendar.played_seconds == 0 and game.get_node("HUD/Calendar").text == "1년차 · 봄 1일차", "저장 없는 실행의 첫 날짜")
	game._process(599.75)
	game._process(0.25)
	check(game.calendar.day == 1, "첫 회차 10분")
	var next = MAIN.instantiate()
	next.save_path = path
	next.legacy_calendar_path = path + ".legacy"
	change_scene_to_node(next)
	await scene_changed
	next.set_process(false)
	check(next.calendar.played_seconds == 600.0, "새 게임 인스턴스가 종료 시점의 시간만 복원")
	var bag = next.get_node("HUD/Inventory")
	bag.set_inventory_open(true)
	next._process(300)
	check(next.calendar.day == 2 and next.calendar.played_seconds == 900 and not next.get_node("HUD/Calendar").visible, "가방에서 남은 5분 경과")
	bag.set_inventory_open(false)

	next._process(71979 - 900)
	var grid = next.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	grid.plant(cell, "spinach_seed")
	grid.water(cell)
	next._process(20)
	check(grid.growth_stage(cell) == 1 and next.calendar.day == 80, "봄에 누적된 시금치 성장")
	next._process(1)
	check(next.get_node("HUD/Calendar").text == "1년차 · 여름 1일차", "계절 경계에서 달력 표시 갱신")
	var shop = next.get_node("HUD/SeedShop")
	await shop._enter()
	next._process(38.99)
	check(not grid.can_harvest(cell) and next.calendar.season == "여름", "상점에서 기존 작물이 계속 성장")
	next._process(0.011)
	check(grid.can_harvest(cell) and next.calendar.played_seconds > 72039, "계절 경계를 가로질러 60초에 성숙")
	await shop._leave()
	var help = next.get_node("HUD/Controls")
	next.set_process(true)
	help.open_help()
	var at_pause: float = next.calendar.played_seconds
	await process_frame
	await process_frame
	check(paused and next.calendar.played_seconds == at_pause, "도움말 전체 정지")
	help.close_help()
	await process_frame
	await process_frame
	check(next.calendar.played_seconds > at_pause, "도움말 종료 후 시간 재개")
	next.set_process(false)
	next._process(0.125)
	var before_quit: float = next.calendar.played_seconds
	unload_current_scene()
	await process_frame
	var restored := preload("res://game/game_save.gd").new().read(path)
	check(restored.get("played") == before_quit, "종료 시 마지막 자동저장 이후의 소수 초까지 보존")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	print("달력·저장·재배 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
