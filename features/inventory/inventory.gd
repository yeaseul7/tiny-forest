extends RefCounted

signal changed
signal produce_spoiled(counts: Dictionary[String, int])

const SHOP = preload("res://config/shop/farm_shop.tres")
const SLOT_COUNT := 4
const BAG_COLUMNS := 6
const INITIAL_BAG_ROWS := 3
var _bag_level := 1
var progression := preload("res://features/progression/progression.gd").new()
var catalog: Dictionary[String, Resource] = {}
var _quantities: Dictionary[String, int] = {}
# 보유 한도에 걸린 보상은 해당 품목을 사용할 때 가방 수량으로 옮긴다.
var _waiting_rewards: Dictionary[String, int] = {}
var _slots: Array[String] = ["", "", "", ""]
# 가방 칸에는 아이템 ID만 보관하고 수량은 _quantities에서 공유한다.
var _bag: Array[String] = []
# 수확물 한 개당 만료 시각 한 개를 입고순으로 기록한다. 슬롯 이동은 이를 건드리지 않는다.
var _expires_at: Dictionary[String, Array] = {}
var _storage_clock := 0.0
var selected_slot: int = 0
var money: int = 0

func _init(settings: Resource) -> void:
	for item in settings.items:
		assert(not item.id.is_empty() and not catalog.has(item.id))
		catalog[item.id] = item
		if item.crop != null:
			var crop = item.crop
			_register_produce(crop.id, crop.display_name, crop.produce_icon, crop.produce_sell_price, crop.shelf_life_seconds)
			if not crop.rare_id.is_empty():
				_register_produce(crop.rare_id, crop.rare_display_name, crop.rare_art, crop.produce_sell_price * settings.rarity.sell_multiplier, crop.shelf_life_seconds, true)
	for id in settings.initial_quantities:
		var count: int = settings.initial_quantities[id]
		assert(catalog.has(id) and count > 0 and count <= catalog[id].max_quantity)
		_quantities[id] = count
		_date_units(id, count)
	_bag.resize(BAG_COLUMNS * INITIAL_BAG_ROWS)
	progression.changed.connect(_sync_bag_level)
	assert(settings.initial_slots.size() == SLOT_COUNT)
	for slot in range(SLOT_COUNT):
		var assigned := assign_slot(slot, settings.initial_slots[slot])
		assert(assigned)
	for id in catalog:
		if quantity(id) > 0 and not _slots.has(id):
			_place_in_bag(id)
	assert(settings.initial_selected_slot >= 0 and settings.initial_selected_slot < SLOT_COUNT)
	selected_slot = settings.initial_selected_slot
	money = settings.initial_money

func _register_produce(id: String, title: String, icon: Texture2D, price: int, shelf_life: int, rare := false) -> void:
	assert(not catalog.has(id))
	var produce := preload("res://config/item_definition.gd").new()
	produce.id = id
	produce.display_name = title
	produce.icon = icon
	produce.sell_price = price
	produce.kind = produce.Kind.CROP
	produce.max_quantity = 99
	produce.is_rare_produce = rare
	produce.shelf_life_seconds = shelf_life
	catalog[id] = produce

func _date_units(id: String, count: int) -> void:
	var life: int = catalog[id].shelf_life_seconds
	if life <= 0:
		return
	if not _expires_at.has(id):
		_expires_at[id] = []
	var deadlines := _expires_at[id]
	for i in count:
		deadlines.append(_storage_clock + life)

func remaining_fresh_seconds(id: String) -> int:
	if not _expires_at.has(id):
		return 0
	return maxi(0, ceili(float(_expires_at[id][0]) - _storage_clock))

func advance_storage(delta: float) -> void:
	if delta <= 0 or _expires_at.is_empty():
		return
	_storage_clock += delta
	var expired: Dictionary[String, int] = {}
	for id in _expires_at:
		var deadlines := _expires_at[id]
		if deadlines[0] > _storage_clock:
			continue
		var count := 0
		while count < deadlines.size() and deadlines[count] <= _storage_clock:
			count += 1
		expired[id] = count
	if expired.is_empty():
		return
	for id in expired:
		_remove_units(id, expired[id])
	changed.emit()
	produce_spoiled.emit(expired)

func bag_reward_slots(skill: String, level: int) -> int:
	return BAG_COLUMNS if skill == "foraging" and level > 1 else 0

func _sync_bag_level() -> void:
	var level: int = progression.level("foraging")
	if level > _bag_level:
		_bag.resize(_bag.size() + (level - _bag_level) * bag_reward_slots("foraging", level))
		_bag_level = level
		changed.emit()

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
		_bag.resize(index + BAG_COLUMNS)
	_bag[index] = id

func move_to_bag(id: String, target: int, from_quick: int = -1) -> bool:
	if id.is_empty() or target < 0 or target >= bag_size():
		return false
	if from_quick != -1:
		if slot_item(from_quick) != id:
			return false
		_slots[from_quick] = _bag[target]
	else:
		var source := bag_index(id)
		if source < 0:
			return false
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

func first_empty_slot() -> int:
	return _slots.find("")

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
	_equip_stack(slot, id)
	changed.emit()
	return true

func _equip_stack(slot: int, id: String) -> void:
	var displaced := _slots[slot]
	var source := -1
	if not id.is_empty():
		source = bag_index(id)
		var previous := _slots.find(id)
		if previous >= 0:
			_slots[previous] = ""
	if source >= 0:
		_bag[source] = displaced
	elif not displaced.is_empty():
		_place_in_bag(displaced)
	_slots[slot] = id

func can_store(id: String, amount: int) -> bool:
	var item: Resource = catalog.get(id)
	return item != null and amount > 0 and amount <= item.max_quantity - quantity(id) and (quantity(id) > 0 or _bag.has(""))

