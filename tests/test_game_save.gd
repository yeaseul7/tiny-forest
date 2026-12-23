extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Save := preload("res://game/game_save.gd")
var failures := 0
var checks := 0
var path := ""

func _initialize() -> void:
	preload("res://config/farm_weeds.tres").set("chance_percent", 0) # 이 테스트는 잡초 없는 밭을 사용한다.
	# 이 테스트는 둘째 날 저장을 다루므로, 그날 고정된 비가 마른 경작지를 적시지 않게 맑음으로 바꾼다.
	var forecast: Resource = preload("res://config/weather/forecast.tres")
	forecast.fixed_days[1] = "clear"
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func open_farm(web_session := false) -> Node:
	var game = MAIN.instantiate()
	if web_session:
		game._web_session = true
	game.save_path = path
	game.legacy_calendar_path = path + ".legacy"
	# 실제 경과 프레임을 고정하고 필요한 플레이 시간만 주입한다.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(game)
	await scene_changed
	game.grid.events.draw = func(): return 100
	return game

func plant(grid: RefCounted, cell: Vector2i, seed_id: String) -> void:
	check(grid.till(cell) and grid.plant(cell, seed_id), "경작과 파종")

func prepare() -> void:
	var legacy := FileAccess.open(path + ".legacy", FileAccess.WRITE)
	legacy.store_double(899.5)
	legacy.close()
	var game = await open_farm()
	var woody_lot: Rect2i = game.grid.woody_lot
	var roof: String = game.grid.cabin_color
	var lot: Rect2i = game.grid.cabin_lot
	check(lot.has_area() and game.grid.CABIN_COLORS.has(roof), "새 농장에는 네 지붕색 중 하나의 시작집 배치")
	var wall := lot.end - Vector2i.ONE
	check(not game.grid.can_move(wall + Vector2i.DOWN, wall), "시작집 정면 벽 통과 차단")
	check(not game.grid.can_place_chest(wall, wall + Vector2i.DOWN), "시작집과 겹치는 설치 차단")
	game.get_node("Farm/Player").stamina.spend(63.75)
	check(game._save_game(), "제작대 설치 전 시작 소지품 저장")
	unload_current_scene()
	await process_frame
	var old_save := Save.new()
	old_save.path = path
	var previous := old_save.read(path)
	check(previous.farm.cabin_color == roof and previous.farm.cabin_origin == lot.position, "시작집 색과 위치 저장")
	game = await open_farm()
	check(game.grid.woody_lot == woody_lot, "재접속 후 우디 집 위치 복원")
	check(game.get_node("Farm/Player").stamina.current == 36.25, "소수점 기력 복원")
	check(game.grid.cabin_color == roof and game.grid.cabin_lot == lot, "불러온 농장에 같은 지붕색과 집터 복원")
	unload_current_scene()
	await process_frame
	previous.farm.erase("cabin_color")
	previous.erase("stamina")
	previous.farm.erase("cabin_origin")
	previous["first_workbench_goal"] = true
	check(old_save.write(previous), "제작대 목표가 켜진 이전 형식의 저장 준비")
	game = await open_farm()
	check(game.grid.cabin_lot.has_area(), "이전 저장에도 시작집 배치")
	check(game.get_node("Farm/Player").stamina.current == 100, "이전 저장은 기력 가득 채워 시작")
	check(not game.has_node("HUD/WorkbenchGoal") and game.inventory.quantity("workbench") == 1, "옛 목표 표시 없이 설치 전 소지품 복원")
	check(game._save_game() and not old_save.read(path).has("first_workbench_goal"), "다시 저장하면 사용하지 않는 목표 표시 상태 정리")
	var inv = game.inventory
	var grid = game.grid
	var cell: Vector2i = grid.bed_rect.get_center()
	check(game.calendar.played_seconds == 899.5, "이전 달력 파일에서 경과 시간 이관")
	plant(grid, cell, "lettuce_seed")
	grid.water(cell)
	grid.fertilize(cell, inv.catalog.bat_guano)
	var rng := RandomNumberGenerator.new()
	var seed_value := 0
	while true:
		rng.seed = seed_value
		if rng.randi_range(1, 100) <= 30:
			break
		seed_value += 1
	grid.rarity_rng.seed = seed_value
	game._process(70)
	check(grid.is_rare(cell), "성숙한 희귀 작물 준비")
	plant(grid, cell + Vector2i.LEFT, "spinach_seed")
	grid.water(cell + Vector2i.LEFT)
	grid.fertilize(cell + Vector2i.LEFT)
	plant(grid, cell + Vector2i.RIGHT, "pea_seed")
	game._process(9)
	inv.assign_slot(0, "workbench")
	check(grid.place_workbench(Vector2i(7, 6), Vector2i(7, 7), inv, grid.BenchFacing.WEST), "방향이 있는 제작대 설치")
	var standing: Vector2i = grid.home.position + Vector2i(2, 2)
	inv.add_item("wooden_chest", 2)
	inv.assign_slot(0, "wooden_chest")
	check(grid.place_chest(standing + Vector2i.RIGHT, standing, inv, 2) and grid.place_chest(standing + Vector2i.UP, standing, inv, 3), "서로 다른 방향으로 상자 2개 설치")
	if grid.chests.size() == 2:
		grid.chests[standing + Vector2i.RIGHT].store.put_at(5, "vine", 11)
		grid.chests[standing + Vector2i.RIGHT].store.put_at(6, "wild_raspberry", 2)
		grid.chests[standing + Vector2i.UP].store.put_at(9, "wood", 25)
	for id in ["spinach", "lettuce", "young_radish", "cucumber_seed"]:
		inv.add_item(id)
	# 즉시 종료하는 시험에서는 숙련도 모델만 갱신하고 레벨업 음원은 재생하지 않는다.
	inv.progression.level_up.disconnect(game._show_level)
	inv.progression.restore({"levels": {"foraging": 3, "logging": 2, "farming": 2}})
	inv.progression.record_action("harvest", "spinach", "spinach")
	inv.money = 100
	check(inv.purchase("recipe_mattock"), "추가 제작법 구매")
	inv.add_item("wood", 67)
	inv.assign_slot(1, "wood")
	inv.select_slot(1)
	inv.grant_reward("fertilizer", 100)
	check(inv.quantity("fertilizer") == 100 and inv._waiting_rewards.is_empty(), "비료 100개 보상을 총량 제한 없이 수령")
	var forage = game.get_node("Farm/Forage")
	var picked: Vector2i = grid.forage.find_key(inv.catalog.shepherds_purse)
	check(grid.gather(picked, inv) and forage._pending.size() == 1, "채집물 재생성 대기")
	var stone: Vector2i = grid.forage.find_key(inv.catalog.pebble)
	check(grid.gather(stone, inv), "공통 채집물 재생성 대기")
	inv.add_item("pebble", 1)
	check(inv.transfer(grid.chests[standing + Vector2i.RIGHT].store, true, inv.SLOT_COUNT + inv.bag_index("pebble"), 1, 2), "저장 전 돌멩이를 상자와 가방에 하나씩 분리")
	var tree: Vector2i = grid.tree_feet.keys()[0]
	check(grid.fell_tree(tree, grid.cell_center(cell)), "벌목과 나무 재생성 대기")
	game.get_node("Farm/Player").position = grid.cell_center(standing) + Vector2(1.25, 2.5)
	game.get_node("Farm/Player").facing = Vector2i.LEFT
	inv.money = 187
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(Save.new().read(path).get("inventory", {}).get("money") == 187, "포커스 이탈 저장")
	inv.money = 193
	if "--prepare" in OS.get_cmdline_user_args():
		return # 운영 경로와 동일하게 프로세스 종료 알림으로 최종 저장한다.
	unload_current_scene()
	await process_frame

