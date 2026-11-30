extends RefCounted

signal changed

const SLOT_COUNT := 4
var catalog: Dictionary[String, Resource] = {}
var _quantities: Dictionary[String, int] = {}
var _slots: Array[String] = ["", "", "", ""]
var selected_slot: int = 0
var money: int = 0

func _init(settings: Resource) -> void:
	for item in settings.items:
		assert(not item.id.is_empty() and not catalog.has(item.id))
		catalog[item.id] = item
	for id in settings.initial_quantities:
		var count: int = settings.initial_quantities[id]
		assert(catalog.has(id) and count > 0 and count <= catalog[id].max_quantity)
		_quantities[id] = count
	assert(settings.initial_slots.size() == SLOT_COUNT)
	for slot in range(SLOT_COUNT):
		var assigned := assign_slot(slot, settings.initial_slots[slot])
		assert(assigned)
	assert(settings.initial_selected_slot >= 0 and settings.initial_selected_slot < SLOT_COUNT)
	selected_slot = settings.initial_selected_slot
	money = settings.initial_money

func quantity(id: String) -> int:
	return _quantities.get(id, 0)

func slot_item(slot: int) -> String:
	return _slots[slot] if slot >= 0 and slot < SLOT_COUNT else ""

func selected_id() -> String:
	return slot_item(selected_slot)

func selected_item() -> Resource:
	return catalog.get(selected_id())

func select_slot(slot: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	if selected_slot != slot:
		selected_slot = slot
		changed.emit()
	return true

func assign_slot(slot: int, id: String) -> bool:
	if slot < 0 or slot >= SLOT_COUNT or (not id.is_empty() and quantity(id) <= 0):
		return false
	if _slots[slot] == id:
		return true
	# 슬롯은 수량을 가지지 않는 참조다. 같은 아이템 등록은 기존 슬롯에서 옮긴다.
	if not id.is_empty():
		var previous := _slots.find(id)
		if previous >= 0:
			_slots[previous] = ""
	_slots[slot] = id
	changed.emit()
	return true

func add_item(id: String, amount: int = 1) -> bool:
	if not catalog.has(id) or amount <= 0 or amount > catalog[id].max_quantity - quantity(id):
		return false
	_quantities[id] = quantity(id) + amount
	changed.emit()
	return true

func consume(id: String, amount: int = 1) -> bool:
	if not catalog.has(id) or not catalog[id].consumable or amount <= 0 or quantity(id) < amount:
		return false
	var remaining := quantity(id) - amount
	if remaining > 0:
		_quantities[id] = remaining
	else:
		_quantities.erase(id)
		for slot in range(SLOT_COUNT):
			if _slots[slot] == id:
				_slots[slot] = ""
	changed.emit()
	return true
