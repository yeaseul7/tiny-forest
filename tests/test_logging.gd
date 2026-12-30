extends SceneTree

var checks := 0
var failures := 0
var impacts := 0

# Godot 4.6.2의 고정 시드. 성공 경계(60)에서 두 수량을, 바로 다음 값(61)에서 실패를 검증한다.
const ROLL_60_ONE := 236
const ROLL_60_TWO := 57
const ROLL_61 := 35

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		RenderingServer.force_draw(false)
		var directory := OS.get_environment("TF_LOGGING_PREVIEWS")
		if directory.is_empty():
			directory = "res://assets/previews"
		check(root.get_texture().get_image().save_png(directory.path_join(name + ".png")) == OK, "실행 화면 캡처")

func capture_sequence(tree: Node2D) -> void:
	if "--sequence" not in OS.get_cmdline_user_args():
		return
	var directory := OS.get_environment("TF_LOGGING_FRAMES")
	if directory.is_empty():
		return
	for i in 39:
		for frame in 3:
			await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		var foot := tree.get_global_transform_with_canvas().origin
		var display_scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var center := Vector2i(foot * display_scale)
		var area := Rect2i(center - Vector2i(200, 330), Vector2i(560, 400)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		image.get_region(area).save_png(directory.path_join("%02d.png" % i))

func check_tooltip(slot: Button) -> void:
	var tip: Control = slot._make_custom_tooltip(slot.tooltip_text)
	var words := tip.find_children("*", "Label", true, false).map(func(label): return label.text)
	for word in ["손도끼", "인접한 나무 벌목", "5초", "1칸 거리"]:
		check(word in words, "도끼 툴팁 " + word)
	tip.free()

func young_trees(grid) -> Array:
	return grid.tree_feet.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).id == "young_tree")

# 큰 나무는 벌목용 도끼부터 벨 수 있고, 같은 원화 열의 나무는 재생 후에도 같은 종류로 남는다.
func check_big_tree(game: Node, player, work, inv) -> Vector2i:
	var grid = game.grid
	var big: Array = grid.tree_feet.keys().filter(func(c: Vector2i) -> bool: return grid.tree_at(c).id == "big_tree")
	check(not big.is_empty() and not young_trees(grid).is_empty(), "숲에 어린 나무와 큰 나무가 함께 있음")
	if big.is_empty():
		return Vector2i(-1, -1)
	var cell: Vector2i = big[0]
	var kind: Resource = grid.tree_at(cell)
	check(kind.yield_quantity == 6 and kind.size_class == 2, "큰 나무는 목재 6개, 크기 2단계")
	player.position = grid.tree_feet[cell] + Vector2.LEFT * grid.tile_size * 0.8
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	inv.select_slot(1)
	work.select_cell(cell)
	var blocked_sound: AudioStreamPlayer = game.get_node("ChopBlockedSound")
	check(not blocked_sound.playing and blocked_sound.stream.resource_path == "res://assets/audio/ui-error.wav", "큰 나무를 겨누는 동안에는 오류음 대기")
	tap(KEY_SPACE)
	check(not work.is_working() and grid.tree_feet.has(cell) and work.action_hint() == "큰 나무 · 벌목용 도끼가 필요해요", "손도끼로는 큰 나무를 흔들지도 베지도 않고 필요한 도끼 안내")
	check(blocked_sound.playing, "Space로 벌목이 막히면 오류음 재생")
	blocked_sound.stop()
	tap(KEY_SPACE)
	check(not blocked_sound.playing, "같은 큰 나무를 계속 겨눈 채 연타해도 오류음은 한 번만 재생")
	inv.select_slot(0)
	work.update_target()
	inv.select_slot(1)
	game._follow_player()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = player.get_parent().get_global_transform_with_canvas() * (grid.tree_feet[cell] + Vector2.UP * 12)
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	check(blocked_sound.playing and not work.is_working(), "클릭으로 벌목이 막혀도 오류음 재생")
	blocked_sound.stop()
	inv.add_item("felling_axe")
	inv.assign_slot(5, "felling_axe")
	inv.select_slot(5)
	work.select_cell(cell)
	var before: int = inv.quantity("wood")
	var logging_before: Dictionary = inv.progression.xp.duplicate()
	for pair in [["axe", 1], ["felling_axe", 2], ["master_axe", 3]]:
		var equipment: Resource = inv.catalog[pair[0]].tilling_tool
		var cost: float = player.stamina.work_cost("chop", equipment, 0)
		var actual: float = work._work_cost({"action": "chop", "equipment": equipment}, 0)
		check(equipment.axe_grade == pair[1] and is_equal_approx(actual, cost * (1.0 if pair[1] == 1 else 0.8)), "도끼 등급과 날씨 적용 후 기력 " + pair[0])
	check(work.try_start() and is_equal_approx(work._duration, 5.0) and not blocked_sound.playing, "벌목용 도끼로 오류음 없이 큰 나무를 5초에 벰")
	work.advance(4.99)
	check(work.is_working() and inv.quantity("wood") == before, "완료 전에는 큰 나무 보상 보류")
	work.advance(0.02)
	check(not grid.tree_feet.has(cell) and inv.quantity("wood") == before + 6 and is_equal_approx(grid.pending_tree_regrowth[cell], 180.0), "큰 나무는 목재 6개와 3분 재생")
	check(inv.progression.history.count("chop", "big_tree", "felling_axe") == 1, "벌목 기록에 나무 종류와 도구 저장")
	check(inv.progression.xp == logging_before and inv.quantity("hardwood") == 1, "큰 나무는 경험치 없이 단단한 목재 한 개 지급")
	return cell