func add_item(id: String, amount: int = 1) -> bool:
	if not catalog.has(id) or amount <= 0 or amount > catalog[id].max_quantity - quantity(id):
		return false
	if quantity(id) == 0:
		_place_in_bag(id)
	_quantities[id] = quantity(id) + amount
	_date_units(id, amount)
	changed.emit()
	return true

func grant_reward(id: String, amount: int) -> int:
	assert(catalog.has(id) and amount > 0)
	var now := mini(amount, catalog[id].max_quantity - quantity(id))
	var waiting := amount - now
	if waiting > 0:
		_waiting_rewards[id] = _waiting_rewards.get(id, 0) + waiting
	if now > 0:
		add_item(id, now)
	return waiting

func required_skill(id: String) -> String:
	var recipe: Resource = progression.recipes.get(id, progression.product_recipes.get(id))
	return recipe.skill if recipe else SHOP.required_skills.get(id, "")

func required_level(id: String) -> int:
	var recipe: Resource = progression.recipes.get(id, progression.product_recipes.get(id))
	return recipe.required_level if recipe else SHOP.required_levels.get(id, 1)

func unlock_ids(skill: String, at_level: int) -> Array[String]:
	var ids: Array[String] = []
	for id in catalog:
		if SHOP.offers(catalog[id]) and required_skill(id) == skill and required_level(id) == at_level:
			ids.append(id)
			if progression.product_recipes.has(id):
				ids.append(progression.product_recipes[id].id)
	return ids

func unlock_names(skill: String, at_level: int) -> PackedStringArray:
	var names := PackedStringArray()
	for id in unlock_ids(skill, at_level):
		var recipe: Resource = progression.recipes.get(id)
		names.append(recipe.product.display_name + " 제작법" if recipe else catalog[id].display_name)
	return names

func purchase_error(id: String, amount: int = 1) -> String:
	var skill := required_skill(id)
	if not skill.is_empty() and progression.level(skill) < required_level(id):
		return "%s Lv.%d 필요" % [progression.skills[skill].title, required_level(id)]
	if progression.recipes.has(id):
		if progression.learned.has(id):
			return "이미 습득한 제작법이야."
		if amount != 1:
			return "제작법은 한 번만 살 수 있어."
		if money < progression.recipes[id].price:
			return "돈이 조금 부족한 것 같은데?"
		return ""
	var item: Resource = catalog.get(id)
	if not SHOP.offers(item) or amount <= 0:
		return "구매할 수 없는 품목 또는 수량입니다."
	if item.kind == item.Kind.TOOL and quantity(id) >= item.max_quantity:
		return "이미 가지고 있는 농기구야."
	if not can_store(id, amount):
		return "인벤토리에 담을 공간이 부족해."
	if money < item.buy_price * amount:
		return "돈이 조금 부족한 것 같은데?"
	return ""

func can_purchase(id: String, amount: int = 1) -> bool:
	return purchase_error(id, amount).is_empty()

func purchase(id: String, amount: int = 1) -> bool:
	if not can_purchase(id, amount):
		return false
	if progression.recipes.has(id):
		money -= progression.recipes[id].price
		progression.learned[id] = true
		progression.changed.emit()
		changed.emit()
		return true
	money -= catalog[id].buy_price * amount
	return add_item(id, amount)

func sale_quote(order: Dictionary) -> int:
	var total := 0
	for id in order:
		var item: Resource = catalog.get(id)
		if not SHOP.accepts_sale(item) or typeof(order[id]) != TYPE_INT:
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
	if _expires_at.has(id):
		var deadlines := _expires_at[id]
		if deadlines.size() == amount:
			_expires_at.erase(id)
		else:
			_expires_at[id] = deadlines.slice(amount)
	var remaining := quantity(id) - amount
	var waiting: int = _waiting_rewards.get(id, 0)
	if waiting > 0:
		var received := mini(waiting, catalog[id].max_quantity - remaining)
		remaining += received
		_date_units(id, received)
		if waiting == received:
			_waiting_rewards.erase(id)
		else:
			_waiting_rewards[id] = waiting - received
	if remaining > 0:
		_quantities[id] = remaining
	else:
		_quantities.erase(id)
		var bag_slot := bag_index(id)
		if bag_slot >= 0:
			_bag[bag_slot] = ""
		for slot in range(SLOT_COUNT):
			if _slots[slot] == id:
				_slots[slot] = ""

func craft_error(id: String, batches: int) -> String:
	if batches < 1 or not progression.learned.has(id) or not progression.recipes.has(id):
		return "습득한 제작법을 선택하세요."
	var recipe: Resource = progression.recipes[id]
	var product: Resource = recipe.product
	if batches > (product.max_quantity - quantity(product.id)) / recipe.output_count:
		return "%s 보유 %d/%d개" % [product.display_name, quantity(product.id), product.max_quantity]
	var space := quantity(product.id) > 0 or _bag.has("")
	for material: String in recipe.materials:
		var needed: int = recipe.materials[material] * batches
		if quantity(material) < needed:
			return "%s %d개 부족" % [catalog[material].display_name, needed - quantity(material)]
		if quantity(material) == needed and bag_index(material) >= 0 and not _waiting_rewards.has(material):
			space = true
	return "" if space else "인벤토리에 빈칸이 필요합니다."

func craft(id: String, batches: int) -> bool:
	if not craft_error(id, batches).is_empty():
		return false
	var recipe: Resource = progression.recipes[id]
	for material: String in recipe.materials:
		_remove_units(material, recipe.materials[material] * batches)
	var crafted := add_item(recipe.product.id, recipe.output_count * batches)
	if crafted and progression.requested_recipe_id == id:
		progression.clear_request()
	return crafted
