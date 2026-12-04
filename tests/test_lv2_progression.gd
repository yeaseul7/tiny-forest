extends SceneTree

const Fixture := preload("res://tests/work_fixture.gd")
const SETTINGS := preload("res://config/initial_inventory.tres")

var checks := 0
var failures := 0
var serial := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func new_game() -> Node:
	serial += 1
	var game = preload("res://game/main.tscn").instantiate()
	game.save_path = "user://test-lv2-%d-%d.save" % [OS.get_process_id(), serial]
	game.legacy_calendar_path = game.save_path + ".legacy"
	root.add_child(game)
	game._save_enabled = false
	game.set_process(false)
	game.get_node("Farm/Player").set_physics_process(false)
	return game

func grow(grid: RefCounted, cell: Vector2i) -> void:
	if not grid.is_watered(cell):
		check(grid.water(cell), "작물 급수")
	grid.advance_growth(grid.current_growth_seconds(cell))

func harvest_with_tool(game: Node, cell: Vector2i, duration: float) -> String:
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	Fixture.stand_by(player, cell)
	work.select_cell(cell)
	check(work.try_start() and work.active_action == "harvest", "도구로 반복 작물 수확 시작")
	var id: String = game.grid.harvest_id(cell)
	work.advance(duration)
	check(work.state == work.State.COMPLETED and inventory.quantity(id) > 0, "수확 성공 시 아이템 지급")
	return id

func capture(game: Node, name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	var directory := OS.get_environment("TF_REPEAT_HARVEST_FRAMES")
	if directory.is_empty():
		directory = "res://assets/previews/repeat_harvest"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory) if directory.begins_with("res://") else directory)
	await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	check(image.save_png(directory.path_join(name + ".png")) == OK, "반복 수확 화면 캡처 · " + name)

func check_crop_data(game: Node) -> void:
	var inventory = game.inventory
	var expected := {
		"pea": ["spring", 2, 100, 80, 85, 35, 2],
		"chives": ["spring", 3, 60, 40, 85, 35, 2],
		"eggplant": ["summer", 2, 60, 55, 90, 35, 2],
		"cherry_tomato": ["summer", 3, 60, 40, 85, 35, 2],
		"broccoli": ["autumn", 2, 60, 55, 90, 35, 2],
		"red_chard": ["autumn", 3, 60, 40, 85, 35, 2],
		"winter_leek": ["winter", 2, 60, 55, 90, 35, 2],
		"kale": ["winter", 3, 60, 40, 85, 35, 2],
	}
	var season_count := {}
	inventory.money = 2000
	inventory.progression.totals.farming = 240
	inventory.progression.changed.emit()
	for id: String in expected:
		var row: Array = expected[id]
		var seed_id := id + "_seed"
		var seed: Resource = inventory.catalog[seed_id]
		var crop: Resource = seed.crop
		check(crop.seasons.size() == 1 and crop.seasons[0] == row[0], id + " 파종 계절")
		check(crop.harvests_per_plant == row[1] and seed.buy_price == row[2] and crop.produce_sell_price == row[3], id + " 회차·씨앗값·회당 판매가")
		check(crop.growth_seconds == row[4] and crop.regrowth_seconds == row[5] and inventory.required_level(seed_id) == row[6], id + " 첫 성장·재성장·Lv.2 구매")
		season_count[row[0]] = int(season_count.get(row[0], 0)) + 1
		check(inventory.purchase(seed_id), id + " Lv.2 씨앗 구매")
	check(season_count == {"spring": 2, "summer": 2, "autumn": 2, "winter": 2}, "Lv.2 계절별 두 작물, 총 8종")
	check(inventory.catalog.pea_seed.crop.min_harvest_grade == 2 and inventory.catalog.chives_seed.crop.min_harvest_grade == 0, "완두콩 괭이 조건 유지, 신규 작물 맨손 수확")
	check(not inventory.can_purchase("felling_axe") and not inventory.progression.eligible_for_request("recipe_felling_axe"), "벌목용 도끼의 새 해금·구매 보류")