# 벌목용 도끼만 그루터기를 캐낸다. 벌목용 도끼로 벤 나무는 그루터기를 남기지 않는다.
func check_stump_uproot(game, cell: Vector2i, foot: Vector2, saved: Dictionary, big_cell: Vector2i) -> void:
	var grid = game.grid
	var player = game.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var view = game.get_node("Farm/FarmView")
	var inv = game.inventory
	await create_timer(1.5).timeout
	check(grid.felled_cells.has(big_cell) and not grid.stumps.has(big_cell) and grid.footprint_obstacle_reason(Rect2i(big_cell, Vector2i.ONE)) != "그루터기와 겹칩니다.", "벌목용 도끼로 벤 자리는 그루터기 없이 비워짐")
	var approach: Vector2 = foot + Vector2.LEFT * grid.tile_size * 0.8
	player.position = approach
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	inv.select_slot(5)
	work.select_cell(cell)
	check(work.action_hint() == "클릭 / Space · 그루터기 캐기", "벌목용 도끼로 겨눈 그루터기 캐기 안내")
	var wood: int = inv.quantity("wood")
	check(work.try_start() and work.active_action == "uproot" and is_equal_approx(work._duration, 3.0) and work.message == "그루터기 캐는 중", "벌목용 도끼로 3초 그루터기 캐기 시작")
	work.advance(2.99)
	check(work.is_working() and grid.stumps.has(cell), "완료 전에는 그루터기 유지")
	work.cancel()
	check(grid.stumps.has(cell) and not grid.walk_to(approach, foot).is_equal_approx(foot), "캐기 취소 시 그루터기와 충돌 보존")
	work.select_cell(cell)
	work.try_start()
	work.advance(3.0)
	await process_frame
	check(not grid.stumps.has(cell) and not view._stumps.has(cell) and work.message == "그루터기 제거 완료" and inv.quantity("wood") == wood, "캐낸 그루터기는 보상 없이 사라진다")
	check(grid.walk_to(approach, foot).is_equal_approx(foot) and grid.footprint_obstacle_reason(Rect2i(cell, Vector2i.ONE)) != "그루터기와 겹칩니다.", "캐낸 자리는 통과·설치 가능")
	var stale: Dictionary = saved.duplicate(true)
	stale.trees.stumps = [{"cell": [cell.x + 1, cell.y], "foot": [foot.x, foot.y]}]
	check(not grid.validate_snapshot(stale, inv.catalog), "벤 자리가 아닌 그루터기 저장 거절")
	var legacy: Dictionary = grid.snapshot()
	legacy.trees.erase("stumps")
	check(grid.validate_snapshot(legacy, inv.catalog), "그루터기 정보가 없는 이전 저장 허용")
	check(grid.restore_snapshot(saved, inv.catalog, {}, player.occupied_cell()), "그루터기가 있는 저장 복원")
	await process_frame
	var restored: Sprite2D = view._stumps.get(cell)
	check(grid.stumps.get(cell) == foot and is_instance_valid(restored) and restored.position == foot and restored.texture == view.FallingTree.STUMP, "불러오면 그루터기 그림 복원")
	check(is_equal_approx(restored.get_rect().size.x * restored.scale.x, 18.0 * grid.tile_size / 32.0), "저장된 밑동 폭 유지")
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "불러오면 그루터기 충돌 복원")

