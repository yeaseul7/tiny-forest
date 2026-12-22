extends ColorRect

const Slot = preload("res://features/inventory/inventory_slot.gd")
const SLOT_SCENE = preload("res://features/inventory/inventory_slot.tscn")
const Chest = preload("res://features/storage/wooden_chest.gd")
@onready var panel: Control = $Frame
var player: Node2D
var inventory: RefCounted
var world: Node2D
var chest: Chest
var _indoor_remove: Callable
signal indoor_closed

func configure(actor: Node2D, items: RefCounted, chest_world: Node2D) -> void:
	player = actor
	inventory = items
	world = chest_world
	world.open_requested.connect(open)
	inventory.changed.connect(refresh)
	%Close.pressed.connect(close)
	%Remove.pressed.connect(_remove)
	%Sort.pressed.connect(_sort)
	%Deposit.pressed.connect(_deposit)
	%AmountMode.toggled.connect(%Amount.set_visible)
	%Amount.max_value = inventory.store.limit
	resized.connect(_fit)

func open(cell: Vector2i) -> void:
	if player.interaction_blocked or not player.grid.chests.has(cell):
		return
	world.sprites[cell].play()
	_show_storage(player.grid.chests[cell])

func open_indoor(box: Chest, remove_box: Callable) -> void:
	_indoor_remove = remove_box
	_show_storage(box)

func _show_storage(box: Chest) -> void:
	chest = box
	player.storage_open = true
	%AmountMode.button_pressed = false
	%Amount.value = 1
	%Status.text = " "
	show()
	_fit()
	refresh()
	%Close.grab_focus()

func close() -> void:
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	if chest and not _indoor_remove.is_valid() and world.sprites.has(chest.cell):
		world.sprites[chest.cell].play_backwards()
	chest = null
	player.storage_open = false
	hide()
	if _indoor_remove.is_valid():
		_indoor_remove = Callable()
		indoor_closed.emit()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.keycode == KEY_E and event.pressed and not event.echo and not get_viewport().gui_is_dragging():
		if chest.expand(inventory):
			refresh()
		get_viewport().set_input_as_handled()
	if visible and event.is_action_pressed("cancel_work"):
		close()
		get_viewport().set_input_as_handled()

func _fit() -> void:
	if not visible:
		return
	for grid: GridContainer in [%BagGrid, %ChestGrid]:
		grid.columns = clampi(floori((($Frame.size.x - 32) / 2.0 - 10) / 39.0), 1, 6)

func skin_texture(_role: StringName, fallback: Texture2D) -> Texture2D:
	return fallback

func slot_hint(_slot: Slot) -> String:
	return tr("클릭 · 반대편으로 이동\n드래그 · 위치 선택\n수량 지정 후 같은 쪽 빈칸으로 드래그 · 나누기")

func refresh() -> void:
	if not visible or chest == null:
		return
	_refresh_side(%BagGrid, inventory.store, true, %BagTitle)
	_refresh_side(%ChestGrid, chest.store, false, %ChestTitle)

func _refresh_side(grid: GridContainer, store: RefCounted, bag: bool, title: Label) -> void:
	var used := 0
	var capacity: int = store.slots.size() - store.reserved
	for i in capacity:
		var index: int = i + store.reserved
		var slot: Slot
		if i == grid.get_child_count():
			slot = SLOT_SCENE.instantiate()
			grid.add_child(slot)
			slot.setup(self, false, index)
			slot.set_meta("bag", bag)
		else:
			slot = grid.get_child(i)
		slot.show()
		var id: String = store.item(index)
		if not id.is_empty():
			used += 1
		slot.refresh(id, inventory.catalog.get(id), store.count_at(index), false)
	for i in range(capacity, grid.get_child_count()):
		grid.get_child(i).hide()
	title.text = tr("%s   %d / %d칸") % [tr("인벤토리") if bag else tr("상자"), used, capacity]
	if not bag and capacity == 12 and inventory.quantity("chest_upgrade"):
		title.text += "  E · " + tr("상자 확장")

func _amount(slot: Slot) -> int:
	var origin = inventory.store if slot.get_meta("bag") else chest.store
	var count: int = origin.count_at(slot.index)
	return mini(count, int(%Amount.value)) if %AmountMode.button_pressed else count

func choose(slot: Slot) -> void:
	if not slot.item_id.is_empty():
		_result(inventory.transfer(chest.store, slot.get_meta("bag"), slot.index, _amount(slot)))

func move_item(source: Slot, target: Slot) -> void:
	var bag: bool = source.get_meta("bag")
	if bag == target.get_meta("bag"):
		var store = inventory.store if bag else chest.store
		_result(store.move_inside(source.index, target.index, _amount(source)))
	else:
		_result(inventory.transfer(chest.store, bag, source.index, _amount(source), target.index))

func _result(ok: bool) -> void:
	%Status.text = " " if ok else tr("옮길 공간과 수량을 확인해 주세요.")
	refresh()

func _sort() -> void:
	inventory.store.tidy()
	chest.store.tidy()
	inventory._finish_change()
	_result(true)

func _deposit() -> void:
	_result(inventory.deposit_all(chest.store))

func _remove() -> void:
	if _indoor_remove.is_valid():
		var message: String = _indoor_remove.call(chest.cell)
		if message.is_empty():
			close()
		else:
			%Status.text = message
		return
	var reason: String = player.grid.removal_error(chest.cell, inventory)
	if not reason.is_empty():
		%Status.text = reason
	elif player.grid.remove_chest(chest.cell, inventory):
		close()
