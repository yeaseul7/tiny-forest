extends SceneTree

const Grid = preload("res://features/farm/farm_grid.gd")
const Fixture = preload("res://tests/work_fixture.gd")
const SAMPLES = [
	["minari", "flowering_minari", "꽃미나리"],
	["lettuce", "giant_lettuce", "거대 상추"],
	["spinach", "red_spinach", "붉은 시금치"],
	["young_radish", "twin_radish", "쌍둥이 열무"],
	["pea", "golden_pea", "황금 완두콩"],
	["scallion", "rare_scallion", "다복쪽파"],
	["cucumber", "rare_cucumber", "갈고리 오이"],
	["autumn_radish", "rare_autumn_radish", "두 갈래 가을무"],
	["bomdong", "rare_bomdong", "금심 봄동"],
	["strawberry", "rare_strawberry", "백설 딸기"],
	["zucchini", "rare_zucchini", "황금 애호박"],
	["sweet_potato", "rare_sweet_potato", "쌍둥이 고구마"],
	["winter_carrot", "rare_winter_carrot", "루비 겨울당근"],
]
var failures := 0
var checks := 0
var roll_seeds := {}
var pickups: Array[Texture2D] = []

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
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
	for sample in [["", 5], ["fertilizer", 15], ["bone_meal", 20], ["bat_guano", 30]]:
		var hits := 0
		for roll: int in roll_seeds:
			grid.plant(cell, "spinach_seed")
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
	grid.events.draw = func(): return 100
	var inv = scene.inventory
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var view = scene.get_node("Farm/FarmView")
	var pickup: AudioStreamPlayer = scene.get_node("GatherPickup")
	player.set_physics_process(false)
	scene.set_process(false)
	check_odds(inv)
	inv.add_item("mattock")
	inv.assign_slot(1, "mattock")
	inv.select_slot(1)
	work.rare_harvested.connect(func(_cell: Vector2i, tex: Texture2D): pickups.append(tex))
	var cell: Vector2i = grid.bed_rect.get_center()
	grid.till(cell)
	for entry in SAMPLES:
		var base: String = entry[0]
		var id: String = entry[1]
		var rare = inv.catalog[id]
		var crop = inv.catalog[base + "_seed"].crop
		grid.season_id = crop.seasons[0]
		grid.plant(cell, base + "_seed")
		grid.water(cell)
		grid.rarity_rng.seed = roll_seeds[1]
		grid.advance_growth(crop.growth_seconds)
		check(grid.harvest_id(cell) == id and view._ripe_glints[cell].get_child_count() == 1, "희귀 성숙 외형과 반짝임")
		check(rare.display_name == entry[2] and rare.icon == (crop.rare_icon if crop.rare_icon else crop.rare_art) and rare.icon != inv.catalog[base].icon and crop.required_cells == Vector2i.ONE, "포기 하나와 고유 아이콘")
		check(rare.is_rare_produce and rare.sell_price == 2 * inv.catalog[base].sell_price, "일반 품목 단가의 2배")
		Fixture.stand_by(player, cell)
		var before := pickups.size()
		inv.add_item(id, inv.available(id))
		check(not work.try_start() and grid.can_harvest(cell), "희귀 수확물의 수납 공간이 없으면 수확 보류")
		inv.sell({id: inv.quantity(id)})
		check(work.try_start(), "희귀 수확 시작")
		var prior_count: int = inv.progression.history.count("harvest")
		work.advance(0.1)
		inv.select_slot(0)
		work.advance(10)
		check(work.state == work.State.CANCELLED and inv.progression.history.count("harvest") == prior_count, "장비 변경으로 희귀 수확 취소 시 행동 기록 보존")
		inv.select_slot(1)
		check(grid.harvest_id(cell) == id and inv.quantity(id) == 0 and pickups.size() == before, "수확 취소 시 판정 유지·연출 없음")
		check(work.try_start(), "취소 후 같은 희귀 작물 수확")
		var seconds: float = inv.selected_item().tilling_tool.harvest_seconds(crop.harvest_seconds)
		work.advance(seconds - 0.01)
		check(work.is_working() and grid.is_rare(cell), "희귀 작물도 동일한 수확 시간 적용")
		# 이 테스트에서는 프레임을 기다리지 않으므로 이전 일반 수확음을 끈다.
		pickup.stop()
		work.advance(0.011)
		work.advance(10)
		check(inv.quantity(id) == 1 and inv.quantity(base) == 0 and (grid.harvest_count(cell) == 1 if crop.harvests_per_plant > 1 else grid.can_plant(cell)), "희귀 수확물 한 개만 가방에 지급")
		check(pickups.size() == before + 1 and pickups.back() == rare.icon, "완료 때만 획득 연출 한 번")
		check(not pickup.playing, "희귀 수확에는 공통 획득음을 겹쳐 재생하지 않음")
		var funds: int = inv.money
		check(inv.sell({id: 1}) and inv.money == funds + (2 * inv.catalog[base].sell_price), "희귀 수확물 판매 정산")
		if crop.harvests_per_plant == 1:
			check(grid.plant(cell, base + "_seed"), "일회 수확 작물 재파종")
		grid.water(cell)
		grid.rarity_rng.seed = roll_seeds[100]
		grid.advance_growth(crop.growth_seconds)
		Fixture.stand_by(player, cell)
		check(grid.harvest_id(cell) == base and work.try_start(), "같은 칸 재파종 시 일반 작물 가능")
		work.advance(crop.harvest_seconds)
		check(pickups.size() == before + 1 and inv.quantity(base) == 1, "일반 수확에 희귀 연출 없음")
		inv.sell({base: 1})
		grid.remove_crop(cell)
	grid.plant(cell, "lettuce_seed")
	grid.water(cell)
	grid.rarity_rng.seed = roll_seeds[1]
	grid.advance_growth(70)
	check(grid.remove_crop(cell) and not grid.is_rare(cell), "작물을 제거할 때도 희귀 상태 삭제")
	await create_timer(0.9).timeout
	scene.free()
	await process_frame
	print("희귀 작물 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
