extends SceneTree

const MAIN := preload("res://game/main.tscn")
const Events := preload("res://features/farm/crop_events.gd")
const Fixture := preload("res://tests/work_fixture.gd")
const OUT := "res://assets/previews/field_events/"
var game
var grid
var events
var player
var bird
var inv
var work
var pests
var cell: Vector2i
var ticket := 100
var draws := 0
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func draw_ticket() -> int:
	draws += 1
	return ticket

func setup() -> void:
	if is_instance_valid(game):
		game.free()
	game = MAIN.instantiate()
	root.add_child(game)
	game.set_process(false)
	grid = game.grid
	events = grid.events
	player = game.get_node("Farm/Player")
	player.set_physics_process(false)
	bird = game.get_node("Farm/FieldSparrow")
	pests = game.get_node("HUD/PestGame")
	pests.set_process(false)
	inv = game.inventory
	work = player.get_node("Tilling")
	cell = grid.bed_rect.get_center()
	player.position = grid.cell_center(cell + Vector2i.DOWN * 2)
	player.refresh_visual()
	events.draw = draw_ticket
	ticket = 100
	draws = 0

func sow(target: Vector2i, id: String, water := true) -> void:
	grid.till(target)
	check(grid.plant(target, id + "_seed"), id + " 파종")
	events.trigger_stages[target] = 2
	if water:
		grid.water(target)

func sprout(id: String) -> void:
	sow(cell, id)
	grid.advance_growth(grid.current_growth_seconds(cell) * 0.5)

func ripen() -> void:
	grid.advance_growth(200.0)

func restore() -> void:
	var data: Dictionary = grid.snapshot()
	check(grid.restore_snapshot(data, inv.catalog), "밭 상태 복원")
	check(grid.snapshot() == data, "밭 저장 왕복 일치")

func check_rolls() -> void:
	for type in ["protected", "ordinary", "fruit", "first_strawberry"]:
		for value in [1, 2, 3, 7, 8, 10, 11, 100]:
			var rules := Events.new()
			rules.first_harvest = type != "protected"
			rules.strawberry_planted = type == "fruit"
			rules.plant(cell, &"spinach" if type == "ordinary" else &"strawberry")
			var pest: Array = []
			rules.pest_selected.connect(func(c): pest.append(c))
			rules.draw = draw_ticket
			ticket = value
			var before := draws
			rules.roll(cell)
			rules.roll(cell)
			var weed: bool = value in [3, 7] and type != "protected"
			var waiting: bool = value in [8, 10] and type == "fruit"
			check(draws == before + 1 and pest.size() == int(value <= 2) and rules.has_weed(cell) == weed and (rules.states[cell] == Events.State.BIRD_WAIT) == waiting, "%s 경계값 %d" % [type, value])

func check_random_stages() -> void:
	setup()
	events.first_harvest = true
	events.rng.seed = 133
	ticket = 3
	var seen := {}
	for trial in 20:
		grid.till(cell)
		grid.plant(cell, "spinach_seed")
		grid.water(cell)
		var stage: int = events.trigger_stages[cell]
		seen[stage] = true
		var trigger: float = grid.current_growth_seconds(cell) * stage / 4.0
		grid.advance_growth(trigger - 0.25)
		restore()
		check(not events.has_weed(cell) and events.trigger_stages[cell] == stage, "선택한 단계 직전 저장 복원")
		grid.advance_growth(100)
		check(events.has_weed(cell) and grid._growth_elapsed[cell] == trigger, "큰 틱도 정확한 단계에서 정지")
		grid.remove_crop(cell)
	check(seen.size() == 3 and draws == 20, "발아·새싹·성장 중 세 단계에 분산, 포기마다 한 번")

func check_first_harvest() -> void:
	setup()
	for y in 3:
		for x in 3:
			sow(grid.bed_rect.position + Vector2i(x,y), "spinach", false)
	ticket = 3
	grid.water(cell)
	ripen()
	Fixture.stand_by(player, cell)
	check(work.try_start(), "첫 맨손 수확 시작")
	work.cancel()
	check(not events.first_harvest and inv.progression.history.count("harvest") == 0, "수확 취소는 첫 수확이 아니다")
	check(work.try_start(), "첫 수확 재시작")
	work.advance(3)
	check(events.first_harvest and inv.progression.history.count("harvest") == 1, "수확물 입고 시 최초 수확")
	for target in events.states:
		grid.water(target)
	restore()
	grid.advance_growth(30)
	check(draws == 9 and not events.states.values().has(Events.State.WEED), "먼저 심은 나머지 시금치 여덟 포기 보호")
	sprout("spinach")
	check(events.has_weed(cell) and draws == 10, "같은 칸에 새로 파종하면 새 판정")