func check_web_session() -> void:
	# prepare()가 남긴 농장과 백업, 이전 달력이 모두 있는 브라우저를 재현한다.
	var originals := {}
	for suffix in ["", ".bak", ".legacy"]:
		originals[suffix] = FileAccess.get_file_as_bytes(path + suffix)
	var game = await open_farm(true)
	var frame := game.get_node("HUD/Controls/Popup/Frame")
	check(frame.get_node("WebNotice").visible and not frame.get_node("SaveAndExit").visible, "웹 도움말에 저장 버튼 대신 안내 표시")
	check(game.inventory.money == 0 and game.calendar.played_seconds == 0.0, "웹은 저장된 지갑과 날짜를 무시")
	check(game.get_node("FirstGreeting").phase == game.Greeting.Phase.APPROACH and game._hall_intro, "웹은 마을회관 첫 인사로 시작")
	check(game.inventory.quantity("workbench") == 0 and game.inventory.quantity("spinach_seed") == 0, "웹에서도 입주 선물은 대화 중 지급")
	game.inventory.money = 77
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not game._save_game() and game.inventory.money == 77, "탭 전환 시 현재 플레이를 유지하고 저장 생략")
	unload_current_scene()
	await process_frame
	for suffix in originals:
		check(originals[suffix] == FileAccess.get_file_as_bytes(path + suffix), "웹 종료 후 원본 보존 " + suffix)
	var original_path := path
	path += ".web"
	game = await open_farm(true)
	check(game.inventory.money == 0 and game.calendar.played_seconds == 0.0, "기록 없는 웹도 첫날부터 시작")
	unload_current_scene()
	await process_frame
	check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), "웹 종료 시 새 저장과 백업을 만들지 않음")
	path = original_path

