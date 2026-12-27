extends "res://tests/test_year_round_farming.gd"

const VINES := {
	"kidney_bean": ["spring", 4],
	"watermelon": ["summer", 1],
	"korean_melon": ["summer", 3],
	"grape": ["autumn", 4],
	"winter_pea": ["winter", 3],
}

func run() -> void:
	await check_seasonal_crops(VINES, 7)

func check_seasonal_crops(crops: Dictionary, level: int) -> void:
	var game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	var grid = game.grid
	grid.events.draw = func(): return 100
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.get_center()
	inv.money = 10000
	grid.till(cell)
	var rng := RandomNumberGenerator.new()
	var rare_seed := 0
	while true:
		rng.seed = rare_seed
		if rng.randi_range(1, 100) <= 5:
			break
		rare_seed += 1
	for id: String in crops:
		var seed := id + "_seed"
		var crop: Resource = inv.catalog[seed].crop
		var cycles: int = crops[id][1]
		check(crop.harvests_per_plant == cycles and crop.stages.get_width() == 32 * (5 + 3 * (cycles - 1)), id + " 회차별 시트")
		Fixture.advance_to_season(game, crops[id][0])
		player.stamina.restore()
		inv.progression.restore({"levels": {"farming": level - 1}})
		check(not inv.purchase(seed), id + " 해금 전 차단")
		inv.progression.restore({"levels": {"farming": level}})
		check(inv.purchase(seed), id + " 제철 구매")
		inv.assign_slot(2, seed)
		inv.select_slot(2)
		Fixture.stand_by(player, cell)
		check(work.try_start(), id + " 파종 시작")
		work.advance(2)
		inv.select_slot(0)
		for cycle in cycles:
			var offset := 5 + 3 * (cycle - 1)
			check(grid.harvest_count(cell) == cycle and not grid.is_watered(cell), id + " 마른 땅")
			if cycle > 0:
				check(grid.visual_stage(cell) == offset, id + " 수확 후 줄기")
			check(grid.water(cell), id + " 급수")
			var half: float = grid.current_growth_seconds(cell) * 0.5
			grid.advance_growth(half)
			check(grid.visual_stage(cell) == (offset + 1 if cycle else 2), id + " 재성장")
			check(grid.restore_snapshot(grid.snapshot(), inv.catalog) and grid.harvest_count(cell) == cycle, id + " 저장 복원")
			grid.rarity_rng.seed = rare_seed if cycle == cycles - 1 else rare_seed + 1
			grid.advance_growth(half)
			check(grid.visual_stage(cell) == (offset + 2 if cycle else 4), id + " 성숙")
			var fruit: String = grid.harvest_id(cell)
			if cycle == cycles - 1:
				check(fruit == crop.rare_id, id + " 마지막 회차 희귀")
			var xp: int = inv.progression.xp.farming
			Fixture.stand_by(player, cell)
			check(work.try_start(), id + " 수확 시작")
			work.advance(10)
			check(inv.quantity(fruit) == 1 and inv.progression.xp.farming == xp + 4, id + " 수확과 경험치")
			var money: int = inv.money
			check(inv.sell({fruit: 1}) and inv.money == money + crop.produce_sell_price * (2 if fruit == crop.rare_id else 1), id + " 판매")
		check(grid.can_plant(cell), id + " 마지막 수확 뒤 빈 밭")
		Fixture.advance_to_season(game, "summer" if crops[id][0] == "spring" else "spring")
		check(not inv.purchase(seed) and not grid.plant(cell, seed), id + " 비제철 차단")
	await Fixture.finish_scene(game)
	print("농사 Lv.%d 작물 검증 %d개, 실패 %d개" % [level, checks, failures])
	quit(int(failures > 0))