func check_weeds() -> void:
	setup()
	events.first_harvest = true
	ticket = 7
	sow(cell, "lettuce")
	sow(cell + Vector2i.RIGHT, "scallion")
	grid.advance_growth(40)
	check(events.has_weed(cell) and not events.has_weed(cell + Vector2i.RIGHT), "잡초 한도에서 두 번째 포기 당첨 소진")
	grid.advance_growth(100)
	check(is_equal_approx(grid._growth_elapsed[cell], 30) and grid.can_harvest(cell + Vector2i.RIGHT), "잡초는 발생 단계에서 멈추고 옆 포기는 성숙")
	restore()
	Fixture.stand_by(player, cell)
	for id in ["hoe", "mattock", "watering_can", ""]:
		if not id.is_empty():
			inv.add_item(id)
			inv.assign_slot(4, id)
			inv.select_slot(4)
		else:
			inv.select_slot(0)
		work.select_cell(cell)
		var seconds := 0.5 if id in ["hoe","mattock"] else 1.0
		check(work.try_start() and work.active_action == "weed" and inv.selected_id() == id, "선택 도구·맨손 대체 " + id)
		work.advance(seconds * 0.5)
		check(is_equal_approx(work.progress, 0.5), "잡초 제거 시간")
		work.cancel()
		check(events.has_weed(cell), "취소 시 잡초 유지")
	inv.add_item("fertilizer")
	inv.assign_slot(4, "fertilizer")
	inv.select_slot(4)
	work.select_cell(cell)
	check(work.try_start() and work.active_action == "fertilize", "비료 작업 우선")
	work.cancel()
	inv.select_slot(0)
	work.select_cell(cell)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = game.get_node("Farm").get_global_transform_with_canvas() * grid.cell_center(cell)
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	check(not work.is_working() and events.has_weed(cell), "잡초를 클릭해도 제거 작업은 시작하지 않는다")
	work.select_cell(cell)
	var space := InputEventAction.new()
	space.action = &"use_tool"
	space.pressed = true
	root.push_input(space, true)
	space.pressed = false
	root.push_input(space, true)
	check(work.is_working() and work.active_action == "weed", "Space로 잡초 제거 시작")
	work.advance(1)
	grid.advance_growth(5)
	check(is_equal_approx(grid._growth_elapsed[cell], 35) and draws == 2 and not events.states.values().has(Events.State.WEED), "제거 직후 정상 속도·탈락 포기 재발생 없음")
	for id in ["lettuce", "scallion", "minari", "cherry_tomato"]:
		setup()
		events.first_harvest = true
		ticket = 3
		if id == "cherry_tomato":
			grid.season_id = "summer"
		sow(cell, id)
		var crop: Resource = grid.planted_crop(cell)
		ripen()
		Fixture.stand_by(player, cell)
		check(not grid.can_harvest(cell) and work.try_start() and work.active_action == "weed", "잡초를 뽑기 전에는 수확 불가")
		work.advance(1)
		for cycle in crop.harvests_per_plant:
			ripen()
			Fixture.stand_by(player, cell)
			var produce: String = grid.harvest_id(cell)
			var stock: int = inv.quantity(produce)
			check(work.try_start() and work.active_action == "harvest", "잡초 제거 후 매 회차 정상 수확")
			work.advance(8)
			check(inv.quantity(produce) == stock + 1 and not events.has_weed(cell), "정상 수량 수확과 잡초 정리")
			restore()
			grid.water(cell)
		check(grid.can_plant(cell) and draws == 1, id + " 마지막 회차까지 한 번만 추첨")