func verify(expected_money := 193) -> void:
	var game = await open_farm()
	check(not game.has_node("HUD/WorkbenchGoal"), "제작대가 있는 농장 재접속 시 첫 목표 종료 유지")
	var grid = game.grid
	var inv = game.inventory
	var cell: Vector2i = grid.bed_rect.get_center()
	var standing: Vector2i = grid.home.position + Vector2i(2, 2)
	var growing := cell + Vector2i.LEFT
	var dry := cell + Vector2i.RIGHT
	check(game.calendar.played_seconds == 978.5 and game.calendar.day == 2, "오프라인 시간 제외")
	check(grid.planted_seed(growing) == "spinach_seed" and grid.is_watered(growing) and grid.is_fertilized(growing) and is_equal_approx(grid._growth_elapsed.get(growing, -1.0), 10.0), "성장량과 물·비료")
	check(grid.planted_seed(dry) == "pea_seed" and not grid.is_watered(dry) and grid._growth_elapsed.get(dry) == 0.0, "급수 전 씨앗")
	check(grid.can_harvest(cell) and grid.is_rare(cell) and grid.harvest_id(cell) == "giant_lettuce", "희귀 성숙 결과")
	check(game.get_node("Farm/FarmView")._ripe_glints.has(cell), "성숙 표시 재구성")
	check(inv.money == expected_money and inv.bag_size() == 30 and inv.selected_slot == 1 and inv.selected_id() == "wood", "최종 소지금·확장 가방·선택 퀵슬롯")
	check(inv.store.count_at(1) == 50 and inv.quantity("wood") == 67 and inv.slot_item(2) == "spinach_seed" and inv.slot_item(3) == "watering_can", "스택·나머지 퀵슬롯 보존")
	check(inv.progression.learned.has("recipe_felling_axe") and inv.progression.history.count("harvest") == 1 and inv.progression.learned.has("recipe_mattock"), "숙련도·제작법")
	check(inv.quantity("fertilizer") == 100 and inv._waiting_rewards.is_empty(), "99개 초과 비료를 중복 지급 없이 복원")
	check(game.get_node("Farm/Player").position == grid.cell_center(standing) + Vector2(1.25, 2.5) and game.get_node("Farm/Player").facing == Vector2i.LEFT, "플레이어 위치와 방향")
	check(grid.bench_facing == grid.BenchFacing.WEST and game.get_node("Farm/Workbench").visible and not grid.can_move(Vector2i(8, 6), Vector2i(7, 6)) and inv.quantity("workbench") == 0, "설치한 제작대 표시·충돌·아이템 보존")
	check(grid.chests.size() == 2 and grid._next_chest_id == 3 and inv.quantity("wooden_chest") == 0, "상자 ID와 설치 수량")
	if grid.chests.size() == 2:
		var first = grid.chests[standing + Vector2i.RIGHT]
		var second = grid.chests[standing + Vector2i.UP]
		check(first.facing == 2 and second.facing == 3, "재실행 후 상자별 설치 방향 보존")
		check(first.id == 1 and first.store.item(5) == "vine" and first.store.count_at(5) == 11 and second.id == 2 and second.store.item(9) == "wood" and second.store.count_at(9) == 25, "상자별 슬롯 위치·품목·수량")
		check(inv.transfer(first.store, false, 6, 2) and inv.sell({"wild_raspberry": 2}) and inv.money == expected_money + 12, "재실행 후 봄에 상자의 여름 산딸기 판매")
	check(inv.sell({"spinach": 1, "lettuce": 1, "young_radish": 1}) and inv.money == expected_money + 12 + 76, "기존 품목 ID로 복원한 작물의 새 판매가")
	check(game.get_node("Farm/Forage")._pending.any(func(entry): return entry.item.id == "shepherds_purse"), "제철 채집물 재생성 예약 복원")
	var forage = game.get_node("Farm/Forage")
	check(inv.quantity("pebble") == 1 and grid.chests[standing + Vector2i.RIGHT].store.total("pebble") == 1, "재실행 후 가방·상자 돌멩이 수량")
	check(grid.forage.values().count(inv.catalog.pebble) == 15 and forage._pending.any(func(entry): return entry.item == inv.catalog.pebble and is_equal_approx(entry.remaining, grid.layout.pebble_respawn_seconds)), "저장된 돌멩이 15개와 남은 재생성 시간")
	check(grid.felled_cells.size() == 1 and grid.pending_tree_regrowth.size() == 1 and forage._pending.size() == 2, "숲과 채집물 대기 보존")
	game._process(44.99)
	check(not grid.can_harvest(growing), "남은 실제 플레이 45초 전")
	game._process(0.02)
	check(grid.can_harvest(growing) and grid.is_rare(cell) and grid._growth_elapsed.get(dry) == 0.0, "남은 시간 후 성숙·희귀 결과 고정·마른 작물 정지")
	unload_current_scene()
	await process_frame

# 파일 형식이 같아도 예전 작물에는 성장 시간 필드가 없었다.
func prepare_legacy_copy() -> void:
	var save := Save.new()
	var data := save.read(path)
	data.inventory.progression.requested_recipe = "recipe_mattock"
	for plot: Dictionary in data.farm.crops:
		plot.erase("growth_seconds")
		if plot.seed == "lettuce_seed":
			plot.growth = 70.0
	path += ".oldformat"
	save.path = path
	check(save.write(data), "이전 작물 필드로 저장 파일 작성")

# 사계절에 오이를 심던 버전의 봄 저장 파일을 재현한다.
func check_preseason_crop_file() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(original)
	for plot: Dictionary in data.farm.crops:
		if plot.seed == "spinach_seed":
			plot.seed = "cucumber_seed"
			plot.growth = 32.5
			plot.growth_seconds = 65
	path += ".spring-cucumber"
	save.path = path
	check(save.write(data), "이전 버전 봄 오이 저장 파일 작성")
	var game = await open_farm()
	var grid = game.grid
	var cell: Vector2i = grid.bed_rect.get_center() + Vector2i.LEFT
	check(grid.season_id == "spring" and grid.planted_seed(cell) == "cucumber_seed" and game.inventory.quantity("cucumber_seed") == 1, "파종 계절 변경 후 기존 밭·가방 오이 복원")
	check(grid.is_watered(cell) and grid.is_fertilized(cell) and is_equal_approx(grid._growth_elapsed[cell], 37.5), "65초 기준 절반 자란 오이를 75초 기준으로 복원")
	grid.advance_growth(33.75)
	check(grid.can_harvest(cell) and grid.harvest(cell) and not grid.plant(cell, "cucumber_seed"), "봄에 이전 오이 수확 후 재파종 거절")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	path = original