func check_pea_cycles(game: Node) -> void:
	var grid = game.grid
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.position
	grid.season_id = "spring"
	grid.rarity_rules = grid.rarity_rules.duplicate(true)
	grid.rarity_rules.unfertilized_percent = 100
	check(grid.till(cell) and grid.plant(cell, "pea_seed"), "봄 완두콩 최초 파종")
	grid.water(cell)
	grid.advance_growth(85)
	Fixture.stand_by(player, cell)
	inventory.add_item("mattock")
	inventory.assign_slot(0, "mattock")
	inventory.select_slot(0)
	work.select_cell(cell)
	check(grid.can_harvest(cell) and grid.is_rare(cell) and grid.harvest_id(cell) == "golden_pea", "첫 성숙 때 회차별 희귀 결과 판정")
	check(work.action_hint().contains("2회 중 1회째 수확 가능"), "필드 안내에 첫 회차 표시")
	await capture(game, "pea_first_mature")
	var before_xp: int = inventory.progression.totals.farming
	var produce: String = harvest_with_tool(game, cell, 1.875)
	check(produce == "golden_pea" and grid.planted_seed(cell) == "pea_seed" and grid.harvest_count(cell) == 1, "중간 수확은 작물·뿌리를 남김")
	check(not grid.is_watered(cell) and grid.can_water(cell) and grid.visual_stage(cell) == 5, "중간 수확 뒤 급수 필요 상태와 밑동 표시")
	check(inventory.progression.totals.farming == before_xp + 6, "수확 성공마다 기존 6 XP 지급")
	await capture(game, "pea_after_first_harvest")
	work.select_cell(cell)
	check(work.action_hint().contains("물을 주면 다시 자라요"), "중간 수확 직후 다음 행동 안내")
	var saved: Dictionary = grid.snapshot()
	var reopened := new_game()
	check(reopened.grid.restore_snapshot(saved, reopened.inventory.catalog), "중간 수확 저장 데이터 복원")
	check(reopened.grid.harvest_count(cell) == 1 and not reopened.grid.is_watered(cell) and reopened.grid.visual_stage(cell) == 5, "재접속 후 남은 회차·급수·밑동 상태 보존")
	reopened.free()
	check(grid.water(cell), "중간 수확 뒤 재급수")
	grid.advance_growth(34.99)
	check(not grid.can_harvest(cell), "재성장 35초 직전")
	grid.advance_growth(0.01)
	check(grid.can_harvest(cell) and grid.is_rare(cell) and grid.visual_stage(cell) == 7, "두 번째 성숙·희귀 재판정·다 자란 덩굴 표시")
	await capture(game, "pea_second_mature")
	work.select_cell(cell)
	var second := harvest_with_tool(game, cell, 1.875)
	check(second == "golden_pea" and grid.planted_crop(cell) == null and inventory.quantity("golden_pea") == 2, "완두콩 두 번째 수확 후 포기 제거")
	check(inventory.progression.totals.farming == before_xp + 12, "완두콩 두 번 수확 XP")

func check_three_harvest_crop(game: Node) -> void:
	var grid = game.grid
	var inventory = game.inventory
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var cell: Vector2i = grid.bed_rect.position + Vector2i.RIGHT
	grid.season_id = "summer"
	grid.rarity_rules.unfertilized_percent = 0
	check(grid.till(cell) and grid.plant(cell, "cherry_tomato_seed"), "방울토마토 여름 파종")
	inventory.select_slot(0)
	for cycle in 3:
		grow(grid, cell)
		check(grid.can_harvest(cell) and grid.harvest_count(cell) == cycle, "%d회차 성숙 상태" % (cycle + 1))
		check(grid.visual_stage(cell) == ([4, 7, 10][cycle]), "%d회차 성장 외형" % (cycle + 1))
		if cycle == 0:
			await capture(game, "cherry_tomato_first_mature")
		var xp_before: int = inventory.progression.totals.farming
		var id: String = harvest_with_tool(game, cell, 3.0)
		check(id == "cherry_tomato" and inventory.progression.totals.farming == xp_before + 6, "%d회차 일반 작물 수확과 XP" % (cycle + 1))
		if cycle < 2:
			check(grid.planted_crop(cell) != null and not grid.is_watered(cell) and grid.visual_stage(cell) == (5 if cycle == 0 else 8), "%d회차 뒤 남은 줄기 외형" % (cycle + 1))
			if cycle == 0:
				await capture(game, "cherry_tomato_after_first_harvest")
			check(grid.water(cell), "%d회차 뒤 다시 물 주기" % (cycle + 1))
			grid.advance_growth(35)
			if cycle == 0:
				await capture(game, "cherry_tomato_regrowth")
		else:
			check(grid.planted_crop(cell) == null and grid.can_plant(cell), "마지막 수확 뒤 빈 경작지")
	check(inventory.quantity("cherry_tomato") == 3, "세 번의 수확에서 회당 1개")

func run() -> void:
	var game := new_game()
	await process_frame
	check_crop_data(game)
	await check_pea_cycles(game)
	await check_three_harvest_crop(game)
	game.free()
	await create_timer(0.15).timeout
	print("숙련도 Lv.2 농사·채집·벌목 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