func check_pesticide() -> void:
	setup()
	Fixture.finish_first_greeting(game)
	ticket = 1
	sprout("spinach")
	check(pests.pending_cell == cell, "농약 사용 전 해충 발생")
	var before_reward: int = inv.quantity("fertilizer")
	inv.progression.restore({"levels": {"farming": 2}})
	inv.add_item("vine", 4)
	inv.add_item("twig", 2)
	var job = game.get_node("HUD/Workbench").job
	check(not job.start("recipe_pesticide", 1), "농사 Lv.2 농약 제작 잠금")
	inv.add_item("lettuce", 1, "lettuce")
	check(inv.progression.level("farming") == 2, "상추 첫 수확 후 목표 진행")
	inv.add_item("giant_lettuce", 1, "lettuce")
	check(inv.progression.level("farming") == 3 and job.start("recipe_pesticide", 2), "일반·희귀 상추 두 번 수확 후 제작법 자동 습득")
	job.advance(2.0)
	check(inv.quantity("pesticide") == 2 and inv.quantity("vine") == 0 and inv.quantity("twig") == 0, "두 봉지 제작과 재료 소비")
	inv.assign_slot(4, "pesticide")
	inv.select_slot(4)
	Fixture.stand_by(player, cell)
	check(work.field_action == &"work", "해충이 있는 칸에서 농약 선택 시 살포 안내")
	var use := InputEventAction.new()
	use.action = &"use_tool"
	use.pressed = true
	game.get_viewport().push_input(use, true)
	check(work.is_working() and work.active_action == "apply_pesticide" and not pests.visible, "Space로 해충 잡기 대신 살포 시작")
	work.advance(0.9)
	inv.select_slot(3)
	check(not work.is_working() and inv.quantity("pesticide") == 2 and pests.pending_cell == cell, "살포 취소 시 해충과 수량 보존")
	inv.select_slot(4)
	Fixture.stand_by(player, cell)
	check(work.try_start(true), "클릭으로 다시 살포")
	work.advance(1.0)
	check(inv.quantity("pesticide") == 1 and pests.pending_cell == pests.NO_CELL and not events.blocks_growth(cell) and inv.quantity("fertilizer") == before_reward, "완료 시 한 봉지 소비·해충 제거·채집 보상 없음")
	check(grid.pesticide_seconds(cell) == 120.0 and not work.try_start() and inv.quantity("pesticide") == 1, "중복 사용으로 기간 연장·추가 소비 방지")
	check(not grid.apply_pesticide(cell + Vector2i.UP), "빈 칸에는 살포할 수 없음")
	grid.advance_growth(30.0)
	check(grid.harvest(cell) and grid.pesticide_seconds(cell) == 90.0, "수확 뒤에도 토양 보호")
	restore()
	sow(cell, "spinach")
	var adjacent := cell + Vector2i.RIGHT
	sow(adjacent, "spinach")
	grid.advance_growth(60.0)
	check(grid.can_harvest(cell) and pests.pending_cell == adjacent, "다시 심은 칸만 보호하고 이웃의 해충 추첨 유지")
	check(grid.apply_pesticide(adjacent), "이웃의 해충도 별도로 처리")
	restore()
	check(grid.pesticide_seconds(cell) == 30.0 and grid.pesticide_seconds(adjacent) == 120.0, "칸마다 다른 잔여 시간 복원")
	grid.harvest(cell)
	sow(cell, "spinach")
	grid.advance_growth(30.0)
	check(pests.pending_cell == cell and grid.pesticide_seconds(cell) == 0.0, "만료와 같은 시각의 추첨부터 해충 발생")
	check(work.try_start() and work.active_action == "apply_pesticide", "만료 후 재살포 가능")
	work.advance(1.0)
	check(inv.quantity("pesticide") == 0 and inv.selected_id() == "" and not events.blocks_growth(cell), "마지막 농약 사용 후 퀵슬롯 해제")
	grid.advance_growth(30.0)
	grid.harvest(cell)
	sow(cell, "spinach")
	grid.advance_growth(130.0)
	check(pests.pending_cell == pests.NO_CELL and grid.can_harvest(cell), "한 번의 큰 틱이 만료를 넘겨도 추첨 순간의 보호 적용")
	check(grid.apply_pesticide(cell), "성숙한 포기에도 살포 가능")
	for invalid in [-1.0, NAN, 121.0]:
		var damaged: Dictionary = grid.snapshot()
		damaged.pesticide[0].remaining = invalid
		check(not grid.restore_snapshot(damaged, inv.catalog) and grid.pesticide_seconds(cell) == 120.0, "손상된 보호 시간 거절, 기존 상태 보존")
	var old: Dictionary = grid.snapshot()
	old.erase("pesticide")
	check(grid.restore_snapshot(old, inv.catalog) and grid.pesticide_seconds(cell) == 0, "농약 기록이 없는 이전 저장 호환")