# 회차가 없던 120초 완두콩 파일을 열고, 이후 각 시점에서 실제 파일을 다시 연다.
func check_repeat_crop_file() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(original)
	var cell := Vector2i.ZERO
	for plot: Dictionary in data.farm.crops:
		if plot.seed == "pea_seed":
			cell = Vector2i(plot.cell[0], plot.cell[1])
			plot.erase("harvest_count")
			plot.erase("growth_seconds")
			plot.growth = 120.0
			plot.rare = true
			data.farm.watered.append(plot.cell)
	if "recipe_felling_axe" not in data.inventory.progression.recipes:
		data.inventory.progression.recipes.append("recipe_felling_axe")
	data.inventory.progression.recipes.erase("recipe_fertilizer")
	data.erase("fertilizer_lesson")
	data.inventory.progression.recipes.append("recipe_twig")
	data.inventory.progression.erase("levels")
	data.inventory.progression.erase("history")
	data.inventory.progression.xp = {"farming": 240, "logging": 120, "foraging": 108}
	var legacy_items := ["pea_seed", "felling_axe"]
	for index in range(data.inventory.quick_slot_count, data.inventory.slots.size()):
		if data.inventory.slots[index].is_empty():
			data.inventory.slots[index] = {"id": legacy_items.pop_back(), "count": 1}
			if legacy_items.is_empty():
				break
	path = original + ".repeat"
	save.path = path
	check(save.write(data), "회차가 없는 이전 완두콩·도끼 저장")
	var game = await open_farm()
	var grid = game.grid
	var evidence: Dictionary = game.inventory.progression.history.records.duplicate()
	check(evidence.get("chop//", 0) > 0 and not evidence.has("chop//axe") and evidence.get("gather/pebble/", 0) == 1, "확인된 벌목·채집 기록과 알 수 없는 도구 구분")
	check(evidence.get("fertilize/spinach/planted", 0) == 1 and game.inventory.progression.history.count("craft") == 0, "작물의 비료 기록만 복원하고 보유 도끼로 제작을 추정하지 않음")
	check(grid.can_harvest(cell) and grid.is_rare(cell) and grid.harvest_count(cell) == 0, "구버전 완두콩 성숙도와 희귀 판정 유지")
	check(game.inventory.progression.level("farming") == 2 and game.inventory.quantity("pea_seed") == 1 and game.inventory.purchase_error("pea_seed").contains("Lv.4"), "이전 경험치·보유 씨앗 복원과 새 구매 조건 적용")
	check(game.inventory.quantity("felling_axe") == 1 and game.inventory.progression.learned.has("recipe_felling_axe"), "구버전 도끼와 배운 제작법 유지")
	check(game.inventory.progression.learned.has("recipe_fertilizer") and game.inventory.quantity("fertilizer") == 100, "이전 저장에 시작 비료 제작법을 추가하고 기존 수량 보존")
	check(not game.inventory.progression.learned.has("recipe_twig"), "이전 저장에서 배운 나뭇가지 가공 제작법은 장작 받침대로 이전되어 목록에서 제외")
	check(grid.harvest(cell), "이전 포기의 첫 수확")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	check(game.inventory.progression.history.records == evidence, "새 형식 재접속에서 이전 행동 기록 중복 반영 방지")
	check(not grid.is_watered(cell) and not grid.is_rare(cell) and grid.harvest_count(cell) == 1, "중간 수확 후 재접속 · 재급수 대기와 남은 1회")
	check(grid.water(cell), "재급수")
	grid.advance_growth(12.5)
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	check(grid.is_watered(cell) and grid.harvest_count(cell) == 1 and is_equal_approx(grid._growth_elapsed[cell], 12.5), "재성장 시간과 급수 상태 복원")
	grid.rarity_rules = grid.rarity_rules.duplicate()
	grid.rarity_rules.unfertilized_percent = 100
	grid.advance_growth(22.5)
	var rng_state: int = grid.rarity_rng.state
	unload_current_scene()
	await process_frame
	game = await open_farm()
	grid = game.grid
	grid.advance_growth(0.1)
	check(grid.can_harvest(cell) and grid.is_rare(cell) and grid.rarity_rng.state == rng_state and grid.harvest_id(cell) == "golden_pea", "다시 연 성숙 회차의 희귀 결과와 난수 보존")
	check(grid.harvest(cell) and grid.can_plant(cell), "마지막 수확 후 빈 경작지")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	path = original