# 농장 안에는 벤 나무가 다시 자라지 않는다.
func check_farm_regrowth(game) -> void:
	var grid = game.grid
	var stream = game.get_node("Farm/WorldStream")
	var origin: Vector2i = grid.home.get_center()
	grid.felled_cells[origin] = grid.cell_center(origin)
	grid.pending_tree_regrowth[origin] = 0.0
	var before: Array = grid.regrown_trees.keys()
	for i in 20:
		stream.advance_regrowth(1.0, Vector2i(-100, -100))
	var grown: Array = grid.regrown_trees.keys().filter(func(c: Vector2i) -> bool: return not before.has(c))
	check(grown.all(func(c: Vector2i) -> bool: return not grid.home.has_point(c)), "농장 안에는 나무가 다시 자라지 않음")

func check_tree_visibility(view, trees: Dictionary, pixel: float) -> void:
	check(not trees.is_empty(), "가림 검사 대상 나무 존재")
	if trees.is_empty():
		return
	var cell: Vector2i = trees.keys()[0]
	var tree: Sprite2D = trees[cell]
	var behind := tree.position - Vector2(0, 30) * pixel
	view.update_tree_visibility(behind, 0.06)
	check(tree.modulate.a < 1.0 and tree.modulate.a > view.TREE_BEHIND_ALPHA, "나무 뒤에서 서서히 투명해짐")
	view.show_tree_grip(cell, 0.0)
	view.update_tree_visibility(behind, 0.2)
	check(is_equal_approx(tree.modulate.a, view.TREE_BEHIND_ALPHA), "벌목 중 분리된 나뭇잎도 반투명 유지")
	view.update_tree_visibility(tree.position + Vector2.DOWN * pixel, 0.08)
	check(tree.modulate.a > view.TREE_BEHIND_ALPHA and tree.modulate.a < 1.0, "나무 앞에서 천천히 복원")
	view.update_tree_visibility(tree.position + Vector2.RIGHT * 80 * pixel, 0.3)
	check(tree.modulate.a == 1.0, "가림 해제 후 불투명 복원")

func check_axe_poses(player, catalog: Dictionary) -> void:
	var body: AnimatedSprite2D = player.get_node("Visual")
	var held = player.get_node("HeldItem")
	for tool in ["axe", "felling_axe", "master_axe"]:
		for direction: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			for pose in [3, 4]:
				body.set_frame_and_progress(pose, 0.5)
				held.sync_visual(catalog[tool], direction, false, true, body)
				# 원화에서 도끼 등에서 넓은 날로 향하는 방향을 화면 좌표로 확인한다.
				var blade := Vector2(1, -1) if direction == Vector2i.DOWN else Vector2.UP
				if held.flip_v:
					blade.y *= -1
				var edge: Vector2 = held.transform.basis_xform(blade)
				check(edge.y > 0 and edge.x * direction.x >= 0, "%s 타격 방향 %s, %d" % [tool, direction, pose])
	held.sync_visual(catalog.axe, Vector2i.RIGHT, false, false, body)
	check(held.flip_v and held.animation == &"idle_right" and held.rotation > 0, "타격 후 휴대할 때도 도끼날을 아래로 유지")
	held.sync_visual(catalog.hoe, Vector2i.RIGHT, false, false, body)
	check(not held.flip_v and is_zero_approx(held.rotation) and held.position == body.position, "다른 도구에 도끼 보정이 남지 않음")
	player.refresh_visual()