func check_pesticide_markers() -> void:
	setup()
	Fixture.finish_first_greeting(game)
	var layer = game.get_node("Farm/FarmView/PesticideMarkers")
	var neighbor := cell + Vector2i.RIGHT
	sow(cell, "lettuce")
	sow(neighbor, "lettuce")
	grid.apply_pesticide(cell)
	grid.advance_growth(36)
	grid.apply_pesticide(neighbor)
	var marker: Node2D = layer.markers[cell]
	var gauge: TextureProgressBar = marker.get_node("Gauge")
	var compact_ring: Rect2 = gauge.get_transform() * Rect2(Vector2.ZERO, gauge.size)
	Fixture.point_at(game, grid.cell_center(cell))
	game._process(0)
	var frame: NinePatchRect = marker.get_node("Frame")
	var time: Label = marker.get_node("Time")
	var other: Label = layer.markers[neighbor].get_node("Time")
	check(marker.is_visible_in_tree() and time.visible and time.text == "1:24" and not other.visible, "멀리서 가리킨 한 칸에만 남은 시간 표시")
	check(is_equal_approx(marker.get_node("Gauge").value, 0.7) and layer.markers[neighbor].get_node("Gauge").value == 1, "나란한 말풍선의 게이지가 각 칸의 실제 보호 시간과 일치")
	var anchor := marker.position
	var bubble := frame.get_rect()
	check(frame.visible and bubble.end.y == compact_ring.position.y and bubble.position.x < compact_ring.get_center().x and compact_ring.get_center().x < bubble.end.x, "말풍선이 기본 고리의 바로 위에 붙음")
	var above := cell + Vector2i.UP
	sow(above, "lettuce")
	game._process(0)
	var tile_top: float = grid.cell_center(cell).y - grid.tile_size * 0.5
	check(frame.visible and frame.scale.y == 1 and frame.get_rect() == bubble and marker.position == anchor, "커서를 그대로 두고 윗칸에 심어도 같은 고리 위에 말풍선 유지")
	check(time.text == "1:24" and time.position.y > gauge.position.y and bubble.encloses(time.get_rect()), "말풍선 안에서 원 아래에 남은 시간 표시")
	grid.remove_crop(above)
	game._process(0)
	check(time.visible and frame.get_rect() == bubble, "가리키는 중 윗작물을 제거해도 말풍선 위치 유지")
	Fixture.point_at(game, grid.cell_center(neighbor))
	game._process(0)
	var icon: Rect2 = marker.transform * gauge.get_transform() * Rect2(Vector2.ZERO, gauge.size)
	check(not time.visible and not frame.visible and gauge.visible and other.visible and other.text == "2:00" and marker.position == anchor, "가리킨 칸에만 말풍선을 펼치고 이전 칸은 고리와 금지 표시만 유지")
	check(icon.position.x > grid.cell_center(cell).x and icon.end.x <= grid.cell_center(cell).x + grid.tile_size * 0.5 and icon.position.y >= tile_top and icon.end.y < grid.cell_center(cell).y, "기본 아이콘 전체가 보호 칸의 오른쪽 위 사분면 안에 있음")
	Fixture.stand_by(player, cell)
	game._process(0)
	check(time.visible and not other.visible, "키보드 작업 대상에도 같은 시간 표시")
	var ui = game.get_node("HUD/Inventory")
	ui.set_inventory_open(true)
	check(not marker.is_visible_in_tree(), "가방을 열면 밭 말풍선 숨김")
	ui.set_inventory_open(false)
	var saved: Dictionary = grid.snapshot()
	grid.advance_growth(83.9)
	game._process(0)
	check(time.text == "0:01", "만료 직전의 남은 시간을 올림해서 표시")
	grid.advance_growth(0.11)
	check(not layer.markers.has(cell) and layer.markers.has(neighbor), "효과가 끝난 칸의 말풍선만 즉시 제거")
	check(grid.restore_snapshot(saved, inv.catalog), "효과가 남은 밭 복원")
	game._process(0)
	check(layer.markers.size() == 2 and layer.markers[cell].get_node("Time").text == "1:24", "복원한 보호 시간으로 말풍선을 다시 표시")
	grid.advance_growth(120)
	check(layer.get_child_count() == 0, "모든 보호가 만료되면 말풍선도 모두 제거")