# 이전에 Lv.1에서 심은 포기도 남은 회차는 파일에서 이어 간다.
func check_common_crop_file() -> void:
	var original := path
	var save := Save.new()
	for id in ["lettuce", "scallion", "minari"]:
		var data := save.read(original)
		var seed: String = id + "_seed"
		var crop: Resource = load("res://config/crops/" + id + ".tres")
		var cell := Vector2i.ZERO
		for plot: Dictionary in data.farm.crops:
			if plot.seed == "lettuce_seed":
				cell = Vector2i(plot.cell[0], plot.cell[1])
				plot.seed = seed
				plot.growth = float(crop.growth_seconds)
				plot.growth_seconds = crop.growth_seconds
				plot.erase("harvest_count")
		data.inventory.progression.levels.farming = 4 if id == "minari" else 1
		data.inventory.progression.farming_xp = 240 if id == "minari" else 0
		data.inventory.slots[5] = {"id": seed, "count": 2}
		data.farm.chests[0].slots[7] = {"id": seed, "count": 3}
		path = original + "." + id
		save.path = path
		check(save.write(data), "호환성 검사용 포기 저장 " + id)
		for cycle in crop.harvests_per_plant:
			var game = await open_farm()
			var grid = game.grid
			var inv = game.inventory
			var chest: Dictionary = data.farm.chests[0]
			check(inv.slot_item(5) == seed and inv.quantity(seed) == 2 and grid.chests[Vector2i(chest.x, chest.y)].store.total(seed) == 3, "이전 씨앗 ID·퀵슬롯·상자 복원")
			if cycle == 0:
				check(inv.progression.level("farming") == data.inventory.progression.levels.farming and (id == "minari" or inv.required_level(seed) > inv.progression.level("farming")), "해금 전 포기와 이전 숙련도 복원")
			else:
				check(grid.harvest_count(cell) == cycle and grid.is_watered(cell) and is_equal_approx(grid._growth_elapsed[cell], 5.0), "재접속 후 급수·남은 회차와 성장 시간 복원")
				grid.advance_growth(crop.regrowth_seconds - 5)
			check(grid.can_harvest(cell) and grid.harvest(cell), "복원한 포기 수확 " + id)
			if cycle + 1 < crop.harvests_per_plant:
				check(grid.water(cell), "다음 회차 급수")
				grid.advance_growth(5.0)
			else:
				check(grid.can_plant(cell), "마지막 회차 뒤 경작지 복원")
			unload_current_scene()
			await process_frame
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(path + suffix)
	path = original

func check_legacy_bag_files() -> void:
	var original := path
	var save := Save.new()
	for sample in [[18, 0, 18], [18, 54, 24], [24, 125, 30]]:
		var data := save.read(original)
		data.inventory.slots = data.inventory.slots.slice(0, 4) + data.inventory.slots.slice(data.inventory.quick_slot_count)
		data.inventory.erase("quick_slot_count")
		var slots: Array = data.inventory.slots
		check(slots.slice(4 + sample[0]).all(func(entry): return entry.is_empty()), "구버전 가방 픽스처의 원래 슬롯 보존")
		slots.resize(4 + sample[0])
		for i in range(4, slots.size()):
			if slots[i].is_empty():
				slots[i] = {"id": "wooden_chest", "count": 1}
				break
		data.farm.erase("bundles")
		for chest in data.farm.chests:
			chest.erase("facing")
		data.inventory.progression.recipes.erase("recipe_twig_bundle")
		if "recipe_wooden_chest" not in data.inventory.progression.recipes:
			data.inventory.progression.recipes.append("recipe_wooden_chest")
		data.inventory.progression.erase("levels")
		data.inventory.progression.erase("history")
		data.inventory.progression.xp = {"foraging": sample[1], "logging": 120, "farming": 400}
		path = original + ".bag%d" % sample[0]
		save.path = path
		check(save.write(data), "구버전 가방 파일 기록")
		var legacy_file := FileAccess.open(path, FileAccess.READ_WRITE)
		legacy_file.seek(4)
		legacy_file.store_32(1)
		legacy_file.close()
		for launch in 2:
			var game = await open_farm()
			var inv = game.inventory
			check(not inv.progression.learned.has("recipe_twig_bundle") and inv.progression.learned.has("recipe_wooden_chest"), "구버전 저장의 레벨과 무관하게 기록된 상자 제작법만 복원")
			var chest_cell: Vector2i = game.grid.home.position + Vector2i(3, 2)
			check(game.grid.chests[chest_cell].facing == 0, "방향이 없는 구버전 상자는 기존 정면으로 복원")
			check(inv.quantity("wooden_chest") == 1 and game.grid.chests.size() == 2 and game.grid.chests[chest_cell].store.total("vine") == 11 and game.grid.bundles.is_empty(), "소지 상자와 설치한 상자 내용물 보존")
			check(inv.bag_size() == sample[2] and not inv.progression.snapshot().has("xp") and inv.selected_id() == "wood" and inv.store.slots.slice(0, 4) == slots.slice(0, 4) and inv.store.slots.slice(4, inv.SLOT_COUNT).all(func(entry): return entry.is_empty()) and inv.store.slots.slice(inv.SLOT_COUNT, inv.SLOT_COUNT + sample[0]) == slots.slice(4), "%d칸 저장의 %d번째 실행 · 누적 XP·가방·퀵슬롯" % [sample[0], launch + 1])
			unload_current_scene()
			await process_frame
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path + ".bak")
	path = original

