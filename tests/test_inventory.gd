extends SceneTree

const Fixture = preload("res://tests/work_fixture.gd")

const Inventory = preload("res://features/inventory/inventory.gd")
const Setup = preload("res://config/initial_inventory.tres")
const Tilling = preload("res://features/tools/tilling.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func check_item_tip(tip: Control, expected: Array) -> void:
	var words := []
	for label: Label in tip.find_children("*", "Label", true, false):
		words.append(label.text)
	check(words == expected, "아이템 툴팁 속성 %s" % str(words))
	for row: HBoxContainer in tip.find_children("*", "HBoxContainer", true, false):
		check(row.get_child(0) is TextureRect and row.get_child(0).texture != null, "속성의 픽셀 아이콘")
	tip.free()

func send_key(code: Key, pressed: bool = true, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func click_button(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	event.button_mask = 0
	root.push_input(event, true)

func drag_slot(source: Control, target: Control) -> void:
	var start := source.get_global_rect().get_center()
	var finish := target.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.position = start
	press.global_position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	root.push_input(press, true)
	var previous := start
	for point in [start + Vector2(14, 0), finish]:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.relative = point - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		previous = point
		await process_frame
	press.position = finish
	press.global_position = finish
	press.button_mask = 0
	press.pressed = false
	root.push_input(press, true)
	await process_frame

func check_storage() -> void:
	var inv := Inventory.new(Setup)
	inv.move_to_bag("workbench", 7, 4)
	inv.select_slot(3)
	var restored := Inventory.new(Setup)
	check(restored.restore_snapshot(inv.snapshot()), "제작대를 가방에 둔 저장 상태 복원")
	check(restored.slot_item(4).is_empty() and restored.bag_index("workbench") == 7 and restored.quantity("workbench") == 1 and restored.selected_id() == "watering_can", "저장한 빈 5번·제작대 가방 위치·물뿌리개 선택 보존")
	inv.add_item("lettuce", 3)
	var first_stack := inv.bag_index("lettuce")
	inv.add_item("lettuce", 2)
	check(first_stack >= 0 and inv.bag_index("lettuce") == first_stack and inv.quantity("lettuce") == 5, "가방에서 재획득한 상추는 같은 칸에 합산한다")
	inv.assign_slot(1, "lettuce")
	check(inv.move_to_bag("lettuce", 8, 1) and inv.bag_item(8) == "lettuce", "등록한 수확물을 가방으로 옮긴다")
	inv.assign_slot(1, "lettuce")
	check(inv.sell({"lettuce": 2}) and inv.quantity("lettuce") == 3 and inv.slot_item(1) == "lettuce", "일부 판매 후 남은 수확물과 등록 슬롯 유지")

	inv.assign_slot(4, "watering_can")
	inv.assign_slot(5, "lettuce")
	inv.select_slot(5)
	var six_slots := inv.snapshot()
	six_slots.slots = six_slots.slots.slice(0, 6) + six_slots.slots.slice(Inventory.SLOT_COUNT)
	six_slots.quick_slot_count = 6
	check(restored.restore_snapshot(six_slots) and restored.selected_slot == 5 and restored.slot_item(4) == "watering_can" and restored.selected_id() == "lettuce", "기존 6칸 저장에서 등록과 선택 유지")
	check(restored.bag_index("workbench") == 7 and restored.snapshot().slots.slice(6, Inventory.SLOT_COUNT).all(func(slot): return slot.is_empty()), "기존 가방 위치 유지 및 새 퀵슬롯 네 칸 추가")
	inv.assign_slot(8, "watering_can")
	inv.assign_slot(9, "lettuce")
	inv.select_slot(9)
	check(restored.restore_snapshot(inv.snapshot()) and restored.selected_slot == 9 and restored.slot_item(8) == "watering_can" and restored.selected_id() == "lettuce" and restored.quantity("lettuce") == 3, "9·0번 등록과 선택 및 수량을 다시 불러옴")

func check_legacy_foraging_bags() -> void:
	for sample in [[18, 35, 18], [18, 36, 24], [18, 90, 24], [24, 105, 24], [24, 108, 30], [24, 350, 30]]:
		var old := Inventory.new(Setup)
		old.remove_item("hoe", 1)
		old.assign_slot(1, "workbench")
		old.store.slots.resize(old.SLOT_COUNT + sample[0])
		old.add_item("wild_raspberry", 2)
		old.assign_slot(0, "wild_raspberry")
		old.select_slot(3)
		old.store.put_at(old.store.slots.size() - 1, "acorn", 4)
		var saved := old.snapshot()
		saved.erase("quick_slot_count")
		saved.slots = saved.slots.slice(0, 4) + saved.slots.slice(old.SLOT_COUNT)
		saved.progression.erase("levels")
		saved.progression.xp = {"foraging": sample[1]}
		var inv := Inventory.new(Setup)
		check(inv.restore_snapshot(saved) and inv.bag_size() == sample[2] and not inv.progression.snapshot().has("xp"), "구버전 %d칸·%d XP 가방 이관" % [sample[0], sample[1]])
		check(inv.store.slots.slice(0, old.store.slots.size()) == old.store.slots and inv.selected_id() == "watering_can", "기존 스택·퀵슬롯·선택 위치 보존")
		check(inv.store.slots.slice(old.store.slots.size()).all(func(slot): return slot.is_empty()), "추가 행은 빈칸")
		var migrated := inv.snapshot()
		check(inv.restore_snapshot(migrated) and inv.snapshot() == migrated, "재접속 시 반복 확장·중복 지급 방지")

func run() -> void:
	root.size = Vector2i(704, 448)
	check_storage()
	check_legacy_foraging_bags()
	var model = Inventory.new(Setup)
	var other = Inventory.new(Setup)
	check(model.money == 0 and model.selected_slot == 0, "초기 자금 0원과 첫 슬롯 선택")
	check(model.slot_item(0) == "" and model.slot_item(1) == "hoe" and model.slot_item(4) == "workbench", "1번 맨손과 2번 호미, 5번 제작대")
	check(model.quantity("workbench") == 1 and model.bag_index("workbench") == -1, "지급한 제작대 한 개는 퀵슬롯에만 있다")
	check(model.slot_item(2) == "spinach_seed" and model.slot_item(3) == "watering_can", "Configured initial layout")
	check(model.quantity("spinach_seed") == 6 and model.quantity("watering_can") == 1, "Configured item quantities")
	check(model.quantity("hoe") == 1 and not model.catalog.has("hands"), "호미 1개와 맨손 구분")
	check(model.snapshot().slots.slice(5, Inventory.SLOT_COUNT).all(func(slot): return slot.is_empty()), "새 게임은 6번부터 0번까지 빈 퀵슬롯")
	check(not model.assign_slot(0, "axe") and not model.assign_slot(Inventory.SLOT_COUNT, "spinach_seed"), "보유하지 않은 아이템과 범위 밖 등록 거절")
	check(not model.select_slot(-1) and not model.select_slot(Inventory.SLOT_COUNT), "범위 밖 선택 거절")
	for index in range(40):
		var slot := index % Inventory.SLOT_COUNT
		check(model.assign_slot(slot, "spinach_seed"), "Move item reference between slots")
		var references := 0
		for candidate in range(Inventory.SLOT_COUNT):
			if model.slot_item(candidate) == "spinach_seed":
				references += 1
		check(references == 1 and model.quantity("spinach_seed") == 6, "Registration never duplicates or consumes items")
	model.assign_slot(0, "spinach_seed")
	model.assign_slot(0, "")
	check(model.quantity("spinach_seed") == 6, "Unregister keeps ownership")
	check(model.quantity("watering_can") == 1, "Overwritten slot keeps item ownership")
	model.assign_slot(1, "spinach_seed")
	model.select_slot(1)
	check(model.consume("spinach_seed", 2) and model.quantity("spinach_seed") == 4, "Consume shared quantity")
	check(model.slot_item(1) == "spinach_seed", "Partially consumed slot remains linked")
	check(not model.consume("spinach_seed", 5) and not model.consume("watering_can"), "Reject over-consumption and durable tool consumption")
	check(not model.consume("spinach_seed", 0) and not model.consume("spinach_seed", -1), "Reject invalid consume amounts")
	check(model.consume("spinach_seed", 4) and model.selected_id().is_empty(), "Exhaustion empties selected slot")
	check(model.quantity("spinach_seed") == 0, "Exhausted item has no remaining quantity")
	check(other.quantity("spinach_seed") == 6 and other.slot_item(2) == "spinach_seed", "Instances do not share runtime state")
	check(model.add_item("hoe", 2) and not model.add_item("unknown"), "동일 도구 복수 획득과 미등록 품목 거절")
	check(not model.add_item("spinach_seed", 9223372036854775807), "Huge quantity cannot overflow validation")
	check(model.add_item("hoe") and model.quantity("hoe") == 4, "호미는 별도 칸에 추가 획득")
	check(model.add_item("hoe") and model.quantity("hoe") == 5, "도구의 총 보유량 제한 없음")

	var scene = load("res://game/main.tscn").instantiate()
	root.add_child(scene)
	var player = scene.get_node("Farm/Player")
	var work = player.get_node("Tilling")
	var visual: AnimatedSprite2D = player.get_node("Visual")
	var held = player.get_node("HeldItem")
	var ui = scene.get_node("HUD/Inventory")
	var inventory = scene.inventory
	player.set_physics_process(false)
	check(work.tool.tool_name == "맨손" and work.tool.work_duration == 3.0, "Initial empty slot equips bare hands")
	var empty_quick_slot = ui.quick_slots[0]
	check(empty_quick_slot.tooltip_text.is_empty() and empty_quick_slot._make_custom_tooltip(empty_quick_slot.tooltip_text) == null, "필드의 맨손 슬롯은 툴팁을 띄우지 않는다")
	check(not held.visible and not ui.panel.visible, "Initial hands empty and bag closed")
	ui.set_inventory_open(true)
	check(empty_quick_slot.tooltip_text.is_empty() and ui.bag_slots[0].tooltip_text.is_empty(), "가방과 퀵슬롯 빈칸은 툴팁 없음")
	check(ui.get_node("%ItemTitle").text.is_empty() and ui.get_node("%ItemIcon").texture == null and ui.get_node("%Stats").get_child_count() == 0, "빈칸은 맨손 이름·그림·작업 정보 없이 표시")
	var bench_slot: Button = ui.quick_slots[4]
	ui.choose(bench_slot)
	var bench: Resource = inventory.catalog.workbench
	var title: Label = ui.get_node("%ItemTitle")
	check(title.text == bench.display_name and title.size_flags_vertical == Control.SIZE_SHRINK_CENTER, "가방 상세의 아이콘 옆에 이름을 세로 중앙 정렬")
	var stats: Array = ui.get_node("%Stats").find_children("*", "Label", true, false).map(func(label): return label.text)
	check(stats == ["보유", "1개"], "목조 제작대 상세에는 설치 설명 없이 보유 수량만 표시")
	var bench_tip: Control = bench_slot._make_custom_tooltip(bench_slot.tooltip_text)
	check(bench_tip.find_children("*", "Label", true, false).any(func(label): return label.text == bench.description), "제작대 설치 설명은 슬롯 툴팁에 유지")
	bench_tip.free()
	ui.choose(empty_quick_slot)
	ui.set_inventory_open(false)
	send_key(KEY_SPACE)
	send_key(KEY_SPACE, false)
	check(work.is_working() and work.active_tool == player.bare_hands_tool, "새 게임 첫 입력인 Space로 맨손 경작 시작")
	send_key(KEY_ESCAPE)
	send_key(KEY_ESCAPE, false)
	for slot in range(Inventory.SLOT_COUNT):
		var key := KEY_0 if slot == 9 else KEY_1 + slot
		send_key(key)
		await process_frame
		send_key(key, false)
		check(inventory.selected_slot == slot, "Physical number key selects matching slot")
		check(held.visible == (inventory.slot_item(slot) in ["hoe", "spinach_seed", "watering_can"]), "선택한 호미·씨앗·물뿌리개만 손에 표시")
		check(ui.quick_slots[slot].get_node("ThinSocket").theme_type_variation == &"SelectedThinSlot", "필드 선택 슬롯의 금테 강조")
	send_key(KEY_1, true, true)
	check(inventory.selected_slot == 9, "숫자키 연타 신호가 0번 선택을 바꾸지 않음")
	ui.quick_slots[0].pressed.emit()
	check(inventory.selected_slot == 0 and not held.visible, "Mouse slot selection also equips hands")
	check(ui.get_node("%QuickSlotFrame").get_class() == "Control", "필드 퀵슬롯에 공통 외곽 프레임을 그리지 않는다")
	check(not ui.has_node("QuickSlotTitle"), "슬롯 위에는 제목을 표시하지 않는다")
	check(inventory.add_item("spinach_seed", 93), "수량 표시 최대 두 자릿수 준비")
	await process_frame
	await process_frame
	check(ui.quick_slots[2].get_node("Count").text == "50" and inventory.store.count_at(inventory.SLOT_COUNT + inventory.bag_index("spinach_seed")) == 49, "퀵슬롯과 소지품에 각 스택 수량을 표시한다")
	for slot in range(Inventory.SLOT_COUNT):
		var button: Button = ui.quick_slots[slot]
		var field_socket: Panel = button.get_node("ThinSocket")
		var field_style: StyleBoxFlat = field_socket.get_theme_stylebox("panel")
		check(button.size == Vector2(36, 36) and button.get_node("Icon").size == Vector2(20, 20), "필드 퀵슬롯 36px와 아이콘 20px 확인")
		check(Rect2(Vector2.ZERO, button.size).encloses(ui.quick_slots[slot].get_node("Count").get_rect()), "수량은 슬롯 바깥으로 튀어나오지 않는다")
		check(ui.quick_slots[slot].get_node("Icon").get_rect().encloses(ui.quick_slots[slot].get_node("Count").get_rect()), "수량은 아이템 이미지 영역 안에서 우하단에 겹쳐 표시한다")
		check(field_socket.visible and not button.get_node("Socket").visible and field_style.border_width_left == 1 and field_style.border_width_top == 1 and field_style.border_width_right == 1 and field_style.border_width_bottom == 1, "필드 아이템 칸은 사방 1px 테두리만 표시")
		check(ui.quick_slots[slot].get_node("Icon").get_rect().get_center().is_equal_approx(field_socket.get_rect().get_center() + Vector2(1, 0)), "아이템은 슬롯 중앙보다 오른쪽 1px에 표시한다")
		check(Rect2(Vector2.ZERO, button.size).encloses(ui.quick_slots[slot].get_node("Key").get_rect()), "키 번호는 슬롯 밖으로 올라가지 않는다")
		var field_key: Label = button.get_node("Key")
		var badge_rect := field_key.get_rect()
		check(badge_rect.position == Vector2(4, 2) and field_key.get_theme_font_size("font_size") == 8 and field_key.text == str((slot + 1) % 10), "필드 퀵슬롯 번호 1–9, 0을 왼쪽 위에 표시")
		check(field_key.theme_type_variation == (&"SelectedQuickSlotNumber" if inventory.selected_slot == slot else &"QuickSlotNumber"), "번호 박스를 사용하지 않고 선택한 번호만 강조")
		for item in inventory.catalog.values():
			var icon: TextureRect = ui.quick_slots[slot].get_node("Icon")
			var pixels: Image = item.icon.get_image()
			pixels.resize(int(icon.size.x), int(icon.size.y), Image.INTERPOLATE_NEAREST)
			var overlap := Rect2i(icon.get_rect().intersection(badge_rect))
			if overlap.has_area():
				overlap.position -= Vector2i(icon.position)
				check(not pixels.get_region(overlap).get_used_rect().has_area(), "키 번호와 %s 아이콘의 불투명 픽셀이 겹치지 않는다" % item.display_name)
	check(inventory.consume("spinach_seed", 93), "수량 표시 테스트 후 초기 보유량 복원")

	check(work.try_start(), "Bare hands can till")
	check(visual.animation == &"hands_down", "Bare hand work animation")
	player._physics_process(1.5)
	check(work.is_working() and is_equal_approx(work.progress, 0.5), "Bare hands require three seconds")
	var original_cell: Vector2i = work.work_cell
	inventory.select_slot(2)
	check(work.state == Tilling.State.CANCELLED and work.progress == 0.0, "Changing equipment cancels old work")
	work.advance(100.0)
	check(scene.grid.can_till(original_cell), "Changed item cannot complete old work later")
	check(work.try_start() and work.active_action == "till" and work.active_tool == player.bare_hands_tool and inventory.selected_slot == 2, "씨앗으로 파종할 수 없으면 선택 슬롯을 유지하고 맨손 경작")
	check(inventory.quantity("spinach_seed") == 6 and not held.visible, "맨손 대체 작업 중 씨앗은 보존하고 손 아이템 숨김")
	work.cancel()
	check(held.visible and inventory.selected_id() == "spinach_seed", "취소 후 선택한 씨앗 표시 복구")
	inventory.select_slot(3)
	check(work.try_start() and work.active_action == "till" and work.active_tool == player.bare_hands_tool and inventory.selected_slot == 3, "물뿌리개로 할 수 없으면 선택 슬롯을 유지하고 맨손 경작")
	work.cancel()
	check(held.visible and inventory.selected_id() == "watering_can", "맨손 취소 후 물뿌리개 복구")
	inventory.select_slot(0)
	check(work.try_start(), "Return to bare hands")
	player._physics_process(2.999)
	check(work.is_working() and scene.grid.can_till(original_cell), "No early bare hand commit")
	player._physics_process(0.0011)
	check(work.state == Tilling.State.COMPLETED and not scene.grid.can_till(original_cell), "Bare hand completion commits exactly once")
	check(not work.try_start(), "Already tilled cell rejects bare hands")

	# 호미는 실제 초기 지급이 아니라 획득 이후 동작을 검수하는 fixture다.
	inventory.assign_slot(1, "hoe")
	inventory.select_slot(1)
	player.configure(scene.grid, 5.0, original_cell + Vector2i.LEFT)
	Fixture.stand_by(player, original_cell + Vector2i.LEFT)
	check(work.tool.work_duration == 2.0 and work.try_start(), "장착한 호미로 2초 경작 시작")
	check(visual.animation == &"hoe_down" and held.visible, "Hoe work uses separate held layer")
	visual.pause()
	visual.frame = 3
	check(held._work_frame == 3 and held._working, "Tool pose follows body frame immediately")
	check(held._item.work_texture != visual.sprite_frames.get_frame_texture(visual.animation, 3), "Body and tool sprites are separate")
	var hoe_cell: Vector2i = work.work_cell
	player._physics_process(1.0)
	check(is_equal_approx(work.progress, 0.5), "호미 경작 1초에 절반 진행")
	inventory.select_slot(0)
	check(work.state == Tilling.State.CANCELLED and scene.grid.can_till(hoe_cell), "Hoe-to-hands change cancels rather than retiming")
	inventory.select_slot(1)
	check(work.try_start(), "Restart with hoe")
	player._physics_process(2.0)
	check(work.state == Tilling.State.COMPLETED and inventory.quantity("hoe") == 1, "Hoe completion does not consume equipment")
	check(work.active_tool == inventory.catalog["hoe"].tilling_tool and work.work_cell == hoe_cell, "Operation keeps its started tool and target")

	# 데이터에 지원 작업이 없는 도구도 공통 시스템에서 거절한다.
	var unsupported = load("res://config/default_hoe.tres").duplicate()
	unsupported.supported_actions = PackedStringArray()
	player.configure(scene.grid, 5.0, original_cell + Vector2i.UP, unsupported)
	Fixture.stand_by(player, original_cell + Vector2i.UP)
	Fixture.stand_by(player, original_cell + Vector2i.UP)
	check(work.try_start() and work.active_action == "till" and work.active_tool == player.bare_hands_tool, "지원 작업이 없는 도구는 맨손 가능 작업으로 대체")
	work.cancel()
	player.configure(scene.grid, 5.0, original_cell + Vector2i.UP)
	Fixture.stand_by(player, original_cell + Vector2i.UP)
	check(work.try_start(), "Start before opening bag")
	send_key(KEY_I)
	await process_frame
	send_key(KEY_I, false)
	check(ui.panel.visible and player.inventory_open and not work.is_working(), "Opening inventory cancels current work")
	var selection_sound: AudioStreamPlayer = ui.get_node("SelectionSound")
	check(not selection_sound.playing, "가방을 열 때는 선택 효과음이 재생되지 않는다")
	await process_frame
	check(inventory.bag_index("spinach_seed") == -1 and inventory.bag_index("watering_can") == -1, "퀵슬롯의 초기 씨앗과 물뿌리개는 가방 칸을 차지하지 않는다")
	await drag_slot(ui.quick_slots[2], ui.bag_slots[8])
	var seed_slot = ui.bag_slots[8]
	for i in Inventory.SLOT_COUNT:
		var quick: Button = ui.quick_slots[i]
		check(quick.size == Vector2(36, 36) and ui.panel.get_global_rect().encloses(quick.get_global_rect()), "가방에서 36px 퀵슬롯이 창에 들어옴")
		var bag_key: Label = ui.quick_slots[i].get_node("Key")
		var number_style := &"SelectedBagQuickSlotNumber" if inventory.selected_slot == i else &"BagQuickSlotNumber"
		check(bag_key.position == Vector2(4, 2) and bag_key.get_theme_font_size("font_size") == 8 and bag_key.theme_type_variation == number_style, "가방 퀵슬롯 번호의 위치와 크기 및 선택 색상 확인")
	for slot in [ui.quick_slots[0], ui.bag_slots[0]]:
		var surface: Panel = slot.get_node("ThinSocket")
		var style: StyleBoxFlat = surface.get_theme_stylebox("panel")
		check(surface.visible and not slot.get_node("Socket").visible and style.border_width_left == 2 and style.border_width_top == 2 and style.border_width_right == 2 and style.border_width_bottom == 2, "가방 퀵슬롯과 소지품 칸은 2px 테두리 사용")
	var grid = ui.panel.find_child("BagGrid", true, false)
	check(grid.columns == 6 and grid.get_child_count() == 18 and ui.bag_slots[0].size == Vector2(48, 48), "소지품 6열 18칸과 칸당 48px 유지")
	check(ui.quick_bar.columns == 10 and ui.quick_slots.size() == 10 and ui.quick_slots[0].position.y == ui.quick_slots[9].position.y, "가방에서 퀵슬롯 열 칸을 한 줄에 표시")
	check(ui.panel.get_global_rect().get_center().is_equal_approx(root.get_visible_rect().get_center()), "가방을 화면 중앙에 표시한다")
	check(ui.get_node("Dimmer").visible and ui.panel.is_ancestor_of(ui.quick_bar), "배경을 어둡게 하고 장착 슬롯을 가방 안에 표시한다")
	check_item_tip(seed_slot._make_custom_tooltip(seed_slot.tooltip_text), ["시금치 씨앗", "수확 도구 및 계절", "성장", "60초", "구매", "%d원" % inventory.catalog.spinach_seed.buy_price, "1–9, 0 또는 드래그 · 퀵슬롯 등록\n우클릭 · 폐기 메뉴"])
	var tooltip = preload("res://features/inventory/item_tooltip.gd")
	check_item_tip(tooltip.new("호미", inventory.catalog.hoe), ["호미", "용도", "경작 · 작물 수확", "경작 시간", "2초", "수확 가능 등급", "1등급까지", "수확 시간 단축", "50%", "작업 범위", "1칸 거리", "구매", "%d원" % inventory.catalog.hoe.buy_price])
	for sample in [["fertilizer", "소똥 비료", "하급", "10%", "7원"], ["bone_meal", "뼛가루 비료", "중급", "15%", "10원"], ["bat_guano", "박쥐똥 비료", "상급", "20%", "16원"]]:
		var feed = inventory.catalog[sample[0]]
		var words := [sample[1], "등급", sample[2], "성장 시간 단축", sample[3], "희귀 작물", "%d%%" % feed.rare_percent]
		words.append_array(["구매", sample[4]])
		check_item_tip(tooltip.new(feed.display_name, feed), words)
	check_item_tip(tooltip.new("상추", inventory.catalog.lettuce), ["상추", "판매", "%d원" % inventory.catalog.lettuce.sell_price])
	check_item_tip(tooltip.new("거대 상추", inventory.catalog.giant_lettuce), ["거대 상추", "등급", "희귀", "판매", "%d원" % inventory.catalog.giant_lettuce.sell_price])
	check(seed_slot.get_node("Count").text == "6", "가방 수량을 아이콘에 겹쳐 표시한다")
	check(not work.try_start(), "Bag blocks world work")
	send_key(KEY_SPACE)
	await process_frame
	send_key(KEY_SPACE, false)
	check(not work.is_working(), "Physical Space cannot work behind bag")
	var before: Vector2 = player.position
	Input.action_press("move_right")
	player._physics_process(0.2)
	Input.action_release("move_right")
	check(player.position == before, "Bag prevents starting movement")
	click_button(seed_slot)
	check(selection_sound.playing, "가방 아이템을 클릭하면 선택 효과음이 재생된다")
	selection_sound.stop()
	send_key(KEY_2)
	send_key(KEY_2, false)
	check(inventory.slot_item(1) == "spinach_seed" and inventory.slot_item(2) == "", "숫자키로 선택한 씨앗을 재등록한다")
	check(seed_slot.item_id == "hoe" and inventory.bag_index("spinach_seed") == -1, "장착 교체 시 호미는 씨앗이 있던 가방 칸으로 돌아간다")
	await drag_slot(ui.quick_slots[1], ui.bag_slots[9])
	check(inventory.bag_item(9) == "spinach_seed" and ui.quick_slots[1].item_id == "", "드래그해서 빈 가방 칸으로 이동한다")
	await drag_slot(ui.quick_slots[3], seed_slot)
	check(ui.quick_slots[3].item_id == "hoe" and seed_slot.item_id == "watering_can", "퀵슬롯 아이템을 점유된 가방 칸에 놓으면 서로 교환한다")
	var water_index: int = inventory.bag_index("watering_can")
	await drag_slot(ui.bag_slots[9], ui.bag_slots[water_index])
	check(inventory.bag_item(9) == "watering_can" and inventory.bag_item(water_index) == "spinach_seed", "가방의 두 아이템 위치를 교환한다")
	await drag_slot(ui.bag_slots[water_index], ui.quick_slots[7])
	check(inventory.slot_item(7) == "spinach_seed" and inventory.slot_item(1) == "", "가방에서 8번 슬롯으로 끌어 등록한다")
	await drag_slot(ui.quick_slots[7], ui.quick_slots[1])
	check(inventory.slot_item(1) == "spinach_seed" and inventory.slot_item(7) == "", "장착 슬롯 간 끌기로 참조를 옮긴다")
	await drag_slot(ui.quick_slots[1], ui.bag_slots[7])
	check(inventory.slot_item(1) == "" and inventory.bag_item(7) == "spinach_seed", "장착 아이템을 가방에 놓으면 해제한다")
	check(inventory.quantity("spinach_seed") == 6 and inventory.quantity("watering_can") == 1, "이동과 등록 중 보유 수량을 보존한다")
	send_key(KEY_LEFT)
	send_key(KEY_LEFT, false)
	check(ui.bag_slots[6].get_node("ThinSocket").theme_type_variation == &"SelectedBagSlot", "방향키로 가방 선택 칸을 옮기면 얇은 금테 표시")
	check(not selection_sound.playing, "빈 가방 칸에서는 선택 효과음이 재생되지 않는다")
	send_key(KEY_RIGHT)
	send_key(KEY_RIGHT, false)
	check(selection_sound.playing, "방향키로 아이템을 선택해도 효과음이 재생된다")
	send_key(KEY_0)
	send_key(KEY_0, false)
	check(inventory.slot_item(9) == "spinach_seed", "방향키로 고른 소지품을 0번 키로 등록한다")
	var unassign := InputEventMouseButton.new()
	unassign.position = ui.quick_slots[9].get_global_rect().get_center()
	unassign.global_position = unassign.position
	unassign.button_index = MOUSE_BUTTON_RIGHT
	unassign.pressed = true
	root.push_input(unassign, true)
	unassign.pressed = false
	root.push_input(unassign, true)
	check(inventory.slot_item(9).is_empty() and inventory.bag_index("spinach_seed") >= 0 and inventory.quantity("spinach_seed") == 6, "0번을 우클릭해 해제하면 씨앗 여섯 개가 가방으로 돌아간다")
	click_button(ui.bag_slots[inventory.bag_index("spinach_seed")])
	await process_frame
	var assign: Button = ui.get_node("%Assign")
	check(ui.get_node("%ItemTitle").text == "시금치 씨앗" and ui.get_node("%ItemIcon").texture == inventory.catalog.spinach_seed.icon, "선택 씨앗의 이름과 아이콘 표시")
	click_button(assign)
	check(assign.text == "등록할 칸 선택" and inventory.slot_item(9).is_empty(), "등록 대상 선택 전에는 이동하지 않음")
	click_button(ui.quick_slots[9])
	check(inventory.slot_item(9) == "spinach_seed" and assign.text == "퀵슬롯 해제", "버튼과 슬롯 클릭으로 등록")
	click_button(assign)
	check(inventory.slot_item(9).is_empty() and inventory.quantity("spinach_seed") == 6, "상세 패널에서 해제해도 수량 유지")
	send_key(KEY_ESCAPE)
	await process_frame
	send_key(KEY_ESCAPE, false)
	check(not ui.panel.visible and not player.inventory_open, "Escape closes bag")
	# Tab은 UI 기본 포커스 이동보다 먼저 가방 토글로 처리되어야 한다.
	send_key(KEY_TAB)
	await process_frame
	send_key(KEY_TAB, false)
	check(ui.panel.visible and player.inventory_open, "Tab으로 가방을 연다")
	send_key(KEY_TAB, true, true)
	check(ui.panel.visible, "Tab 길게 누르기는 재토글하지 않는다")
	send_key(KEY_TAB)
	await process_frame
	send_key(KEY_TAB, false)
	check(not ui.panel.visible and not player.inventory_open, "Tab으로 가방을 닫는다")
	var move_start: Vector2 = player.position
	Input.action_press("move_right")
	player._physics_process(0.05)
	var bag_position: Vector2 = player.position
	ui.set_inventory_open(true)
	player._physics_process(1.0)
	Input.action_release("move_right")
	check(bag_position.x > move_start.x and not player.is_moving, "가방을 열면 자유 이동이 멈춘다")
	check(player.position == bag_position, "가방을 연 위치에 그대로 선다")
	ui.set_inventory_open(false)
	var plain_ground := Vector2i(4, 4)
	player.configure(scene.grid, 5.0, plain_ground)
	for id in ["spinach_seed", "watering_can"]:
		inventory.assign_slot(2, id)
		inventory.select_slot(2)
		work.select_cell(plain_ground)
		check(not work.try_start(), "밭 밖 빈 땅에서 씨앗과 물뿌리개로 작업을 시작할 수 없음")
		for entry in [["move_left", 1], ["move_right", 2], ["move_up", 3], ["move_down", 0]]:
			Input.action_press(entry[0])
			player._physics_process(0.2)
			Input.action_release(entry[0])
			player._physics_process(0.0)
			check(held.visible and held._direction == entry[1], "Walking preserves directional held item")
			check(visual.animation == StringName("idle_" + String(entry[0]).trim_prefix("move_")), "Rest animation after held-item movement")
	inventory.assign_slot(2, "spinach_seed")
	inventory.select_slot(2)
	check(inventory.consume("spinach_seed", 2), "Quantity changes through one inventory source")
	check(ui.quick_slots[2].get_node("Count").text == "4", "Quick slot displays remaining shared count")
	check(inventory.consume("spinach_seed", 4), "Consume final seed")
	check(inventory.slot_item(2) == "" and not held.visible and work.tool.tool_name == "맨손", "Exhaustion clears slot and held item and equips hands")
	check(ui.quick_slots[2].get_node("Count").text == "" and ui.quick_slots[2].get_node("Icon").texture == null, "Empty slot UI matches inventory")
	await Fixture.finish_scene(scene)
	print("Inventory and tool checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
