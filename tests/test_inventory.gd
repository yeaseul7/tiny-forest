extends SceneTree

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

func send_key(code: Key, pressed: bool = true, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var model = Inventory.new(Setup)
	var other = Inventory.new(Setup)
	check(model.money == 0 and model.selected_slot == 0, "Zero funds and slot one selected")
	check(model.slot_item(0) == "" and model.slot_item(1) == "", "First two slots are empty")
	check(model.slot_item(2) == "lettuce_seed" and model.slot_item(3) == "watering_can", "Configured initial layout")
	check(model.quantity("lettuce_seed") == 5 and model.quantity("watering_can") == 1, "Configured item quantities")
	check(model.quantity("hoe") == 0 and not model.catalog.has("hands"), "No initial hoe or bare hands item")
	check(not model.assign_slot(0, "hoe") and not model.assign_slot(4, "lettuce_seed"), "Reject unowned items and invalid slots")
	check(not model.select_slot(-1) and not model.select_slot(4), "Reject invalid selection")
	for index in range(40):
		var slot := index % 4
		check(model.assign_slot(slot, "lettuce_seed"), "Move item reference between slots")
		var references := 0
		for candidate in range(4):
			if model.slot_item(candidate) == "lettuce_seed":
				references += 1
		check(references == 1 and model.quantity("lettuce_seed") == 5, "Registration never duplicates or consumes items")
	model.assign_slot(0, "lettuce_seed")
	model.assign_slot(0, "")
	check(model.quantity("lettuce_seed") == 5, "Unregister keeps ownership")
	check(model.quantity("watering_can") == 1, "Overwritten slot keeps item ownership")
	model.assign_slot(1, "lettuce_seed")
	model.select_slot(1)
	check(model.consume("lettuce_seed", 2) and model.quantity("lettuce_seed") == 3, "Consume shared quantity")
	check(model.slot_item(1) == "lettuce_seed", "Partially consumed slot remains linked")
	check(not model.consume("lettuce_seed", 4) and not model.consume("watering_can"), "Reject over-consumption and durable tool consumption")
	check(not model.consume("lettuce_seed", 0) and not model.consume("lettuce_seed", -1), "Reject invalid consume amounts")
	check(model.consume("lettuce_seed", 3) and model.selected_id().is_empty(), "Exhaustion empties selected slot")
	check(model.quantity("lettuce_seed") == 0, "Exhausted item has no remaining quantity")
	check(other.quantity("lettuce_seed") == 5 and other.slot_item(2) == "lettuce_seed", "Instances do not share runtime state")
	check(not model.add_item("hoe", 2) and not model.add_item("unknown"), "Respect data-defined limits and known ids")
	check(not model.add_item("lettuce_seed", 9223372036854775807), "Huge quantity cannot overflow validation")
	check(model.add_item("hoe") and model.quantity("hoe") == 1, "Acquired hoe can enter inventory")
	check(not model.add_item("hoe"), "Durable tool respects maximum quantity")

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
	check(not held.visible and not ui.panel.visible, "Initial hands empty and bag closed")
	for slot in range(4):
		send_key(KEY_1 + slot)
		await process_frame
		send_key(KEY_1 + slot, false)
		check(inventory.selected_slot == slot, "Physical number key selects matching slot")
		check(held.visible == (slot >= 2), "Held layer matches selected item")
		check(ui.get_node("QuickSlots/Slot%d" % (slot + 1)).get_theme_stylebox("normal") == ui._highlight, "Selected slot is highlighted")
	send_key(KEY_1, true, true)
	check(inventory.selected_slot == 3, "Number key echo is ignored")
	ui.get_node("QuickSlots/Slot1").pressed.emit()
	check(inventory.selected_slot == 0 and not held.visible, "Mouse slot selection also equips hands")

	check(work.try_start(), "Bare hands can till")
	check(visual.animation == &"hands_down", "Bare hand work animation")
	player._physics_process(1.5)
	check(work.is_working() and is_equal_approx(work.progress, 0.5), "Bare hands require three seconds")
	var original_cell: Vector2i = player.current_cell
	inventory.select_slot(2)
	check(work.state == Tilling.State.CANCELLED and work.progress == 0.0, "Changing equipment cancels old work")
	work.advance(100.0)
	check(scene.grid.can_till(original_cell), "Changed item cannot complete old work later")
	check(not work.try_start() and work.tool == null, "Seeds cannot till")
	inventory.select_slot(3)
	check(not work.try_start() and work.tool == null, "Watering can cannot till")
	inventory.select_slot(0)
	check(work.try_start(), "Return to bare hands")
	player._physics_process(2.999)
	check(work.is_working() and scene.grid.can_till(original_cell), "No early bare hand commit")
	player._physics_process(0.0011)
	check(work.state == Tilling.State.COMPLETED and not scene.grid.can_till(original_cell), "Bare hand completion commits exactly once")
	check(not work.try_start(), "Already tilled cell rejects bare hands")

	# 호미는 실제 초기 지급이 아니라 획득 이후 동작을 검수하는 fixture다.
	inventory.add_item("hoe")
	inventory.assign_slot(1, "hoe")
	inventory.select_slot(1)
	player.configure(scene.grid, 5.0, original_cell + Vector2i.LEFT)
	check(work.tool.work_duration == 1.5 and work.try_start(), "Selected owned hoe halves work time")
	check(visual.animation == &"hoe_down" and held.visible, "Hoe work uses separate held layer")
	visual.pause()
	visual.frame = 3
	check(held._work_frame == 3 and held._working, "Tool pose follows body frame immediately")
	check(held._item.work_texture != visual.sprite_frames.get_frame_texture(visual.animation, 3), "Body and tool sprites are separate")
	var hoe_cell: Vector2i = player.current_cell
	player._physics_process(0.75)
	check(is_equal_approx(work.progress, 0.5), "Hoe halfway at 0.75 seconds")
	inventory.select_slot(0)
	check(work.state == Tilling.State.CANCELLED and scene.grid.can_till(hoe_cell), "Hoe-to-hands change cancels rather than retiming")
	inventory.select_slot(1)
	check(work.try_start(), "Restart with hoe")
	player._physics_process(1.5)
	check(work.state == Tilling.State.COMPLETED and inventory.quantity("hoe") == 1, "Hoe completion does not consume equipment")
	check(work.active_tool == inventory.catalog["hoe"].tilling_tool and work.work_cell == hoe_cell, "Operation keeps its started tool and target")

	# 데이터에 지원 작업이 없는 도구도 공통 시스템에서 거절한다.
	var unsupported = load("res://config/default_hoe.tres").duplicate()
	unsupported.supported_actions = PackedStringArray()
	player.configure(scene.grid, 5.0, original_cell + Vector2i.UP, unsupported)
	check(not work.try_start(), "Unsupported action is rejected from tool data")
	player.configure(scene.grid, 5.0, original_cell + Vector2i.UP)
	check(work.try_start(), "Start before opening bag")
	send_key(KEY_I)
	await process_frame
	send_key(KEY_I, false)
	check(ui.panel.visible and player.inventory_open and not work.is_working(), "Opening inventory cancels current work")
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
	var rows = ui.panel.find_child("Row_lettuce_seed", true, false)
	rows.get_node("Assign2").pressed.emit()
	check(inventory.slot_item(1) == "lettuce_seed" and inventory.slot_item(2) == "", "Bag registration moves item reference")
	check(inventory.quantity("lettuce_seed") == 5 and inventory.quantity("hoe") == 1, "Replacing slot loses no inventory items")
	ui.panel.find_child("Row_lettuce_seed", true, false).get_node("Unregister").pressed.emit()
	check(inventory.slot_item(1) == "" and inventory.quantity("lettuce_seed") == 5, "Bag unregister keeps quantity")
	send_key(KEY_ESCAPE)
	await process_frame
	send_key(KEY_ESCAPE, false)
	check(not ui.panel.visible and not player.inventory_open, "Escape closes bag")
	var move_start: Vector2i = player.current_cell
	Input.action_press("move_right")
	player._physics_process(0.05)
	ui.set_inventory_open(true)
	player._physics_process(1.0)
	Input.action_release("move_right")
	check(player.current_cell == move_start + Vector2i.RIGHT and not player.is_moving, "Opening bag finishes only the current tile step")
	check(player.position == scene.grid.cell_center(player.current_cell), "Bag does not strand player between tiles")
	ui.set_inventory_open(false)
	for id in ["lettuce_seed", "watering_can"]:
		inventory.assign_slot(2, id)
		inventory.select_slot(2)
		check(not work.try_start(), "Non-tilling items remain blocked")
		for entry in [["move_left", 1], ["move_right", 2], ["move_up", 3], ["move_down", 0]]:
			Input.action_press(entry[0])
			player._physics_process(0.2)
			Input.action_release(entry[0])
			check(held.visible and held._direction == entry[1], "Walking preserves directional held item")
			check(visual.animation == StringName("idle_" + String(entry[0]).trim_prefix("move_")), "Rest animation after held-item movement")
	inventory.assign_slot(2, "lettuce_seed")
	inventory.select_slot(2)
	check(inventory.consume("lettuce_seed", 2), "Quantity changes through one inventory source")
	check(ui._counts[2].text == "3", "Quick slot displays remaining shared count")
	check(inventory.consume("lettuce_seed", 3), "Consume final seed")
	check(inventory.slot_item(2) == "" and not held.visible and work.tool.tool_name == "맨손", "Exhaustion clears slot and held item and equips hands")
	check(ui._counts[2].text == "" and ui._icons[2].texture == null, "Empty slot UI matches inventory")
	scene.free()
	print("Inventory and tool checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures else 0)