func check_mastery_save() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(path)
	path += ".mastery"
	save.path = path
	var progress: Dictionary = data.inventory.progression
	progress.xp_version = 3
	progress.levels = {"farming": 4, "foraging": 5}
	progress.farming_xp = 7548
	progress.foraging_xp = 1020
	progress.unread_levels = {"foraging": 5}
	var slots: Array = data.inventory.slots
	while slots.size() < data.inventory.quick_slot_count + 42:
		slots.append({})
	slots[-1] = {"id": "vine", "count": 4}
	check(save.write(data), "Lv.4 절반과 기존 최고 레벨 저장 준비")
	var game = await open_farm()
	var inv = game.inventory
	check(inv.progression.levels == progress.levels and inv.progression.xp == {"farming": 5300, "foraging": 800}, "이전 레벨·구간 진행률과 Lv.5 시작점으로 이관")
	check(inv.progression.unread_levels == progress.unread_levels and inv.bag_size() == 42 and inv.bag_item(41) == "vine", "기존 미확인 승급과 가방 마지막 칸 보존")
	check(game._save_game(), "이관한 저장 기록")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	inv = game.inventory
	check(inv.progression.xp == {"farming": 5300, "foraging": 800}, "이관 후 재실행 시 이중 환산 없음")
	inv.progression.record_action("gather", "twig", "", 3600)
	inv.progression.record_action("till", "", "", 47200)
	check(inv.bag_size() == 60 and inv.move_to_bag("vine", 59, -1, 41) and game._save_game(), "두 분야 Lv.10과 소지품 60번째 칸 저장")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	inv = game.inventory
	check(inv.progression.levels == {"farming": 10, "foraging": 10} and inv.bag_item(59) == "vine", "최고 레벨과 가방 마지막 칸 복원")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	path = original

func check_old_mattocks() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(path)
	path += ".old-mattocks"
	save.path = path
	var slots: Array = data.inventory.slots
	for i in range(data.inventory.quick_slot_count, slots.size()):
		slots[i] = {"id": "vine", "count": 50}
	slots[0] = {"id": "mattock", "count": 1}
	slots[1] = {"id": "clearing_mattock", "count": 1}
	data.inventory.selected_slot = 1
	data.inventory.waiting_rewards = {"clearing_mattock": 1}
	var chest: Dictionary = data.farm.chests[0]
	chest.slots[0] = {"id": "clearing_mattock", "count": 1}
	check(save.write(data), "구형 괭이가 있는 가방과 상자 저장")
	for launch in 2:
		var game = await open_farm()
		var inv = game.inventory
		check(inv.selected_id() == "mattock" and inv.quantity("mattock") == 1, "구형 괭이 선택 슬롯과 중복 등록 처리")
		check(inv.snapshot().waiting_rewards.get("mattock") == 2, "가방 만석일 때 여분 실물과 대기 보상 수량 보존")
		check(game.grid.chests[Vector2i(chest.x, chest.y)].store.total("mattock") == 1, "상자 안 개간괭이 변환")
		if launch == 1:
			check(inv.sell({"vine": 50}) and inv.quantity("mattock") == 2, "공간을 비우면 여분 괭이 지급")
		unload_current_scene()
		await process_frame
	# 가방에 자리가 있을 때는 기존 괭이를 선택한 상태로 두고 다른 한 개를 즉시 옮긴다.
	var quick_count: int = data.inventory.quick_slot_count
	slots[quick_count] = {}
	slots[quick_count + 1] = {"id": "clearing_mattock", "count": 1}
	data.inventory.selected_slot = 0
	data.inventory.waiting_rewards = {}
	check(save.write(data), "빈칸이 있는 이전 괭이 저장")
	var restored = await open_farm()
	var inv = restored.inventory
	check(inv.selected_slot == 0 and inv.selected_id() == "mattock" and inv.store.item(1).is_empty(), "기존 괭이 등록 우선")
	check(inv.quantity("mattock") == 3 and inv.store.item(quick_count) == "mattock" and inv.store.item(quick_count + 1) == "mattock", "여분을 빈칸으로 이동하고 가방의 개간괭이도 변환")
	unload_current_scene()
	await process_frame
	path = original
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(save.path + suffix)

func check_old_twig_bundles() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(path)
	path += ".old-twigs"
	save.path = path
	data.inventory.slots = data.inventory.slots.slice(0, 4) + data.inventory.slots.slice(data.inventory.quick_slot_count)
	data.inventory.erase("quick_slot_count")
	var bag: Array = data.inventory.slots
	for i in range(4, bag.size()):
		bag[i] = {"id": "vine", "count": 50}
	bag[0] = {"id": "twig", "count": 47}
	bag[1] = {"id": "twig_bundle_5", "count": 1}
	bag[4] = {"id": "twig_bundle_5", "count": 11}
	data.inventory.waiting_rewards = {"twig_bundle_5": 2, "twig": 1}
	var chest: Dictionary = data.farm.chests[0]
	for i in chest.slots.size():
		chest.slots[i] = {"id": "vine", "count": 50}
	chest.slots[0] = {"id": "twig_bundle_5", "count": 12}
	var chest_cell := Vector2i(chest.x, chest.y)
	check(save.write(data), "이전 가지 묶음이 있는 가득 찬 가방·퀵슬롯·상자 저장")
	for launch in 2:
		var game = await open_farm()
		var inv = game.inventory
		check(inv.quantity("twig") == 100 and inv.slot_item(0) == "twig" and inv.slot_item(1).is_empty(), "기존 가지 퀵슬롯을 유지하고 중복 없이 가방으로 환원")
		check(game.grid.chests.has(chest_cell) and game.grid.chests[chest_cell].store.total("twig") == 50, "상자에 풀 수 있는 가지는 상자에 유지")
		check(inv._waiting_rewards.get("twig") == 28 and not inv.catalog.has("twig_bundle_5"), "공간이 부족한 가지와 기존 대기분을 보존")
		if launch == 1:
			check(inv.sell({"vine": 50}) and inv.quantity("twig") == 128 and inv._waiting_rewards.is_empty(), "다시 연 뒤 빈칸이 생기면 초과분을 한 번만 지급")
		unload_current_scene()
		await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	path = original