func check_pest_save() -> void:
	setup()
	ticket = 1
	pests.cooldown = 60
	sprout("spinach")
	pests._process(60)
	check(pests.pending_cell == pests.NO_CELL, "해충 대기 시간에 뽑힌 포기는 종료")
	grid.remove_crop(cell)
	sprout("spinach")
	var data: Dictionary = grid.snapshot()
	var saved_pest: Dictionary = pests.snapshot()
	for key in ["event_rng", "first_harvest", "strawberry_planted"]:
		data.erase(key)
	for plot in data.crops:
		plot.erase("event")
		plot.erase("event_seconds")
		plot.erase("event_stage")
	check(grid.restore_snapshot(data, inv.catalog) and pests.restore_snapshot(saved_pest) and pests.pending_cell == cell, "옛 저장의 해충 예약 복원")
	var before := draws
	ripen()
	check(draws == before and pests.pending_cell == cell and not grid.can_harvest(cell), "옛 예약도 퇴치 전까지 성장을 멈추고 소급 추첨하지 않음")

func capture(label: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OUT + label + ".png") == OK, "실제 화면 " + label)

func check_birds() -> void:
	for id in ["strawberry", "cherry_tomato"]:
		setup()
		events.first_harvest = true
		ticket = 10
		if id == "cherry_tomato":
			grid.season_id = "summer"
		else:
			sprout(id)
			check(events.states[cell] == Events.State.DONE, "첫 딸기 새 면제")
			grid.remove_crop(cell)
			restore()
		sprout(id)
		check(events.states[cell] == Events.State.BIRD_WAIT, "새 당첨은 성숙까지 대기")
		restore()
		grid.rarity_rules = grid.rarity_rules.duplicate()
		grid.rarity_rules.unfertilized_percent = 0
		ripen()
		var far: Vector2 = grid.cell_center(cell + Vector2i.DOWN * 6)
		bird.advance(grid, far, 20, false)
		check(not bird.visible, "멀리 있는 플레이어에게 착지하지 않음")
		bird.advance(grid, player.position, 0, false)
		bird.advance(grid, player.position, 2, false)
		restore()
		game.get_node("HUD/Inventory").set_inventory_open(true)
		game._process(10)
		check(is_equal_approx(events.remaining[cell], 3), "가방 열면 접근 정지")
		game.get_node("HUD/Inventory").set_inventory_open(false)
		for modal in ["shop_open", "pest_game_open"]:
			player.set(modal, true)
			game._process(10)
			check(is_equal_approx(events.remaining[cell], 3), modal + " 도중 접근 정지")
			player.set(modal, false)
		await capture("approach_" + id)
		var before: Dictionary = grid.snapshot()
		bird.advance(grid, events.bird_ground(grid, cell) + Vector2.DOWN * grid.tile_size, 0, false)
		check(grid.can_harvest(cell) and events.states[cell] == Events.State.DONE and bird.animation == &"fly", "한 칸 옆으로 접근하면 빈 부리로 이륙")
		if id == "strawberry":
			bird.advance(grid, far, 0.2, false)
			await capture("scared_sparrow")
		bird.advance(grid, far, 1, false)
		grid.restore_snapshot(before, inv.catalog)
		# 같은 프레임에 수확이 먼저 끝난 경우.
		check(grid.harvest(cell), "새보다 먼저 수확")
		bird.advance(grid, far, 5, false)
		check(events.pecking_cell == Events.NO_CELL and not events.recovering(cell), "이미 수확된 열매는 빼앗지 않음")
		grid.restore_snapshot(before, inv.catalog)
		var count: int = inv.progression.history.count("harvest")
		var produce_id: String = grid.harvest_id(cell)
		bird.advance(grid, player.position, 1.5, false)
		for i in 15:
			bird.advance(grid, player.position, 0.1, false)
			if i == 1 or i == 3:
				check(bird.animation == &"peck" and bird.frame == int(i == 1) and grid.can_harvest(cell), "열매에 닿고 다시 들기 전에는 피해 없음")
		bird.advance(grid, player.position, 0.00001, false)
		check(events.pecking_cell == cell and not grid.harvest(cell) and inv.quantity(produce_id) == 0 and inv.progression.history.count("harvest") == count, "새 피해가 먼저면 플레이어 보상·수확 불가")
		var changes := 0
		var last_frame: int = bird.frame
		for i in 20:
			bird.advance(grid, player.position, 0.1, false)
			check(bird.visible and bird.animation == &"peck" and bird.flight_left == 0, "피해 후 자리를 지키며 쪼기")
			if bird.frame != last_frame:
				changes += 1
				last_frame = bird.frame
			if id == "strawberry" and OS.has_environment("TF_PECK_FRAMES") and "--capture" in OS.get_cmdline_user_args():
				await process_frame
				await RenderingServer.frame_post_draw
				var frame_path := OS.get_environment("TF_PECK_FRAMES").path_join("bite-%02d.png" % i)
				check(root.get_texture().get_image().save_png(frame_path) == OK, "피해 후 반복 쪼기 캡처")
		check(changes >= 7, "2초간 머리를 내리고 드는 동작 반복")
		await capture("pecking_" + id)
		if id == "strawberry":
			grid.advance_growth(6)
			bird.advance(grid, far, 1, false)
			bird.advance(grid, events.bird_ground(grid, cell), 0, false)
			check(events.pecking_cell == Events.NO_CELL and events.recovering(cell) and bird.animation == &"fly", "쪼는 참새를 쫓아도 딸기 회복은 계속됨")
			bird.advance(grid, far, 1, false)
			await capture("green_strawberry")
			restore()
			grid.advance_growth(8.99)
			check(not grid.can_harvest(cell), "풋딸기가 15초 전에는 익지 않음")
			grid.advance_growth(0.011)
			check(grid.can_harvest(cell) and grid.harvest_id(cell) == produce_id and not grid.is_rare(cell), "재급수 없이 같은 일반 등급으로 회복")
			Fixture.stand_by(player, cell)
			check(work.try_start(), "회복한 딸기 수확")
			work.advance(5)
			check(grid.can_plant(cell) and inv.quantity(produce_id) == 1, "최종 딸기 한 개 보장")
		else:
			check(grid.harvest_count(cell) == 1 and not grid.is_watered(cell), "방울토마토 한 회차만 차감")
			var previous := draws
			for cycle in 2:
				grid.water(cell)
				ripen()
				check(grid.harvest(cell) and events.pecking_cell == Events.NO_CELL, "남은 토마토 수확 시 참새가 떠남")
			check(draws == previous and grid.can_plant(cell), "재성장 중 새 피해 중복 없음")

