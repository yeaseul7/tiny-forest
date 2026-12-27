extends "res://tests/test_life_field.gd"

func advance_to(today: int) -> void:
	clock.played_seconds = today * clock.DAY_SECONDS
	grid.season_id = clock.season_id
	field.refresh_day(grid, today)
	game.field_view._process(0.3)

func run() -> void:
	var temp := FileAccess.create_temp(FileAccess.READ_WRITE, "tiny-forest-orchard")
	var path := temp.get_path_absolute() + ".save"
	await open_game(path)
	inv.money = 1000
	check(not inv.purchase("peach_sapling"), "농사 6레벨 전 구매 제한")
	for id in ["plum", "apple", "persimmon", "yuzu"]:
		check(not inv.purchase(id + "_sapling"), id + " 6레벨 전 잠금")
	inv.progression.restore({"levels": {"farming": 6, "foraging": 6}})
	check(inv.purchase("peach_sapling"), "묘목 구매")
	advance_to(25)
	var pos := free_cell(true)
	var xp: int = inv.progression.xp.farming
	put("peach_sapling", pos)
	check(inv.progression.xp.farming == xp + 5, "식재 경험치")
	field.update_orchard(grid, inv, player.occupied_cell())
	check(field.sites.values().filter(func(site): return site.id == "mulberry").size() == 1, "야생 뽕나무 정착")
	var wild := Vector2i(-1,-1)
	for cell: Vector2i in field.sites:
		if field.sites[cell].id == "mulberry":
			wild = cell
	for today in [25, 27, 29, 30]:
		advance_to(today)
		var stage: String = field.Orchard.stage(field.sites[pos], today, grid.season_id)
		check(stage == {25:"sapling",27:"young",29:"young",30:"ripe"}[today], "성장 " + str(today))
		if today < 30:
			tap()
			check(inv.quantity("peach") == 0, "성장 중 수확 차단")
	player.stamina.current = 0
	tap()
	check(field.sites[pos].last == -1, "기력 부족 시 열매 보존")
	player.stamina.current = 100
	tap()
	tap()
	check(inv.quantity("peach") == 1 and inv.progression.xp.farming == xp + 12, "한 번만 수확")
	if grid.contains(wild):
		Fixture.stand_by(player, wild, Vector2i.UP)
		var gathering: int = inv.progression.xp.foraging
		tap()
		tap()
		check(inv.quantity("mulberry") == 1 and inv.progression.xp.foraging == gathering + 2, "오디 한 번만 채집")
	game._save_game()
	await open_game(path)
	check(field.sites.has(pos) and field.sites.has(wild), "저장 후 뿌리 복원")
	if field.sites.has(pos):
		for today in [32,33,60,90,125,150]:
			advance_to(today)
			var stage: String = field.Orchard.stage(field.sites[pos], today, grid.season_id)
			check(stage == {32:"picked",33:"ripe",60:"autumn",90:"winter",125:"spring",150:"ripe"}[today], "계절 및 재결실 " + str(today))
			if today in [60,90,125]:
				check(field.target(grid, inv, pos).is_empty(), "비수기 차단")
		check(field.sites.values().filter(func(site): return site.id == "mulberry").size() == 1, "재접속 뒤 중복 생성 방지")
		Fixture.stand_by(player, pos)
		tap(true)
		check(not field.sites.has(pos) and inv.quantity("peach_sapling") == 1, "묘목 회수")
		var previous: int = inv.progression.xp.farming
		put("peach_sapling", pos)
		check(inv.progression.xp.farming == previous, "회수 후 식재 경험치 중복 방지")
		tap(true)
		check_variety(pos, "plum", 240, 5, 3)
		check_variety(pos, "apple", 300, 7, 3)
		check_variety(pos, "persimmon", 300, 7, 4)
		check_variety(pos, "yuzu", 330, 7, 4)
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("과수 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_variety(pos: Vector2i, fruit: String, season_start: int, grow: int, interval: int) -> void:
	var id := fruit + "_sapling"
	advance_to(season_start)
	check(inv.purchase(id), id + " 구매")
	put(id, pos)
	advance_to(season_start + grow - 1)
	check(field.target(grid, inv, pos).is_empty(), id + " 성숙 전")
	var first := season_start + grow
	advance_to(first)
	check(field.target(grid, inv, pos) == fruit, id + " 수확일")
	tap()
	tap()
	check(inv.quantity(fruit) == 1, id + " 수확 중복 방지")
	var saved: Dictionary = field.snapshot()
	check(field.restore(saved, grid, inv.catalog), id + " 저장 복원")
	advance_to(first + interval - 1)
	check(field.target(grid, inv, pos).is_empty(), id + " 재결실 전")
	advance_to(first + interval)
	check(field.target(grid, inv, pos) == fruit, id + " 재결실")
	check(inv.sell({fruit: 1}), id + " 열매 판매")
	for i in range(1, 4):
		advance_to(season_start + i * 30)
		check(field.target(grid, inv, pos).is_empty(), id + " 비수기 " + grid.season_id)
	advance_to(season_start + 120)
	check(field.target(grid, inv, pos) == fruit, id + " 다음 해")
	tap(true)
	check(not field.sites.has(pos), id + " 회수")
