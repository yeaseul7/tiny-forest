extends RefCounted

signal changed

const SHOP = preload("res://config/shop/farm_shop.tres")
const SLOT_COUNT := 4
var catalog: Dictionary[String, Resource] = {}
var _quantities: Dictionary[String, int] = {}
var _slots: Array[String] = ["", "", "", ""]
# 가방 칸에는 아이템 ID만 보관하고 수량은 _quantities에서 공유한다.
var _bag: Array[String] = []
var selected_slot: int = 0
var money: int = 0

func _init(settings: Resource) -> void:
	for item in settings.items:
		assert(not item.id.is_empty() and not catalog.has(item.id))
		catalog[item.id] = item
		if item.crop != null:
			var produce := preload("res://config/item_definition.gd").new()
			produce.id = String(item.crop.id)
			produce.display_name = item.crop.display_name
			produce.icon = item.crop.produce_icon
			produce.sell_price = item.crop.produce_sell_price
			produce.kind = produce.Kind.CROP
			produce.max_quantity = 99
			catalog[produce.id] = produce
	for id in settings.initial_quantities:
		var count: int = settings.initial_quantities[id]
		assert(catalog.has(id) and count > 0 and count <= catalog[id].max_quantity)
		_quantities[id] = count
	_bag.resize(12)
	for id in catalog:
		if quantity(id) > 0:
			_place_in_bag(id)
	assert(settings.initial_slots.size() == SLOT_COUNT)
	for slot in range(SLOT_COUNT):
		var assigned := assign_slot(slot, settings.initial_slots[slot])
		assert(assigned)
	assert(settings.initial_selected_slot >= 0 and settings.initial_selected_slot < SLOT_COUNT)
	selected_slot = settings.initial_selected_slot
	money = settings.initial_money

func bag_size() -> int:
	return _bag.size()

func bag_item(index: int) -> String:
	return _bag[index] if index >= 0 and index < _bag.size() else ""

func bag_index(id: String) -> int:
	return _bag.find(id)

func _place_in_bag(id: String) -> void:
	var index := _bag.find("")
	if index < 0:
		index = _bag.size()
		_bag.resize(index + 4)
	_bag[index] = id

func move_to_bag(id: String, target: int, from_quick: int = -1) -> bool:
	var source := bag_index(id)
	if id.is_empty() or source < 0 or target < 0 or target >= bag_size():
		return false
	if from_quick != -1:
		if slot_item(from_quick) != id:
			return false
		_slots[from_quick] = ""
	_bag[source] = _bag[target]
	_bag[target] = id
	changed.emit()
	return true

func swap_quick_slots(source: int, target: int) -> bool:
	var id := slot_item(source)
	if id.is_empty() or target < 0 or target >= SLOT_COUNT:
		return false
	_slots[source] = _slots[target]
	_slots[target] = id
	changed.emit()
	return true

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

func first_empty_quick_slot() -> int:
	return _slots.find("")

func add_item(id: String, amount: int = 1, register_if_empty: bool = false) -> bool:
	if not catalog.has(id) or amount <= 0 or amount > catalog[id].max_quantity - quantity(id):
		return false
	if quantity(id) == 0:
		_place_in_bag(id)
	_quantities[id] = quantity(id) + amount
	if register_if_empty and not _slots.has(id):
		var empty := first_empty_quick_slot()
		if empty >= 0:
			_slots[empty] = id
	changed.emit()
	return true

func purchase_error(id: String, amount: int = 1) -> String:
	var item: Resource = catalog.get(id)
	if not SHOP.offers(item) or amount <= 0:
		return "구매할 수 없는 품목 또는 수량입니다."
	if amount > item.max_quantity - quantity(id) or (quantity(id) == 0 and not _bag.has("")):
		return "가방에 담을 공간이 부족해."
	if money < item.buy_price * amount:
		return "돈이 조금 부족한 것 같은데?"
	return ""

func can_purchase(id: String, amount: int = 1) -> bool:
	return purchase_error(id, amount).is_empty()

func purchase(id: String, amount: int = 1) -> bool:
	if not can_purchase(id, amount):
		return false
	money -= catalog[id].buy_price * amount
	return add_item(id, amount)

func sale_quote(order: Dictionary) -> int:
	var total := 0
	for id in order:
		var item: Resource = catalog.get(id)
		if not SHOP.buys_produce(item) or typeof(order[id]) != TYPE_INT:
			return 0
		var count: int = order[id]
		if count <= 0 or count > quantity(id):
			return 0
		total += count * item.sell_price
	return total

func sell(order: Dictionary) -> bool:
	var total := sale_quote(order)
	if total == 0:
		return false
	for id in order:
		_remove_units(id, order[id])
	money += total
	changed.emit()
	return true

func consume(id: String, amount: int = 1) -> bool:
	if not catalog.has(id) or not catalog[id].consumable or amount <= 0 or quantity(id) < amount:
		return false
	_remove_units(id, amount)
	changed.emit()
	return true

func _remove_units(id: String, amount: int) -> void:
	var remaining := quantity(id) - amount
	if remaining > 0:
		_quantities[id] = remaining
	else:
		_quantities.erase(id)
		_bag[bag_index(id)] = ""
		for slot in range(SLOT_COUNT):
			if _slots[slot] == id:
				_slots[slot] = ""