func check_harvest_race() -> void:
	for player_first in [true, false]:
		setup()
		events.first_harvest = true
		events.strawberry_planted = true
		ticket = 8
		sprout("strawberry")
		ripen()
		# 수확이 닿지만 새를 쫓는 한 칸보다는 먼 거리.
		player.position = grid.cell_center(cell) + Vector2.DOWN * grid.tile_size * 1.15
		work.select_cell(cell)
		var produce: String = grid.harvest_id(cell)
		events.advance_bird(grid, player.position, 0)
		events.advance_bird(grid, player.position, 4)
		check(work.try_start() and work.active_action == "harvest", "새 쪼기 직전 수확 작업 시작")
		if player_first:
			work.advance(3)
			events.advance_bird(grid, player.position, 1)
			check(grid.can_plant(cell) and inv.quantity(produce) == 1 and inv.progression.history.count("harvest") == 1, "같은 틱 수확 우선 시 실물·기록 한 번 지급")
		else:
			events.advance_bird(grid, player.position, 1)
			work.advance(3)
			check(events.recovering(cell) and inv.quantity(produce) == 0 and inv.progression.history.count("harvest") == 0 and not work.is_working(), "같은 틱 새 우선 시 진행 중 수확 취소")

func capture_weeds() -> void:
	setup()
	events.first_harvest = true
	ticket = 3
	sow(cell, "spinach")
	ticket = 3
	sow(cell + Vector2i.LEFT, "lettuce")
	sow(cell + Vector2i.RIGHT, "minari")
	grid.advance_growth(45)
	await capture("weed_wet")
	var dry: Dictionary = grid.snapshot()
	dry.watered.clear()
	check(grid.restore_snapshot(dry, inv.catalog), "마른 흙 시각 fixture")
	game.get_node("Farm/FarmView").queue_redraw()
	await capture("weed_dry")
	Fixture.stand_by(player, cell)
	inv.select_slot(3)
	work.select_cell(cell)
	check(work.try_start() and work.active_action == "water", "잡초가 있어도 급수 먼저")

