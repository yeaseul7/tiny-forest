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
const StackStore = preload("res://features/inventory/stack_store.gd")
var store: StackStore
var _waiting_rewards: Dictionary[String, int] = {}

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
	store = StackStore.new(SLOT_COUNT + BAG_COLUMNS * INITIAL_BAG_ROWS, settings.stack_limit, SLOT_COUNT)
	progression.changed.connect(_sync_bag_level)
	for id in settings.initial_quantities:
		var added := add_item(id, settings.initial_quantities[id])
		assert(added)
	for slot in SLOT_COUNT:
		var assigned := assign_slot(slot, settings.initial_slots[slot])
		assert(assigned)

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

func _dates(id: String, count: int) -> Array:
	var dates := []
	if catalog[id].shelf_life_seconds > 0:
		dates.resize(count)
		dates.fill(_storage_clock + catalog[id].shelf_life_seconds)
	return dates

func remaining_fresh_seconds(id: String, source: StackStore = null, index := -1) -> int:
	if source == null:
		source = store
	if index < 0:
		index = source.oldest(id)
	if index < 0 or source.item(index) != id or source.slots[index].dates.is_empty():
		return 0
	return maxi(0, ceili(source.slots[index].dates[0] - _storage_clock))

func advance_storage(delta: float, chests: Dictionary = {}) -> void:
	if delta <= 0:
		return
	_storage_clock += delta
	var expired := store.expire(_storage_clock)
	for chest in chests.values():
		var losses: Dictionary = chest.store.expire(_storage_clock)
		for id: String in losses:
			expired[id] = expired.get(id, 0) + losses[id]
	if not expired.is_empty():
		_finish_change()
		produce_spoiled.emit(expired)

func bag_reward_slots(skill: String, level: int) -> int:
	return BAG_COLUMNS if skill == "foraging" and level > 1 else 0

func _sync_bag_level() -> void:
	var level: int = progression.level("foraging")
	if level > _bag_level:
		store.slots.resize(store.slots.size() + (level - _bag_level) * bag_reward_slots("foraging", level))
		_bag_level = level
		_finish_change()

func bag_size() -> int:
	return store.slots.size() - SLOT_COUNT

func bag_item(index: int) -> String:
	return store.item(SLOT_COUNT + index) if index >= 0 else ""

func bag_index(id: String) -> int:
	var index := store.find(id, SLOT_COUNT)
	return index - SLOT_COUNT if index >= 0 else -1

func move_to_bag(id: String, target: int, from_quick := -1, from_bag := -1) -> bool:
	if id.is_empty() or target < 0 or target >= bag_size():
		return false
	var source := from_quick
	if source < 0:
		source = SLOT_COUNT + (from_bag if from_bag >= 0 else bag_index(id))
	if store.item(source) != id or (from_quick < 0 and source < SLOT_COUNT):
		return false
	var dest := target + SLOT_COUNT
	if store.item(dest) == id and source != dest:
		if from_quick >= 0:
			return assign_slot(from_quick, "")
		var count := mini(store.count_at(source), store.limit - store.count_at(dest))
		if not store.move_inside(source, dest, count):
			return false
		_finish_change()
		return true
	if source < SLOT_COUNT and not store.item(dest).is_empty() and quick_index(store.item(dest)) >= 0:
		return false
	_swap(source, dest)
	return true

func _swap(source: int, dest: int) -> void:
	var displaced := store.slots[dest]
	store.slots[dest] = store.slots[source]
	store.slots[source] = displaced
	_finish_change()

func swap_quick_slots(source: int, target: int) -> bool:
	if slot_item(source).is_empty() or target < 0 or target >= SLOT_COUNT:
		return false
	_swap(source, target)
	return true

func quantity(id: String) -> int:
	return store.total(id)

func slot_item(slot: int) -> String:
	return store.item(slot) if slot >= 0 and slot < SLOT_COUNT else ""

func quick_index(id: String) -> int:
	return store.find(id, 0, SLOT_COUNT)

func first_empty_slot() -> int:
	return quick_index("")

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

func assign_slot(slot: int, id: String, bag_source := -1) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	var displaced := slot_item(slot)
	if displaced == id:
		return true
	if id.is_empty():
		var amount := store.count_at(slot)
		if store.room(displaced, SLOT_COUNT) < amount:
			return false
		var dates := store.take_at(slot, amount)
		store.put(displaced, amount, dates, SLOT_COUNT)
		_finish_change()
		return true
	var previous := quick_index(id)
	if previous >= 0:
		# 같은 품목을 다시 등록하면 기존 등록 위치를 비운다.
		if not displaced.is_empty() and not assign_slot(slot, ""):
			return false
		_swap(previous, slot)
		return true
	var source := SLOT_COUNT + (bag_source if bag_source >= 0 else bag_index(id))
	if source < SLOT_COUNT or store.item(source) != id:
		return false
	_swap(source, slot)
	return true