func run() -> void:
	var game = preload("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var player = game.get_node("Farm/Player")
	var grid = game.grid
	var view = game.get_node("Farm/FarmView")
	var work = player.get_node("Tilling")
	var inv = game.inventory
	var shop = game.get_node("HUD/SeedShop")
	var bag = game.get_node("HUD/Inventory")
	check_tree_visibility(view, view._trees, grid.tile_size / 32.0)
	check_tree_visibility(view, view.forest_trees, grid.tile_size / 32.0)
	var amount: int = grid.tree_definition.yield_quantity
	check(amount == 3, "나무 한 그루의 목재 수량은 3개")
	var cell: Vector2i = young_trees(grid)[0]
	if "--capture" in OS.get_cmdline_user_args():
		var bed_center: Vector2 = grid.cell_center(grid.bed_rect.get_center())
		for candidate: Vector2i in young_trees(grid):
			if bed_center.distance_to(grid.tree_feet[candidate]) < bed_center.distance_to(grid.tree_feet[cell]):
				cell = candidate
	work.axe_struck.connect(func(_cell, _origin): impacts += 1)

	await preload("res://tests/work_fixture.gd").visit_shop(game)
	shop.get_node("%BuyMenu").pressed.emit()
	shop.categories.get_child(2).pressed.emit()
	shop.slots.axe.pressed.emit()
	check(shop.controls.get_node("%Submit").disabled and not inv.purchase("axe"), "잔액 부족")
	inv.money = 50
	inv.changed.emit()
	await process_frame
	check(shop.detail_view.get_node("%DetailName").text == inv.catalog.axe.display_name and shop.detail_view.get_node("%SeedPrice").text == "50원", "손도끼 이름과 가격")
	check_tooltip(shop.slots.axe)
	await capture("axe_shop")
	shop.controls.get_node("%Submit").pressed.emit()
	check(inv.money == 0 and inv.quantity("axe") == 1 and inv.bag_index("axe") >= 0, "구매·가방 지급")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	await create_timer(0.9).timeout
	await preload("res://tests/work_fixture.gd").leave_shop_room(game)
	if "--sequence" in OS.get_cmdline_user_args():
		var clearing: Vector2 = grid.cell_center(grid.home.position - Vector2i(12, 3))
		for candidate: Vector2i in young_trees(grid):
			if clearing.distance_to(grid.tree_feet[candidate]) < clearing.distance_to(grid.tree_feet[cell]):
				cell = candidate
	var foot: Vector2 = grid.tree_feet[cell]
	var approach: Vector2 = foot + Vector2.LEFT * grid.tile_size * 0.8
	player.position = approach
	player.refresh_visual()
	await create_timer(0.8).timeout
	player.facing = Vector2i.RIGHT
	tap(KEY_4)
	work.select_cell(cell)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "shake" and work.work_cell == cell, "물뿌리개를 든 채 맨손으로 흔들기")
	check(inv.selected_slot == 3 and inv.selected_id() == "watering_can", "빈 퀵슬롯이 있어도 선택 도구와 슬롯 유지")
	work.advance(0.5)
	player.refresh_visual()
	check(is_equal_approx(work.progress, 0.5) and is_equal_approx(player.get_node("WorkIndicator/%Meter").value, 0.5), "맨손 나무 흔들기 1초의 중간 진행률")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var tree: Sprite2D = view._trees.get(cell, view.forest_trees.get(cell))
	var crown_scale := tree.global_scale
	var crown: Sprite2D = tree.get_node("StandingBody")
	check(crown.region_rect == tree.region_rect and crown.offset == tree.offset and crown.material == tree.material
			and is_zero_approx(tree.self_modulate.a) and crown.self_modulate.a > 0, "절단 전에는 줄기와 뿌리를 한 장으로 표시")
	for direction: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var name_dir: String = {Vector2i.RIGHT: "right", Vector2i.LEFT: "left", Vector2i.UP: "up", Vector2i.DOWN: "down"}[direction]
		if direction != Vector2i.RIGHT:
			player.position = foot - Vector2(direction) * grid.tile_size * 0.8
			# 위치를 직접 옮기면 직전 방향의 잡초가 Space 입력을 먼저 받는다.
			player.facing = direction
			work.select_cell(cell)
			tap(KEY_SPACE)
		check(visual.animation == StringName("shake_" + name_dir) and not player.get_node("HeldItem").visible, name_dir + " 두 손으로 줄기 잡기")
		var origin: Vector2 = player.position
		var angles: Array[float] = []
		var stance: Vector2 = player.displayed_foot
		for pose in 2:
			visual.set_frame_and_progress(pose, 0.5)
			player.refresh_visual()
			angles.append(crown.rotation)
			check(signf(visual.skew) == signf(crown.rotation) and not is_zero_approx(crown.rotation), "상체와 줄기가 같은 쪽으로 움직인다")
			if "--capture" in OS.get_cmdline_user_args():
				player.set_physics_process(false)
				visual.speed_scale = 0.0
				await process_frame
				await process_frame
				await capture("hands_chop_%s_%s" % [name_dir, pose])
				player.set_physics_process(true)
		check(angles[0] * angles[1] < 0 and tree.position == foot and player.position == origin and player.displayed_foot == stance, "밀고 당기는 동안 나무와 캐릭터의 실제 발 위치 보존")
		tap(KEY_ESCAPE)
		check(is_zero_approx(crown.rotation) and visual.position == Vector2.ZERO and is_zero_approx(visual.skew), "취소 즉시 줄기와 캐릭터 자세 복원")
	check(impacts == 0, "맨손은 도끼 타격 효과를 내지 않는다")
	work.advance(20)
	check(not work.is_working() and work.progress == 0 and grid.tree_feet.has(cell) and inv.quantity("wood") == 0, "맨손 취소 후 나무·수량 보존")
	inv.add_item("vine")
	inv.add_item("twig")
	inv.assign_slot(0, "vine")
	inv.assign_slot(1, "twig")
	tap(KEY_4)
	work.select_cell(cell)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "shake" and inv.selected_slot == 3 and inv.selected_id() == "watering_can" and not player.get_node("HeldItem").visible, "슬롯이 꽉 차고 도끼가 가방에만 있어도 맨손으로 흔든다")
	tap(KEY_ESCAPE)
	check(inv.selected_id() == "watering_can" and player.get_node("HeldItem").visible, "흔들기 취소 후 손 도구 복귀")
	inv.assign_slot(1, "axe")
	work.select_cell(cell)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "shake" and inv.selected_slot == 3, "다른 퀵슬롯의 도끼를 자동 장착하지 않고 흔든다")
	tap(KEY_ESCAPE)
	tap(KEY_2)
	work.select_cell(cell)
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "chop" and inv.selected_slot == 1, "도끼 슬롯을 직접 선택하면 벌목")
	tap(KEY_ESCAPE)
	inv.assign_slot(1, "")
	inv.assign_slot(0, "")
	inv.sell({"vine":1, "twig":1})
	tap(KEY_1)
	work.clear_mouse_target()
	tap(KEY_I)
	await process_frame
	var slot: Button = bag.bag_slots[inv.bag_index("axe")]
	check_tooltip(slot)
	slot.pressed.emit()
	tap(KEY_2)
	tap(KEY_ESCAPE)
	tap(KEY_2)
	check(inv.selected_id() == "axe" and player.get_node("HeldItem").visible, "퀵슬롯 장착·손 도끼")
	player.position = foot + Vector2.LEFT * grid.tile_size * 2
	player.refresh_visual()
	check(not work.try_start(), "먼 거리에서 벌목 불가")
	player.position = approach
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "벌목 전 줄기 충돌")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "chop" and player.get_node("Visual").animation == &"hoe_right", "인접한 나무에서 도끼 자세로 벌목 시작")
	work.advance(2.5)
	player.refresh_visual()
	check(is_equal_approx(player.get_node("WorkIndicator/%Meter").value, 0.5) and is_equal_approx(work.progress, 0.5), "5초 작업의 중간 진행률")
	await create_timer(0.43).timeout
	check(impacts > 0 and player.get_node("WorkIndicator").visible and player.get_node("HeldItem")._working, "타격·손 애니메이션·공통 게이지 표시")
	await capture("axe_chop")
	check_axe_poses(player, inv.catalog)
	tap(KEY_ESCAPE)
	check(not work.is_working() and work.progress == 0.0 and not player.get_node("WorkIndicator").visible, "ESC 취소와 진행률 초기화")
	work.advance(10)
	check(grid.tree_feet.has(cell) and inv.quantity("wood") == 0 and grid.pending_tree_regrowth.is_empty(), "벌목 취소 후 나무·보상 보존, 재생성 예약 없음")
	tap(KEY_SPACE)
	work.advance(4.99)
	check(work.is_working() and inv.quantity("wood") == 0, "5초 직전 보상 없음")
	work.advance(0.02)
	work.advance(5)
	check(not grid.tree_feet.has(cell) and inv.quantity("wood") == amount and inv.quantity("axe") == 1, "목재 한 번 획득·도끼 보존")
	check(inv.progression.history.count("chop") == 1 and inv.progression.history.count("gather") == 0, "손도끼 벌목 한 번 기록")
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "낙하 중에는 밑동 충돌 유지")
	var fall = view._falling[cell]
	var stump: Sprite2D = fall.get_parent()
	var body: Sprite2D = fall.get_node("Projection/Body")
	var shadow: Sprite2D = fall.get_node("GroundShadow")
	var pivot := body.global_position
	var initial_shadow := shadow.scale
	check(stump.texture == view.FallingTree.STUMP and stump.position == foot and is_zero_approx(stump.rotation), "독립된 그루터기 위치")
	check(is_equal_approx(stump.get_rect().size.x * stump.scale.x, 18.0 * grid.tile_size / 32.0)
			and body.global_scale.is_equal_approx(crown_scale), "어린 나무 뿌리 폭에 맞춘 밑동과 원래 비율의 낙하")
	check(pivot.is_equal_approx(foot + Vector2.UP * 8 * grid.tile_size / 32.0 * grid.village_tree_scale(cell)), "표시 크기에 맞춰 밑동 회전축 유지")
	capture_sequence(stump)
	await create_timer(0.29).timeout
	var early_angle := absf(body.rotation)
	check(early_angle < 0.2 and not fall.landed, "천천히 기울기 시작")
	await create_timer(0.35).timeout
	check(absf(body.rotation) > early_angle + 0.4 and body.global_position.is_equal_approx(pivot), "고정 회전축에서 낙하 가속")
	check(is_zero_approx(shadow.global_rotation) and shadow.scale.x > initial_shadow.x and shadow.scale.y < initial_shadow.y, "지면 그림자 길이와 폭 변화")
	check(not game.has_node("Farm/WoodPickup"), "착지 전 목재 표시 대기")
	await capture("axe_fall")
	await create_timer(0.23).timeout
	check(fall.landed and fall.get_node("Dust").visible, "착지 충격과 흙먼지")
	check(body.global_position.is_equal_approx(pivot), "착지한 줄기가 밑동에서 미끄러지지 않는다")
	await capture("axe_land")
	await fall.converted
	await process_frame
	check(game.has_node("Farm/WoodPickup") and inv.quantity("wood") == amount, "착지 후 목재 전환과 중복 지급 방지")
	var pickup: Node2D = game.get_node("Farm/WoodPickup")
	var log_icon := pickup.get_child(0) as Sprite2D
	var count := pickup.get_child(1) as Label
	check(is_equal_approx(log_icon.texture.get_width() * log_icon.scale.x, 10.0) and count.text == "+%d" % amount, "10px 통나무와 실제 획득 수량")
	var initial_scale := log_icon.global_scale
	var start_y := pickup.position.y
	await capture("axe_wood")
	await create_timer(0.19).timeout
	check(pickup.position.y < start_y and log_icon.global_scale.is_equal_approx(initial_scale), "통나무가 확대 없이 위로 떠오른다")
	await create_timer(0.65).timeout
	check(is_instance_valid(stump) and not is_instance_valid(fall) and grid.stumps.get(cell) == foot and view._stumps.get(cell) == stump, "손도끼로 벤 자리에는 연출이 끝나도 그루터기가 남는다")
	check(stump.texture == view.FallingTree.STUMP and stump.position == foot and stump.get_child_count() == 1 and stump.has_node("GroundShadow") and stump.get_node("GroundShadow").show_behind_parent, "벌목 연출 후 그루터기 뒤에 접지 그림자 하나만 유지")
	check(not grid.walk_to(approach, foot).is_equal_approx(foot), "그루터기 밑동 충돌 유지")
	check(grid.footprint_obstacle_reason(Rect2i(cell, Vector2i.ONE)) == "그루터기와 겹칩니다.", "그루터기 칸에는 설치할 수 없음")
	player.position = foot + Vector2(-20, -6) * grid.tile_size / 32.0
	Input.action_press("move_right")
	for step in 30:
		await physics_frame
	Input.action_release("move_right")
	await physics_frame
	await physics_frame
	check(player.position.x < foot.x, "이동 입력으로 그루터기를 통과하지 못함")
	await capture("axe_passage")
	player.position = approach
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	work.select_cell(cell)
	check(not view._trees.has(cell) and not work.try_start() and grid.stumps.has(cell), "제거된 나무 재작업 불가")
	check(work.selected_cell == cell and work.action_hint() == "그루터기 · 벌목용 도끼가 필요해요", "손도끼로 겨눈 그루터기는 벌목용 도끼 안내")
	var saved_stump: Dictionary = grid.snapshot()
	check(saved_stump.trees.stumps == [{"cell": [cell.x, cell.y], "foot": [foot.x, foot.y]}], "그루터기 위치 저장")
	work.clear_mouse_target()
	var next_cell: Vector2i = young_trees(grid)[0]
	for candidate: Vector2i in young_trees(grid):
		if foot.distance_to(grid.tree_feet[candidate]) < foot.distance_to(grid.tree_feet[next_cell]):
			next_cell = candidate
	player.position = grid.tree_feet[next_cell] + Vector2.LEFT * grid.tile_size * 0.8
	player.refresh_visual()
	tap(KEY_SPACE)
	check(work.is_working(), "다른 나무 벌목 시작")
	tap(KEY_1)
	check(not work.is_working() and grid.tree_feet.has(next_cell), "장비 교체 취소")
	check(inv.assign_slot(2, "wood"), "기존 목재 묶음을 퀵슬롯에 등록")
	# 아래에서는 1초·60초 경계를 직접 진행한다. 실행 화면 캡처 시간은 포함하지 않는다.
	game.set_process(false)
	player.set_physics_process(false)
	var forage = game.get_node("Farm/Forage")
	var before: Array = grid.forage.keys()
	check(grid.tree_definition.twig_drop_percent == 60 and grid.tree_definition.twig_drop_quantity == Vector2i(1, 2), "기본 드롭 설정 60%, 성공 시 1~2개")
	forage._rng.seed = ROLL_60_ONE
	work.select_cell(next_cell)
	tap(KEY_SPACE)
	work.advance(0.99)
	check(work.is_working() and grid.forage.size() == before.size(), "1초 완료 전 드롭 없음")
	work.advance(0.01)
	check(not work.is_working() and grid.forage.size() == before.size() + 1, "1초 완료 시 판정값 60에서 가지 1개 드롭")
	game._process(0.0)
	check(game.get_node("HUD/WorkStatus").text == "클릭 / Space · 나무 흔들기 · 나뭇가지 대기 60초", "선택한 나무에 남은 시간 표시")
	tap(KEY_SPACE)
	check(work.is_working() and work.active_action == "shake", "대기 중에도 Space로 같은 나무 흔들기")
	visual.set_frame_and_progress(1, 0.5)
	player.refresh_visual()
	var shaken_tree: Sprite2D = view._trees.get(next_cell, view.forest_trees.get(next_cell))
	check(visual.animation == &"shake_right" and not is_zero_approx(shaken_tree.get_node("StandingBody").rotation), "대기 중에도 농부와 나무가 함께 흔들린다")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await capture("shake_cooldown")
	work.advance(1.0)
	check(work.state == work.State.COMPLETED and is_zero_approx(shaken_tree.get_node("StandingBody").rotation), "추가 흔들기도 정상 완료 후 원위치")
	var drops: Array = grid.forage.keys().filter(func(c): return not before.has(c))
	check(drops.size() == 1 and grid.tree_feet.has(next_cell) and not grid.felled_cells.has(next_cell), "나무를 보존하고 대기 중에는 가지 추가 드롭 없음")
	check(inv.quantity("wood") == amount and inv.quantity("twig") == 0 and inv.progression.history.count("chop") == 1, "흔들기에 목재·벌목 행동 기록 없음")
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await process_frame
		await capture("shake_drop")
	check(inv.quantity("vine") == 0 and inv.progression.history.count("gather") == 0, "나무 흔들기로 덩굴이나 채집 기록이 생기지 않는다")
	for dropped: Vector2i in drops:
		check(grid.forage[dropped].id == "twig" and grid.gather(dropped, inv), "떨어진 나뭇가지 한 개씩 수집")
	check(inv.progression.history.count("gather") == 1, "떨어진 가지를 주운 뒤 채집 한 건 기록")
	check(forage._pending.is_empty(), "흔들어 얻은 가지는 자연 채집물로 재생성되지 않는다")
	var tree_foot: Vector2 = grid.tree_feet[next_cell]
	var variant: int = grid.tree_variants[next_cell]
	grid.unload_tree(next_cell)
	grid.register_tree(tree_foot, variant)
	check(grid.shake_seconds_left(next_cell) > 0 and work.try_start(), "같은 나무를 다시 불러와도 가지 대기는 유지되고 흔들기 가능")
	work.advance(1.0)
	check(grid.forage.size() == before.size(), "구역 재방문 후에도 추가 가지 없음")
	tap(KEY_2)
	work.select_cell(next_cell)
	check(work.try_start() and work.active_action == "chop", "쉬는 나무도 도끼로는 벌목 가능")
	work.cancel()
	tap(KEY_1)
	var other: Vector2i = young_trees(grid).filter(func(c): return c != next_cell)[0]
	player.position = grid.tree_feet[other] + Vector2.LEFT * grid.tile_size * 0.8
	work.select_cell(other)
	check(work.try_start() and work.work_cell == other, "다른 나무는 즉시 흔들기 가능")
	work.advance(0.5)
	work.cancel()
	check(work.try_start(), "중간에 취소한 나무는 즉시 재시도 가능")
	forage._rng.seed = ROLL_61
	work.advance(1.0)
	check(grid.shake_seconds_left(other) == 60 and grid.shake_seconds_left(next_cell) > 0, "첫 나무 대기 중에도 다른 나무는 독립 판정")
	player.position = tree_foot + Vector2.LEFT * grid.tile_size * 0.8
	work.select_cell(next_cell)
	game._process(59.0)
	check(work.try_start(), "가지 대기 마지막 1초에도 흔들기 가능")
	work.advance(1.0)
	check(grid.shake_seconds_left(next_cell) == 1 and grid.forage.size() == before.size(), "다시 흔들어도 재추첨이나 대기 시간 초기화 없음")
	game._process(1.0)
	forage._rng.seed = ROLL_61
	inv.add_item("wood", inv.available("wood"))
	work.select_cell(next_cell)
	check(work.try_start(), "목재가 가득 차도 흔들기 가능")
	work.advance(1.0)
	check(grid.forage.size() == before.size() and grid.tree_feet.has(next_cell), "꽝이면 나무를 보존하고 드롭 없음")
	check(grid.shake_seconds_left(next_cell) == 60 and work.try_start(), "꽝이어도 가지 판정만 다시 대기")
	forage._rng.seed = ROLL_60_TWO
	game._process(10.0)
	work.advance(1.0)
	check(grid.shake_seconds_left(next_cell) == 50 and grid.forage.size() == before.size(), "실패 후 대기 중에도 재드롭·대기 초기화 없음")
	game._process(50.0)
	forage._rng.seed = ROLL_60_TWO
	check(work.try_start(), "대기 종료 후 흔들기")
	work.advance(1.0)
	check(grid.forage.size() - before.size() == 2, "대기 종료 후 판정값 60에서 같은 나무가 가지 2개 드롭")
	var pair: Array = grid.forage.keys().filter(func(c): return not before.has(c))
	for dropped: Vector2i in pair:
		check(grid.gather(dropped, inv), "두 개 드롭도 바닥에서 개별 수집")
	tap(KEY_2)
	work.select_cell(next_cell)
	check(work.try_start() and work.active_action == "shake" and inv.selected_id() == "axe", "목재 포화면 벌목 대신 선택 슬롯을 유지한 맨손 흔들기")
	work.cancel()
	if pair.size() == 2:
		var landing: Vector2i = pair[0]
		# 같은 나무 옆 착지 칸 하나만 비워 두고 두 개를 차례로 줍는다.
		for y in range(-2, 3):
			for x in range(-2, 3):
				var occupied := next_cell + Vector2i(x, y)
				if occupied != landing and not grid.tree_feet.has(occupied) and not grid.forage.has(occupied):
					forage._place(occupied, inv.catalog.twig)
		game._process(60.0)
		forage._rng.seed = ROLL_60_TWO
		forage._on_tree_shaken(next_cell)
		var owned: int = inv.quantity("twig")
		check(grid.gather(landing, inv) and grid.gather(landing, inv), "빈칸 하나에 떨어진 가지 두 개를 차례로 수집")
		check(inv.quantity("twig") == owned + 2 and not grid.forage.has(landing) and forage._pending.is_empty(), "두 번째 수집 후 드롭 정리")
	if inv.quantity("wood") > 0:
		inv.sell({"wood": inv.quantity("wood")})
	var fast_cell: Vector2i = young_trees(grid)[0]
	var fast_foot: Vector2 = grid.tree_feet[fast_cell]
	player.position = fast_foot + Vector2.LEFT * grid.tile_size * 0.8
	player.facing = Vector2i.RIGHT
	player.refresh_visual()
	inv.select_slot(1)
	work.select_cell(fast_cell)
	check(work.try_start() and is_equal_approx(work._duration, 5.0), "손도끼는 숙련도와 무관하게 5초")
	var wood_before_fast: int = inv.quantity("wood")
	work.advance(2.5)
	check(is_equal_approx(work.progress, 0.5) and inv.quantity("wood") == wood_before_fast, "절반 진행과 완료 전 보상 보류")
	work.advance(2.49)
	check(work.is_working() and inv.quantity("wood") == wood_before_fast, "벌목 5초 직전까지 보상 보류")
	work.advance(0.01)
	check(not grid.tree_feet.has(fast_cell) and inv.quantity("wood") == wood_before_fast + 3, "손도끼는 5초에 목재 3개 지급")
	check(grid.stumps.has(fast_cell), "손도끼로 벤 자리에는 그루터기가 남는다")
	var big_cell := check_big_tree(game, player, work, inv)
	await check_stump_uproot(game, cell, foot, saved_stump, big_cell)
	check_farm_regrowth(game)
	await preload("res://tests/work_fixture.gd").finish_scene(game)
	print("벌목 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