func reopen(path: String) -> Node:
	var session = MAIN.instantiate()
	session.save_path = path
	session.legacy_calendar_path = path + ".calendar"
	session.process_mode = Node.PROCESS_MODE_DISABLED
	change_scene_to_node(session)
	await scene_changed
	return session

func check_disk_save() -> void:
	var path := "user://test-field-events-%d.save" % OS.get_process_id()
	var session := await reopen(path)
	var field = session.grid
	var model = field.events
	model.first_harvest = true
	var center: Vector2i = field.bed_rect.get_center()
	var weed := center + Vector2i.LEFT
	var pest := center + Vector2i.UP
	var waiting := center + Vector2i.RIGHT
	field.rarity_rules = field.rarity_rules.duplicate()
	field.rarity_rules.unfertilized_percent = 100
	var foot: Vector2 = field.cell_center(center + Vector2i.DOWN * 3)
	for target in [weed, pest, center, waiting]:
		field.till(target)
	# 첫 딸기 면제는 사용한 뒤의 저장과 사용하기 전의 옛 파일을 각각 확인한다.
	field.plant(center, "strawberry_seed")
	field.remove_crop(center)
	model.draw = func(): return 3
	field.plant(weed, "spinach_seed")
	model.trigger_stages[weed] = 2
	field.water(weed)
	field.advance_growth(30)
	model.draw = func(): return 8
	for target in [center, waiting]:
		field.plant(target, "strawberry_seed")
		field.water(target)
	field.advance_growth(100)
	model.advance_bird(field, foot, 0)
	model.advance_bird(field, foot, 1.25)
	model.draw = func(): return 1
	field.plant(pest, "lettuce_seed")
	model.trigger_stages[pest] = 2
	field.water(pest)
	field.advance_growth(30)
	check(field.apply_pesticide(weed) and model.has_weed(weed), "살포 후 기존 잡초 유지")
	field.advance_growth(2.5)
	check(session._save_game(), "실제 농장 파일에 접근 중·대기·잡초·해충·농약 저장")
	var before: Dictionary = field.snapshot()
	unload_current_scene()
	await process_frame
	session = await reopen(path)
	field = session.grid
	model = field.events
	check(field.pesticide_seconds(weed) == 117.5 and field.snapshot() == before and model.first_harvest and model.strawberry_planted, "세션 재시작 후 포기별 판정과 파종 보호 이력 일치")
	check(model.has_weed(weed) and model.active_bird() == center and is_equal_approx(model.remaining[center], 3.75) and model.states[waiting] == Events.State.BIRD_WAIT and session.get_node("HUD/PestGame").pending_cell == pest, "실제 파일에서 잡초·해충 예약·새 대기 및 접근 시간 복원")
	model.advance_bird(field, foot, 3.75)
	field.advance_growth(4.5)
	check(model.recovering(center) and session._save_game(), "딸기 회복 도중 종료")
	unload_current_scene()
	await process_frame
	session = await reopen(path)
	field = session.grid
	model = field.events
	check(model.pecking_cell == center and model.recovering(center) and is_equal_approx(model.remaining[center], 10.5), "세션 재시작 후 회복 시간 보존")
	var sparrow = session.get_node("Farm/FieldSparrow")
	sparrow.advance(field, foot, 1, false)
	check(sparrow.visible and sparrow.animation == &"peck" and model.states[waiting] == Events.State.BIRD_WAIT, "재접속 후 같은 칸에서 계속 쪼고 다른 새는 대기")
	field.advance_growth(10.51)
	check(field.can_harvest(center) and field.is_rare(center), "재접속 후에도 원래 희귀 등급으로 회복")
	unload_current_scene()
	await process_frame
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)

func run() -> void:
	root.size = Vector2i(704,448)
	if "--capture" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(OUT)
	setup()
	check_rolls()
	check_random_stages()
	check_first_harvest()
	check_weeds()
	check_pesticide()
	check_pesticide_markers()
	check_pest_save()
	check_harvest_race()
	await capture_weeds()
	await check_birds()
	game.free()
	await process_frame
	await check_disk_save()
	print("밭 사건 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