func available(id: String) -> int:
	var item: Resource = catalog.get(id)
	if item == null:
		return 0
	var space := store.room(id)
	return mini(space, item.max_quantity - quantity(id)) if item.max_quantity > 0 else space

func can_store(id: String, amount: int) -> bool:
	return amount > 0 and amount <= available(id)

func add_item(id: String, amount := 1) -> bool:
	if not can_store(id, amount):
		return false
	store.put(id, amount, _dates(id, amount))
	changed.emit()
	return true

func grant_reward(id: String, amount: int) -> int:
	assert(catalog.has(id) and amount > 0)
	var now := mini(amount, available(id))
	var waiting := amount - now
	if waiting > 0:
		_waiting_rewards[id] = _waiting_rewards.get(id, 0) + waiting
	if now > 0:
		add_item(id, now)
	return waiting

func _finish_change() -> void:
	for id: String in _waiting_rewards.keys():
		var count := mini(_waiting_rewards[id], available(id))
		if count > 0:
			store.put(id, count, _dates(id, count))
			_waiting_rewards[id] -= count
			if _waiting_rewards[id] == 0:
				_waiting_rewards.erase(id)
	changed.emit()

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
		store.take(id, order[id])
	money += total
	_finish_change()
	return true

func consume(id: String, amount: int = 1) -> bool:
	if not catalog.has(id) or not catalog[id].consumable or amount <= 0 or quantity(id) < amount:
		return false
	store.take(id, amount)
	_finish_change()
	return true

func craft_error(id: String, batches: int) -> String:
	if batches < 1 or not progression.learned.has(id) or not progression.recipes.has(id):
		return "습득한 제작법을 선택하세요."
	var recipe: Resource = progression.recipes[id]
	var product: Resource = recipe.product
	if product.max_quantity > 0 and batches > (product.max_quantity - quantity(product.id)) / recipe.output_count:
		return "%s 보유 %d/%d개" % [product.display_name, quantity(product.id), product.max_quantity]
	var simulated := StackStore.new(0, store.limit, SLOT_COUNT)
	simulated.slots = store.slots.duplicate(true)
	for material: String in recipe.materials:
		var needed: int = recipe.materials[material] * batches
		if quantity(material) < needed:
			return "%s %d개 부족" % [catalog[material].display_name, needed - quantity(material)]
		simulated.take(material, needed)
	return "" if simulated.room(product.id) >= batches * recipe.output_count else "인벤토리에 빈칸이 필요합니다."

func craft(id: String, batches: int) -> bool:
	if not craft_error(id, batches).is_empty():
		return false
	var recipe: Resource = progression.recipes[id]
	for material: String in recipe.materials:
		store.take(material, recipe.materials[material] * batches)
	store.put(recipe.product.id, recipe.output_count * batches)
	if progression.requested_recipe_id == id:
		progression.clear_request()
	_finish_change()
	return true

# 목적지 검사를 끝낸 후 두 저장소를 함께 갱신하고 마지막에만 UI에 알린다.
func transfer(chest: StackStore, deposit: bool, source: int, amount: int, dest := -1) -> bool:
	var origin := store if deposit else chest
	var target := chest if deposit else store
	var id := origin.item(source)
	if id.is_empty() or amount <= 0 or amount > origin.count_at(source):
		return false
	if target.room(id) < amount or (not deposit and available(id) < amount):
		return false
	if dest != -1:
		if dest < target.reserved or dest >= target.slots.size() or (target.item(dest) != id and not target.item(dest).is_empty()):
			return false
	var dates := origin.take_for_transfer(source, amount)
	if dest >= 0:
		var first := mini(amount, target.limit - target.count_at(dest))
		if first > 0:
			target.put_at(dest, id, first, dates.slice(0, first))
		amount -= first
		dates = dates.slice(first)
	if amount > 0:
		target.put(id, amount, dates)
	_finish_change()
	return true

func deposit_all(chest: StackStore) -> bool:
	var planned := StackStore.new(0, chest.limit)
	planned.slots = chest.slots.duplicate(true)
	for i in range(SLOT_COUNT, store.slots.size()):
		if not store.item(i).is_empty() and not planned.put(store.item(i), store.count_at(i)):
			return false
	for i in range(SLOT_COUNT, store.slots.size()):
		var id := store.item(i)
		if not id.is_empty():
			var count := store.count_at(i)
			chest.put(id, count, store.take_for_transfer(i, count))
	_finish_change()
	return true