func write_v3(candidate: String, data: Dictionary) -> bool:
	var file := FileAccess.open(candidate, FileAccess.WRITE)
	if file == null:
		return false
	var bytes := var_to_bytes(data)
	file.store_buffer("TFRM".to_ascii_buffer())
	file.store_32(3)
	file.store_32(hash(bytes))
	file.store_buffer(bytes)
	file.close()
	return true

func check_quest_layer_migration() -> void:
	var data := {
		"feast_request": 2,
		"fertilizer_lesson": 7,
		"shop_intro": 5,
		"shop_order_season": "spring",
		"shop_hoe_harvests": 3,
		"shop_hoe_followup_seen": true,
		"shop_wood_request": 1,
		"kimjang_request": 2,
		"inventory": {
			"money": 17,
			"paid_request_rewards": {"headman_workbench": 10, "feast_deliver_lettuce": 30},
			"progression": {"levels": {"farming": 4, "logging": 2}, "completed": ["shop_wood_order"], "recipes": []},
		},
	}
	var original: Dictionary = data.duplicate(true)
	var candidate := path + ".quest-v3"
	check(write_v3(candidate, data), "이전 형식의 의뢰 저장 파일 준비")
	var migrated := Save.new().read(candidate)
	var bag: Dictionary = migrated.inventory
	var progress := preload("res://features/progression/progression.gd").new()
	progress.restore(bag.progression)
	check(bag.money == original.inventory.money and bag.paid_request_rewards == original.inventory.paid_request_rewards, "이미 지급한 제작대 10원과 지갑을 보존")
	check(progress.level("farming") == 4 and progress.learned.has("recipe_felling_axe") and progress.learned.has("recipe_fertilizer"), "기존 레벨을 유지하고 다시 찾아가기 대신 제작법 지급")
	check(not progress.snapshot().has("completed") and not progress.snapshot().has("logging_xp"), "이전 미션과 벌목 경험치 정리")
	check(migrated.shop_intro == 7 and not migrated.has("shop_wood_request"), "받은 제철 씨앗을 중복 지급하지 않고 옛 목재 의뢰 제거")
	var waiting := original.duplicate(true)
	waiting.erase("feast_request")
	waiting.fertilizer_lesson = 0
	waiting.inventory.progression.completed = ["farming_deliver_lettuce"]
	check(write_v3(candidate, waiting), "전달 완료 ID만 남고 비료 수업을 시작하지 않은 저장 준비")
	var recovered := Save.new().read(candidate)
	check(recovered.feast_request == 2 and recovered.fertilizer_lesson == 5 and "recipe_fertilizer" in recovered.inventory.progression.recipes, "다시 찾아가기 없이 전달 상태와 비료 제작법 복구")
	DirAccess.remove_absolute(candidate)

func check_village_layout_upgrade() -> void:
	var original_path := path
	path += ".village-v2"
	var writer := Save.new()
	writer.path = path
	var data := writer.read(original_path)
	var old_grid := preload("res://features/farm/farm_grid.gd").new(Vector2i(64, 64), 32, Vector2i(3, 3),
		preload("res://config/initial_inventory.tres"), 57319, preload("res://config/world_layout_v2.tres"))
	var cell: Vector2i = old_grid.bed_rect.get_center()
	old_grid.till(cell)
	old_grid.plant(cell, "spinach_seed")
	data.farm = old_grid.snapshot()
	data.farm.bench = {"present": true, "cell": [33, 34], "size": [2, 1], "facing": 0}
	data.position = old_grid.cell_center(cell)
	data.forage.active = [{"id": "twig", "cell": [38, 26]}]
	data.forage.pending = []
	data.forage.shake_drops = [{"cell": [38, 26], "count": 3}]
	check(writer.write(data), "2세대 마을 저장 준비")
	var game = await open_farm()
	var grid = game.grid
	var buildings := [grid.cabin_lot.position, grid.cell_at(grid.shop_door), grid.cell_at(grid.headman_door),
		grid.cell_at(grid.woody_door), grid.couple_home.lot.position, grid.cell_at(grid.village_hall.door)]
	check(grid.layout.generation == game.settings.world_layout.generation and buildings == [
		Vector2i(28, 28), Vector2i(38, 33), Vector2i(43, 33), Vector2i(38, 27), Vector2i(43, 25), Vector2i(35, 21)], "구형 저장의 텐트와 주민 건물은 최신 기본 위치로 이관")
	check(grid.planted_seed(cell) == "spinach_seed" and grid.cell_at(grid.bench_bounds.position) == Vector2i(33, 34), "파종한 작물과 설치된 제작대 보존")
	check(game._save_game(), "갱신된 마을 저장")
	var updated := writer.read(path)
	check(updated.forage.shake_drops.size() == 1 and updated.forage.shake_drops[0].count == 3 and updated.forage.shake_drops[0].cell != [38, 26], "목공소와 겹치던 가지 묶음 위치만 변경")
	check(updated.farm.world.generation == game.settings.world_layout.generation and writer.read(path + ".bak").farm.world.generation == 2, "갱신된 지도 저장과 이전 세대 백업")
	unload_current_scene()
	await process_frame
	game = await open_farm()
	check(game.grid.cell_at(game.grid.village_hall.door) == buildings[-1] and game.grid.village_paths.hall_route == updated.farm.hall_route, "재접속해도 회관과 큰길 유지")
	unload_current_scene()
	await process_frame
	path = original_path

