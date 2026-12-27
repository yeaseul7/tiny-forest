extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Fixture := preload("res://tests/work_fixture.gd")
const CROPS := ["spinach", "lettuce", "scallion", "minari", "young_radish", "strawberry", "cucumber", "zucchini", "autumn_radish", "sweet_potato", "bomdong", "winter_carrot"]
const COMMON_CYCLES := [1, 2, 3, 3]
const REGROWTH := {"lettuce": 35, "scallion": 30, "minari": 40}
const GROWTH := [60, 60, 55, 90, 75, 80, 75, 80, 75, 80, 75, 80]
const PRICES := [20, 24, 22, 46, 32, 54, 32, 54, 32, 54, 32, 54]
const COSTS := [10, 12, 9, 50, 14, 24, 14, 24, 14, 24, 14, 24]
const SEASONS := ["spring", "summer", "autumn", "winter"]
const RECOMMENDED := [["young_radish_seed", "strawberry_seed"], ["cucumber_seed", "zucchini_seed"], ["autumn_radish_seed", "sweet_potato_seed"], ["bomdong_seed", "winter_carrot_seed"]]
const SeasonCatalog := preload("res://config/season_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func check_seed_unlocks(game: Node, cell: Vector2i) -> void:
	var levels := {
		1: ["spinach", "young_radish", "cucumber", "autumn_radish", "bomdong"],
		2: ["lettuce", "strawberry", "zucchini", "sweet_potato", "winter_carrot"],
		3: ["scallion", "chives", "eggplant", "red_chard", "kale"],
		4: ["minari", "pea", "cherry_tomato", "broccoli", "winter_leek"],
	}
	var xp_levels := {0: 1, 179: 1, 180: 2, 539: 2, 540: 3, 1259: 3, 1260: 4}
	var inv = game.inventory
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var original_season: String = grid.season_id
	for total: int in xp_levels:
		inv.progression.restore({"xp": {"farming": total}})
		check(inv.progression.level("farming") == xp_levels[total], "이전 누적 경험치의 이관 경계 %d" % total)
		for level: int in levels:
			for crop_id: String in levels[level]:
				var id := crop_id + "_seed"
				var label := "%s · %d XP" % [id, total]
				var eligible: bool = xp_levels[total] >= level
				inv.add_item(id)
				inv.assign_slot(2, id)
				inv.select_slot(2)
				Fixture.advance_to_season(game, inv.catalog[id].crop.seasons[0])
				Fixture.stand_by(player, cell)
				var before: int = inv.quantity(id)
				check(inv.required_level(id) == level and inv.can_purchase(id) == eligible, label + " 상점 해금")
				check(work.try_start() == eligible, label + " 제철 파종 해금")
				work.cancel()
				check(inv.quantity(id) == before and grid.can_plant(cell), label + " 거절·취소 시 씨앗과 밭 보존")
				inv.consume(id)
	Fixture.advance_to_season(game, original_season)

func run() -> void:
	var game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	var season_seconds: int = game.calendar.DAY_SECONDS * game.calendar.DAYS_PER_SEASON
	var player = game.get_node("Farm/Player")
	var shop = game.get_node("HUD/SeedShop")
	var work = player.get_node("Tilling")
	var inv = game.inventory
	var grid = game.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.rarity_rng.seed = 35
	player.set_physics_process(false)
	game.grid.events.draw = func(): return 100
	inv.add_item("hoe")
	inv.assign_slot(1, "hoe")
	inv.money = 10000
	# 가장 빠른 작물의 한 포기 순수익보다 높은 선택지가 있어야 한다.
	var fastest := INF
	var fastest_margin := 0
	var best_margin := 0
	for id: String in CROPS:
		var seed: Resource = inv.catalog[id + "_seed"]
		var margin: int = seed.crop.produce_sell_price * seed.crop.harvests_per_plant - seed.buy_price
		best_margin = maxi(best_margin, margin)
		if seed.crop.growth_seconds < fastest:
			fastest = seed.crop.growth_seconds
			fastest_margin = margin
		elif seed.crop.growth_seconds == fastest:
			fastest_margin = maxi(fastest_margin, margin)
	check(fastest_margin < best_margin, "최단 성장과 최대 순수익을 한 품목이 독점하지 않는다")
	grid.till(cell)
	check_seed_unlocks(game, cell)
	for season in SEASONS.size():
		player.stamina.restore()
		# 매 계절 동일한 Lv.1 조건에서 시작한다.
		inv.progression.levels.farming = 1
		if season > 0:
			game.calendar.advance(season_seconds)
		check(grid.season_id == SEASONS[season], "달력과 파종 계절")
		check_pea_season(game, cell + Vector2i.RIGHT)
		await shop._enter()
		shop._open_trade(shop.Page.BUY)
		shop.categories.select("재배")
		shop.categories.set_subgroup("씨앗·모종")
		var offered: Array = shop.slots.keys().filter(func(key): return inv.catalog[key].crop != null)
		for index in CROPS.size():
			var crop_id: String = CROPS[index]
			var seasons: Array = SEASONS if index < 4 else [SEASONS[floori((index - 4) / 2.0)]]
			var seed_id := crop_id + "_seed"
			shop._select(seed_id)
			var detail_seasons: Control = shop.detail_view.get_node("%PlantingSeasons")
			check(detail_seasons.visible and detail_seasons.get_children().map(func(icon): return String(icon.name)) == seasons, crop_id + " 상점 파종 계절 표기")
			check(shop.detail_view.get_node("%HarvestTool").has_node("hands"), crop_id + " 상점 맨손 수확 안내")
			var slot: Button = shop.slots[seed_id]
			var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
			var icons := tip.find_child("Seasons", true, false)
			check(icons != null and icons.get_children().map(func(icon): return String(icon.name)) == seasons, crop_id + " 씨앗 툴팁 파종 계절 표기")
			tip.free()
		check(offered.size() == 30 and offered.slice(0, RECOMMENDED[season].size()) == RECOMMENDED[season], "계절별 씨앗 탭 진열 순서")
		inv.progression.levels.farming = 4
		inv.progression.changed.emit()
		for seed_id: String in offered:
			var in_season: bool = inv.required_level(seed_id) <= 4 and inv.catalog[seed_id].crop.seasons.has(SEASONS[season])
			check(shop.slots[seed_id].get_node("Locked").visible != in_season and inv.can_purchase(seed_id) == in_season, "%s · %s 해금 씨앗은 제철에만 구매" % [SEASONS[season], seed_id])
		shop._back()
		await shop._leave()
		for level in range(1, 5):
			inv.progression.levels.farming = level
			var unlocked := 0
			for id: String in CROPS.slice(0, 4):
				var seed := id + "_seed"
				inv.add_item(seed)
				inv.assign_slot(2, seed)
				inv.select_slot(2)
				Fixture.stand_by(player, cell)
				var eligible := CROPS.find(id) < level
				check(inv.can_purchase(seed) == eligible and work.try_start() == eligible, "%s Lv.%d %s 구매·파종" % [grid.season_id, level, id])
				work.cancel()
				inv.consume(seed)
				unlocked += int(eligible)
			check(unlocked == level, "공통 씨앗 누적 해금")
		inv.progression.levels.farming = 4
		var planted_count := 0
		for index in CROPS.size():
			var id: String = CROPS[index]
			var seed := id + "_seed"
			var label := "%s %s " % [SEASONS[season], id]
			var item: Resource = inv.catalog[seed]
			var crop: Resource = item.crop
			check(crop.growth_seconds == GROWTH[index] and crop.produce_sell_price == PRICES[index] and item.buy_price == COSTS[index], label + "확정 성장 시간·구매가·판매가")
			check(crop.min_harvest_grade == 0, label + "맨손 수확 등급")
			var cash: int = inv.money
			if crop.seasons.has(SEASONS[season]):
				check(seed in offered and inv.purchase(seed) and inv.money == cash - COSTS[index], label + "구매와 실제 단가")
			else:
				check(seed in offered and not inv.purchase(seed) and inv.money == cash and inv.purchase_error(seed).contains("에만 판매"), label + "비제철 구매 거절")
				inv.add_item(seed)
			var expected_level := index + 1 if index < 4 else 1 + (index % 2)
			var cycles := int(COMMON_CYCLES[index]) if index < 4 else 1
			check(inv.required_level(seed) == expected_level and crop.harvests_per_plant == cycles and crop.stages.get_width() == (5 + 3 * (cycles - 1)) * 32, label + "해금·수확 횟수·시트")
			inv.assign_slot(2, seed)
			inv.select_slot(2)
			Fixture.stand_by(player, cell)
			if index >= 4 and seed not in RECOMMENDED[season]:
				var quantity: int = inv.quantity(seed)
				var allowed := SeasonCatalog.label_for(SEASONS[floori((index - 4) / 2.0)])
				check(work.action_hint().contains(allowed + "에 심을") and not work.try_start(), label + "제철 안내와 파종 거절")
				work.advance(2)
				check(inv.quantity(seed) == quantity and grid.can_plant(cell), label + "거절 후 씨앗과 밭 보존")
				continue
			planted_count += 1
			check(work.try_start(), label + "파종 입력")
			work.advance(1)
			inv.select_slot(3)
			work.select_cell(cell)
			check(grid.planted_seed(cell) == seed and work.try_start(), label + "급수 입력")
			work.advance(1)
			grid.advance_growth(crop.growth_seconds - 0.1)
			check(not grid.can_harvest(cell), label + "성숙 직전")
			grid.advance_growth(0.11)
			inv.select_slot(0)
			work.select_cell(cell)
			for cycle in cycles:
				var produce: String = grid.harvest_id(cell)
				var prior_count: int = inv.progression.history.count("harvest")
				var quantity: int = inv.quantity(produce)
				var rng_state: int = grid.rarity_rng.state
				check(work.try_start(), label + "맨손 수확 시작")
				work.advance(0.2)
				work.cancel()
				grid.advance_growth(10)
				check(grid.rarity_rng.state == rng_state and grid.harvest_id(cell) == produce and inv.quantity(produce) == quantity, label + "취소 시 희귀·수량 보존")
				check(work.try_start(), label + "수확 재시도")
				work.advance(10)
				work.advance(10)
				check(inv.progression.history.count("harvest") == prior_count + 1 and inv.quantity(produce) == quantity + 1, label + "회차당 한 개 입고")
				var price: int = PRICES[index] * (2 if produce == String(crop.rare_id) else 1)
				cash = inv.money
				check(inv.sell({produce: 1}) and inv.money == cash + price, label + "판매가")
				if cycle + 1 < cycles:
					var duration: int = REGROWTH[id]
					check(grid.current_growth_seconds(cell) == duration and grid.can_water(cell), label + "재성장 시간·재급수 필요")
					grid.advance_growth(500)
					check(grid.growth_stage(cell) == 0 and grid.water(cell), label + "마른 밑동은 자라지 않음")
					grid.advance_growth(duration / 2.0)
					var saved: Dictionary = grid.snapshot()
					check(grid.restore_snapshot(saved, inv.catalog) and grid.harvest_count(cell) == cycle + 1 and grid.is_watered(cell), label + "저장 후 회차·급수 복원")
					grid.advance_growth(duration / 2.0)
					work.select_cell(cell)
					check(grid.can_harvest(cell), label + "복원한 남은 시간으로 성숙")
			check(grid.can_plant(cell) and grid.plant(cell, seed), label + "마지막 수확 뒤 같은 칸 재파종")
			grid.remove_crop(cell)
		check(planted_count == 6, "계절별 공통 4종·제철 단작 2종")
	# 다음 해 여름 마지막 날에 심은 오이가 가을에 성숙한다.
	game.calendar.advance(3 * season_seconds - 1)
	check(grid.season_id == "summer" and grid.plant(cell, "cucumber_seed"), "여름 마지막 날 오이 파종")
	grid.water(cell)
	grid.fertilize(cell, inv.catalog.bone_meal)
	game._process(5.0)
	check(grid.season_id == "autumn" and grid.planted_seed(cell) == "cucumber_seed" and grid.is_watered(cell) and grid._fertilized_cells[cell] == inv.catalog.bone_meal and is_equal_approx(grid._growth_elapsed[cell], 5.0 / 0.85), "가을에 오이의 급수·비료·성장량 보존")
	grid.advance_growth(75)
	var autumn_produce: String = grid.harvest_id(cell)
	var before: int = inv.quantity(autumn_produce)
	inv.select_slot(0)
	Fixture.stand_by(player, cell)
	check(work.try_start(), "가을에 여름 오이 맨손 수확")
	work.advance(3)
	check(inv.quantity(autumn_produce) == before + 1 and grid.can_plant(cell), "계절 경계 후 한 포기 입고")
	await Fixture.finish_scene(game)
	print("사계절 작물 48조합 · 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))

func check_pea_season(game: Node, cell: Vector2i) -> void:
	var grid = game.grid
	var inv = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	grid.till(cell)
	if grid.season_id != "spring":
		check(not grid.plant(cell, "pea_seed") and grid.can_plant(cell), grid.season_id + " 완두콩 파종 거절")
		return
	check(grid.plant(cell, "pea_seed") and grid.water(cell), "봄 완두콩 파종과 급수")
	grid.advance_growth(inv.catalog.pea_seed.crop.growth_seconds)
	Fixture.stand_by(player, cell)
	for slot in [0, 1]:
		inv.select_slot(slot)
		check(not work.try_start() and grid.can_harvest(cell), "맨손·호미로는 완두콩 수확 불가")
	inv.add_item("mattock")
	inv.assign_slot(2, "mattock")
	inv.select_slot(2)
	var produce: String = grid.harvest_id(cell)
	check(work.try_start(), "괭이로 완두콩 수확 시작")
	work.advance(1.875)
	check(grid.harvest_count(cell) == 1 and inv.quantity(produce) == 1, "첫 수확 뒤 완두콩 한 포기 유지")
	check(grid.water(cell), "재성장 급수")
	grid.advance_growth(35)
	work.select_cell(cell)
	check(work.try_start(), "두 번째 완두콩 수확 시작")
	work.advance(1.875)
	check(grid.can_plant(cell), "마지막 수확 뒤 다시 파종 가능")
