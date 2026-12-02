extends SceneTree

const Grid = preload("res://features/farm/farm_grid.gd")
const Fixture = preload("res://tests/work_fixture.gd")
const SAMPLES = [
	["lettuce", "giant_lettuce", "거대 상추", 100],
	["spinach", "red_spinach", "붉은 시금치", 100],
	["young_radish", "twin_radish", "쌍둥이 열무", 150],
	["pea", "golden_pea", "황금 완두콩", 200],
]
var failures := 0
var checks := 0
var roll_seeds := {}
var pickups: Array[Texture2D] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func check_odds(inv: RefCounted) -> void:
	# 가능한 난수 눈금 100개를 모두 한 번씩 실제 성숙 경로에 입력한다.
	var rng := RandomNumberGenerator.new()
	var seed_value := 0
	while roll_seeds.size() < 100:
		rng.seed = seed_value
		roll_seeds[rng.randi_range(1, 100)] = seed_value
		seed_value += 1
	var grid = Grid.new(Vector2i(3, 3), 32)
	var cell := Vector2i.ONE
	grid.till(cell)
	for sample in [["", 1], ["fertilizer", 1], ["bone_meal", 5], ["bat_guano", 10]]:
		var hits := 0
		for roll: int in roll_seeds:
			grid.plant(cell, "lettuce_seed")
			if not sample[0].is_empty():
				grid.fertilize(cell, inv.catalog[sample[0]])
			grid.rarity_rng.seed = roll_seeds[roll]
			var initial: int = grid.rarity_rng.state
			grid.advance_growth(200)
			grid.water(cell)
			grid.advance_growth(1)
			check(grid.rarity_rng.state == initial, "마른 흙·성숙 전에는 추첨하지 않는다")
			grid.advance_growth(200)
			rng.seed = roll_seeds[roll]
			rng.randi_range(1, 100)
			check(grid.rarity_rng.state == rng.state, "성숙할 때 정확히 한 번 판정")
			var rare: bool = grid.is_rare(cell)
			hits += int(rare)
			check(rare == (roll <= sample[1]), "비료 %s · 난수 %d 경계" % [sample[0], roll])
			if sample[0].is_empty():
				grid.fertilize(cell, inv.catalog.bat_guano)
			grid.advance_growth(200)
			check(grid.rarity_rng.state == rng.state and grid.is_rare(cell) == rare, "성숙 후 시비·시간 경과로 재추첨되지 않는다")
			check(grid.harvest(cell) and not grid.is_rare(cell) and grid.can_fertilize(cell), "수확 후 재배 상태 초기화")
		check(hits == sample[1], "비료별 100개 눈금 중 %d개가 희귀" % sample[1])

func run() -> void:
	var scene = preload("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var grid = scene.grid
	var inv = scene.inventory
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	player.set_physics_process(false)
	scene.set_process(false)
	check_odds(inv)
	work.rare_harvested.connect(func(_cell: Vector2i, tex: Texture2D): pickups.append(tex))
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	for entry in SAMPLES:
		var base: String = entry[0]
		var id: String = entry[1]
		var rare = inv.catalog[id]
		var crop = inv.catalog[base + "_seed"].crop
		grid.plant(cell, base + "_seed")
		grid.water(cell)
		grid.rarity_rng.seed = roll_seeds[1]
		grid.advance_growth(crop.growth_seconds)
		check(grid.harvest_id(cell) == id and view._ripe_glints[cell].get_child_count() == 1, "희귀 성숙 외형과 반짝임")
		check(rare.display_name == entry[2] and rare.icon == crop.rare_art and rare.icon != inv.catalog[base].icon and crop.required_cells == Vector2i.ONE, "포기 하나와 고유 아이콘")
		check(rare.is_rare_produce and rare.sell_price == entry[3] and rare.sell_price == 5 * inv.catalog[base].sell_price, "일반 품목 단가의 5배")
		Fixture.stand_by(player, cell)
		var before := pickups.size()
		inv.add_item(id, 99)
		check(not work.try_start() and grid.can_harvest(cell), "희귀 품목 보유 한도에서는 수확 보류")
		inv.sell({id: 99})
		check(work.try_start(), "희귀 수확 시작")
		work.advance(0.1)
		work.cancel()
		check(grid.harvest_id(cell) == id and inv.quantity(id) == 0 and pickups.size() == before, "수확 취소 시 판정 유지·연출 없음")
		check(work.try_start(), "취소 후 같은 희귀 작물 수확")
		work.advance(crop.harvest_seconds)
		work.advance(crop.harvest_seconds)
		check(inv.quantity(id) == 1 and inv.quantity(base) == 0 and grid.can_plant(cell), "희귀 수확물 한 개만 가방에 지급")
		check(pickups.size() == before + 1 and pickups.back() == rare.icon, "완료 때만 획득 연출 한 번")
		var funds: int = inv.money
		check(inv.sell({id: 1}) and inv.money == funds + entry[3], "희귀 수확물 판매 정산")
		grid.plant(cell, base + "_seed")
		grid.water(cell)
		grid.rarity_rng.seed = roll_seeds[100]
		grid.advance_growth(crop.growth_seconds)
		Fixture.stand_by(player, cell)
		check(grid.harvest_id(cell) == base and work.try_start(), "같은 칸 재파종 시 일반 작물 가능")
		work.advance(crop.harvest_seconds)
		check(pickups.size() == before + 1 and inv.quantity(base) == 1, "일반 수확에 희귀 연출 없음")
		inv.sell({base: 1})
	grid.plant(cell, "lettuce_seed")
	grid.water(cell)
	grid.rarity_rng.seed = roll_seeds[1]
	grid.advance_growth(60)
	check(grid.remove_crop(cell) and not grid.is_rare(cell), "해충 피해로 제거할 때도 희귀 상태 삭제")
	await create_timer(0.9).timeout
	scene.free()
	await process_frame
	print("희귀 작물 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