func check_old_house_site() -> void:
	var original := path
	var save := Save.new()
	var data := save.read(path)
	var site: Vector2i = data.farm.headman_door
	data.farm.erase("headman_door")
	data.erase("fertilizer_lesson")
	data.feast_request = preload("res://features/greeting/first_greeting.gd").Feast.DELIVERED
	data.inventory.progression.recipes.erase("recipe_fertilizer")
	data.inventory.progression.history["harvest/spinach/spinach"] = 4
	var chest: Dictionary = data.farm.chests[0]
	chest.x = site.x
	chest.y = site.y
	chest.slots[0] = {"id": "clearing_mattock", "count": 1}
	chest.slots[1] = {"id": "spinach", "count": 3}
	path += ".old-house-site"
	save.path = path
	check(write_v3(path, data), "이장님 댁 예정지에 상자가 있는 이전 저장 준비")
	var game = await open_farm()
	var new_door: Vector2 = game.grid.headman_door
	check(game.grid.chests.has(site) and game.grid.headman_lot.has_area() and not game.grid.is_headman_site(site), "상자를 보존하고 빈자리에 집 배치")
	game._save_game()
	unload_current_scene()
	await process_frame
	game = await open_farm()
	var inv = game.inventory
	var chest_store = game.grid.chests[site].store
	check(chest_store.total("mattock") == 1 and inv.progression.learned.has("recipe_fertilizer"), "집터 재배치와 같은 저장에서 예전 괭이와 비료 제작법 복원")
	check(not inv.progression.snapshot().has("completed") and inv.progression.history.count("harvest", "spinach") == 4, "재접속 시 옛 농사 미션을 정리하고 수확 기록 보존")
	check(inv.harvested_quantity("spinach") == 1 and inv.add_item("spinach", 3) and inv.harvested_quantity("spinach") == 1, "이전 상자에 보관한 세 포기는 지급받은 시금치로 대체할 수 없음")
	check(inv.transfer(chest_store, false, chest_store.find("spinach"), 3) and inv.harvested_quantity("spinach") == 4, "이전 상자에서 꺼낸 수확물 출처 복원")
	check(game.grid.headman_door == new_door and game.grid.chests.has(site), "다시 불러와도 집과 상자의 위치 보존")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
	path = original

func run() -> void:
	check_quest_layer_migration()
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] in ["--prepare", "--resume", "--resume-legacy"]:
		path = args[1]
		if args[0] == "--prepare":
			await prepare()
		else:
			if args[0] == "--resume-legacy":
				prepare_legacy_copy()
			await verify()
	else:
		path = args[1] if args.size() == 2 and args[0] == "--roundtrip" else "user://test-farm-%d.save" % OS.get_process_id()
		await prepare()
		await check_web_session()
		await check_preseason_crop_file()
		await check_repeat_crop_file()
		await check_common_crop_file()
		await check_legacy_bag_files()
		await check_mastery_save()
		await check_old_twig_bundles()
		await check_village_layout_upgrade()
		await check_old_house_site()
		await check_old_mattocks()
		var good := FileAccess.get_file_as_bytes(path)
		# 최신 파일이 잘린 경우에도 마지막 정상본을 보존하고 복원한다.
		check(Save.new().read(path + ".bak").get("inventory", {}).get("money") == 187, "종료 직전 정상본을 백업에 보존")
		var damaged := FileAccess.open(path, FileAccess.WRITE)
		damaged.store_buffer(good.slice(0, good.size() / 2))
		damaged.close()
		await verify(187)
		var future := FileAccess.open(path, FileAccess.READ_WRITE)
		future.seek(4)
		future.store_32(999)
		future.close()
		var original := FileAccess.get_file_as_bytes(path)
		var game = await open_farm()
		game._process(10)
		unload_current_scene()
		await process_frame
		check(original == FileAccess.get_file_as_bytes(path), "미지원 버전 원본 보호")
		for suffix in ["", ".bak", ".legacy"]:
			DirAccess.remove_absolute(path + suffix)
	print("농장 저장·복원 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
