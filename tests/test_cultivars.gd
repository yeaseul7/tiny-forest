extends "res://tests/test_orchard.gd"

const VARIETIES := {
	"spinach": "sweet_winter_spinach", "strawberry": "honey_strawberry",
	"sweet_potato": "chestnut_sweet_potato", "cherry_tomato": "truss_tomato",
	"lettuce": "green_skirt_lettuce",
}

func run() -> void:
	var tmp := FileAccess.create_temp(FileAccess.READ_WRITE, "cultivars")
	var path := tmp.get_path_absolute() + ".save"
	await open_game(path)
	player.set_physics_process(false)
	inv.progression.restore({"levels":{"farming":9}})
	check(not inv.progression.learned.has("recipe_cultivar_bench"), "9단계 연구대 잠금")
	inv.progression.restore({"levels":{"farming":10}})
	check(inv.progression.learned.has("recipe_cultivar_bench"), "연구대 제작법")
	var bench := free_cell(true)
	put("cultivar_bench", bench)
	for parent: String in VARIETIES:
		var seed: String = VARIETIES[parent] + "_seed"
		var rare := String(inv.catalog[parent + "_seed"].crop.rare_id)
		check(not inv.SHOP.offers(inv.catalog[seed]) and inv.mastery_reward_ids("farming", 10).has(seed), seed + " 연구 전용")
		check(inv.add_item(parent, 3, parent), "일반 작물 준비")
		hold(parent)
		tap()
		check(inv.quantity(parent) == 3 and field.sites[bench].next == 0, "희귀 없이 첫 연구 차단")
		check(inv.add_item(rare, 1, parent), "희귀 준비")
		hold(rare)
		tap()
		check(inv.quantity(parent) == 2 and inv.quantity(rare) == 0, "같은 작물 일반과 희귀 하나씩")
		check_art(bench, "cultivar_bench_start")
		clock.played_seconds += 30
		check_art(bench, "cultivar_bench_busy")
		tap(true)
		check(field.sites.has(bench), "연구 중 시설 보호")
		if parent == "spinach":
			check(game._save_game(), "연구 진행 저장")
			await open_game(path)
			player.set_physics_process(false)
			Fixture.stand_by(player, bench)
			check_art(bench, "cultivar_bench_busy")
			var bad: Dictionary = field.snapshot()
			bad.sites[bench].forest_input = "spinach_seed"
			check(not field.restore(bad, grid, inv.catalog), "기본 씨앗으로 변조된 연구 거절")
		clock.played_seconds += 30
		check_art(bench, "cultivar_bench_ready")
		if parent == "spinach":
			var free: int = inv.available("wood")
			inv.add_item("wood", free)
			tap()
			check(inv.quantity(seed) == 0 and not inv.cultivar_known(parent), "가방 부족 시 미수령 유지")
			inv.remove_item("wood", free)
		tap()
		check(inv.quantity(seed) == 1 and inv.cultivar_known(parent), seed + " 발견")
		if parent == "spinach":
			check(game._save_game(), "발견 기록 저장")
			await open_game(path)
			player.set_physics_process(false)
			Fixture.stand_by(player, bench)
			check(inv.cultivar_known(parent), "발견 기록 복원")
		hold(parent)
		tap()
		check(inv.quantity(parent) == 0, "재연구 일반 2개")
		clock.played_seconds += 60
		tap()
		check(inv.quantity(seed) == 2 and inv.progression.history.count("discover_cultivar", parent) == 1, "재연구 수령과 발견 중복 방지")
	var press := free_cell(true)
	put("seed_press", press)
	inv.add_item("lettuce", 2, "lettuce")
	hold("lettuce")
	var before: int = inv.quantity("lettuce_seed")
	tap()
	check(inv.quantity("lettuce_seed") == before + 1, "기존 채종 유지")
	grid.weed_rules.chance_percent = 0
	grid.events.draw = func(): return 100
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	grid.season_id = "winter"
	check(grid.plant(cell, "sweet_winter_spinach_seed") and grid.water(cell), "겨울단시금치 파종")
	grid.advance_growth(48)
	check(grid.can_harvest(cell), "겨울 48초 성장")
	check(inv.catalog.honey_strawberry.sell_price > inv.catalog.strawberry.sell_price, "꿀딸기 판매가")
	check(inv.catalog.green_skirt_lettuce_seed.crop.regrowth_seconds < inv.catalog.lettuce_seed.crop.regrowth_seconds, "청치마상추 재성장 단축")
	check(inv.catalog.cherry_tomato_seed.crop.rare_id == "golden_cherry_tomato", "기존 희귀종 유지")
	check(grid.harvest(cell), "겨울단시금치 수확")
	var work = player.get_node("Tilling")
	var cycles := [1, 1, 1, 4, 2]
	var index := 0
	for parent: String in VARIETIES:
		var seed: String = VARIETIES[parent] + "_seed"
		var crop: Resource = inv.catalog[seed].crop
		grid.season_id = crop.seasons[0]
		player.stamina.restore()
		Fixture.stand_by(player, cell)
		hold(seed)
		check(work.try_start(), seed + " 직접 파종 시작")
		work.advance(2.0)
		inv.select_slot(9)
		check(grid.planted_seed(cell) == seed, seed + " 파종 완료")
		for cycle in cycles[index]:
			check(grid.harvest_count(cell) == cycle and not grid.is_watered(cell), seed + " 수확 회차와 마른 땅")
			check(grid.water(cell), seed + " 급수")
			var seconds: int = crop.growth_seconds if cycle == 0 else (25 if parent == "lettuce" else 35)
			grid.advance_growth(seconds - 1)
			check(not grid.can_harvest(cell), seed + " 조기 수확 차단")
			grid.advance_growth(1)
			check(grid.visual_stage(cell) == 4 + 3 * cycle and grid.can_harvest(cell), seed + " 성숙 프레임")
			var fruit: String = grid.harvest_id(cell)
			var amount: int = inv.quantity(fruit)
			Fixture.stand_by(player, cell)
			check(work.try_start(), seed + " 수확 시작")
			work.advance(10)
			check(inv.quantity(fruit) == amount + 1, seed + " 수확 완료")
		check(grid.can_plant(cell), seed + " 마지막 수확 후 빈 밭")
		index += 1
	var fire := preload("res://features/cooking/hearth.gd").new()
	fire.campfires[cell] = 90.0
	inv.add_item("chestnut_sweet_potato")
	check(fire.start_cooking(cell, "roast_chestnut_sweet_potato", inv), "밤고구마 조리")
	fire.advance_campfires(15.0)
	check(fire.take_meal(cell, inv, false), "군밤고구마 수령")
	player.stamina.restore(10)
	check(inv.eat("roast_chestnut_sweet_potato", player.stamina) and player.stamina.current == 55, "군밤고구마 기력 45")
	await Fixture.finish_scene(game)
	DirAccess.remove_absolute(path)
	print("품종 연구 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
