extends RefCounted

signal changed

const ForageItem := preload("res://config/forage_item.gd")
const SHOP = preload("res://config/shop/farm_shop.tres")
const MISSING_MATERIALS := "재료 부족"
const PRODUCT_LIMIT := "보유 한도 도달"
const SLOT_COUNT := 4
const BAG_COLUMNS := 6
const INITIAL_BAG_ROWS := 3
const TWIG_BUNDLE_ID := "twig_bundle_5"
const LOG_PILE_ID := "log_pile"
var _bag_level := 1
var _restoring := false
var progression := preload("res://features/progression/progression.gd").new()
var catalog: Dictionary[String, Resource] = {}
const StackStore = preload("res://features/inventory/stack_store.gd")
var store: StackStore
var _waiting_rewards: Dictionary[String, int] = {}

var selected_slot: int = 0
var money: int = 0

func _init(settings: Resource) -> void:
	for item in settings.items:
		assert(not item.id.is_empty() and not catalog.has(item.id))
		catalog[item.id] = item
		if item.crop != null:
			var crop = item.crop
			_register_produce(crop.id, crop.display_name, crop.produce_icon, crop.produce_sell_price)
			if not crop.rare_id.is_empty():
				_register_produce(crop.rare_id, crop.rare_display_name, crop.rare_icon if crop.rare_icon != null else crop.rare_art, crop.produce_sell_price * settings.rarity.sell_multiplier, true)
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

func _register_produce(id: String, title: String, icon: Texture2D, price: int, rare := false) -> void:
	assert(not catalog.has(id))
	var produce := preload("res://config/item_definition.gd").new()
	produce.id = id
	produce.display_name = title
	produce.icon = icon
	produce.sell_price = price
	produce.kind = produce.Kind.CROP
	produce.max_quantity = 99
	produce.is_rare_produce = rare
	catalog[id] = produce

func bag_reward_slots(skill: String, level: int) -> int:
	return BAG_COLUMNS if skill == "foraging" and level > 1 else 0

func _sync_bag_level() -> void:
	var level: int = progression.level("foraging")
	if _restoring:
		_bag_level = level
		return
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
		store.take_at(slot, amount)
		store.put(displaced, amount, SLOT_COUNT)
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
	store.put(id, amount)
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
			store.put(id, count)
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
		var recipe: Resource = progression.product_recipes.get(id)
		if recipe != null and not recipe.available:
			continue
		if (SHOP.offers(catalog[id]) or (recipe and recipe.auto_learn)) and required_skill(id) == skill and required_level(id) == at_level:
			ids.append(id)
			if recipe:
				ids.append(recipe.id)
	return ids

func forage_unlocks(at_level: int) -> Array[Resource]:
	var items: Array[Resource] = []
	for item: Resource in catalog.values():
		if item is ForageItem and item.required_gather_level == at_level:
			items.append(item)
	return items

func unlock_names(skill: String, at_level: int) -> PackedStringArray:
	var names := PackedStringArray()
	for id in unlock_ids(skill, at_level):
		var recipe: Resource = progression.recipes.get(id)
		if (recipe and recipe.auto_learn) or (not recipe and not SHOP.offers(catalog[id])):
			continue
		names.append(recipe.product.display_name + " 제작법" if recipe else catalog[id].display_name)
	if skill == "farming" and at_level == 2:
		names.append("제철 작물 8종 · 반복 수확")
	elif skill == "logging" and at_level == 2:
		names.append_array(["손도끼 벌목 4초", "통나무 더미"])
	elif skill == "foraging" and at_level == 2:
		names.append("나뭇가지 묶기")
	return names

func purchase_error(id: String, amount: int = 1) -> String:
	var skill := required_skill(id)
	if not skill.is_empty() and progression.level(skill) < required_level(id):
		return "%s Lv.%d 필요" % [progression.skills[skill].title, required_level(id)]
	var product_recipe: Resource = progression.product_recipes.get(id)
	if product_recipe != null and not product_recipe.available and not progression.learned.has(product_recipe.id):
		return "현재 해금되지 않은 품목입니다."
	if progression.recipes.has(id):
		if not progression.recipes[id].available:
			return "현재 구매할 수 없는 제작법입니다."
		if progression.learned.has(id):
			return "이미 습득한 제작법이야."
		if amount != 1:
			return "제작법은 한 번만 살 수 있어."
		if money < progression.recipes[id].price:
			return "잔액 부족"
		return ""
	var item: Resource = catalog.get(id)
	if not SHOP.offers(item) or amount <= 0:
		return "구매할 수 없는 품목 또는 수량입니다."
	if item.kind == item.Kind.TOOL and quantity(id) >= item.max_quantity:
		return "농기구 보유 한도 도달"
	if not can_store(id, amount):
		if item.max_quantity > 0 and quantity(id) + amount > item.max_quantity:
			return "보유 한도 초과"
		return "소지품 공간 부족"
	if money < item.buy_price * amount:
		return "잔액 부족"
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

func _bag_total(id: String) -> int:
	var total := 0
	for index in range(SLOT_COUNT, store.slots.size()):
		if store.item(index) == id:
			total += store.count_at(index)
	return total

func _bag_conversion(index: int, input_id: String, input_count: int, output_id: String, output_count: int, skill: String) -> bool:
	if index < 0 or index >= bag_size() or progression.level(skill) < 2:
		return false
	var source := SLOT_COUNT + index
	if store.item(source) != input_id or _bag_total(input_id) < input_count:
		return false
	var simulated := StackStore.new(0, store.limit, SLOT_COUNT)
	simulated.slots = store.slots.duplicate(true)
	var remaining := input_count
	while remaining > 0:
		var slot := simulated.find(input_id, SLOT_COUNT)
		if slot < 0:
			return false
		var removed := mini(remaining, simulated.count_at(slot))
		simulated.take_at(slot, removed)
		remaining -= removed
	if simulated.room(output_id, SLOT_COUNT) < output_count or not simulated.put(output_id, output_count, SLOT_COUNT):
		return false
	store.slots = simulated.slots
	_finish_change()
	return true

func pack_twigs(bag_index: int) -> bool:
	return _bag_conversion(bag_index, "twig", 5, TWIG_BUNDLE_ID, 1, "foraging")

func unpack_twigs(bag_index: int) -> bool:
	return _bag_conversion(bag_index, TWIG_BUNDLE_ID, 1, "twig", 5, "foraging")

func pack_wood(bag_index: int) -> bool:
	return _bag_conversion(bag_index, "wood", 100, LOG_PILE_ID, 1, "logging")

func unpack_wood(bag_index: int) -> bool:
	return _bag_conversion(bag_index, LOG_PILE_ID, 1, "wood", 100, "logging")

func bag_conversion(index: int) -> Dictionary:
	var id := bag_item(index)
	var count := 0
	var skill := "foraging"
	var input_count := 5
	var output_count := 1
	var action := ""
	var title := ""
	var input_id := ""
	var output_id := ""
	match id:
		"twig":
			action = "pack_twigs"
			title = "나뭇가지 5개 묶기"
			input_id = "twig"
			output_id = TWIG_BUNDLE_ID
		"twig_bundle_5":
			action = "unpack_twigs"
			title = "나뭇가지 묶음 풀기"
			input_id = TWIG_BUNDLE_ID
			output_id = "twig"
			input_count = 1
			output_count = 5
		"wood":
			action = "pack_wood"
			title = "목재 100개 더미 만들기"
			input_id = "wood"
			output_id = LOG_PILE_ID
			input_count = 100
			skill = "logging"
		"log_pile":
			action = "unpack_wood"
			title = "통나무 더미 풀기"
			input_id = LOG_PILE_ID
			output_id = "wood"
			input_count = 1
			output_count = 100
			skill = "logging"
	if action.is_empty():
		return {}
	count = _bag_total(input_id)
	var enabled := progression.level(skill) >= 2 and count >= input_count
	if enabled:
		var simulated := StackStore.new(0, store.limit, SLOT_COUNT)
		simulated.slots = store.slots.duplicate(true)
		var remaining := input_count
		while remaining > 0:
			var slot := simulated.find(input_id, SLOT_COUNT)
			if slot < 0:
				break
			var removed := mini(remaining, simulated.count_at(slot))
			simulated.take_at(slot, removed)
			remaining -= removed
		if remaining > 0 or simulated.room(output_id, SLOT_COUNT) < output_count:
			enabled = false
	return {"action": action, "title": title, "enabled": enabled, "skill": skill, "required_level": 2, "count": count, "required_count": input_count}

func apply_bag_conversion(index: int, action: String) -> bool:
	match action:
		"pack_twigs": return pack_twigs(index)
		"unpack_twigs": return unpack_twigs(index)
		"pack_wood": return pack_wood(index)
		"unpack_wood": return unpack_wood(index)
	return false

# 재료를 꺼낸 뒤 비는 스택까지 포함한다. 작은 수량이 실패해도 큰 수량은 들어갈 수 있다.
func max_craft_batches(id: String) -> int:
	if not progression.learned.has(id) or not progression.recipes.has(id):
		return 0
	var recipe: Resource = progression.recipes[id]
	var upper: int = store.slots.size() * store.limit / recipe.output_count
	if recipe.batch_limit > 0:
		upper = mini(upper, recipe.batch_limit)
	if recipe.product.max_quantity > 0:
		upper = mini(upper, (recipe.product.max_quantity - quantity(recipe.product.id)) / recipe.output_count)
	for material: String in recipe.materials:
		upper = mini(upper, quantity(material) / recipe.materials[material])
	for count in range(upper, 0, -1):
		if craft_error(id, count).is_empty():
			return count
	return 0

func craft_error(id: String, batches: int) -> String:
	if batches < 1 or not progression.learned.has(id) or not progression.recipes.has(id):
		return "습득한 제작법을 선택하세요."
	var recipe: Resource = progression.recipes[id]
	var product: Resource = recipe.product
	if recipe.batch_limit > 0 and batches > recipe.batch_limit:
		return "제작 수량 한도"
	if product.max_quantity > 0 and batches > (product.max_quantity - quantity(product.id)) / recipe.output_count:
		return PRODUCT_LIMIT
	var simulated := StackStore.new(0, store.limit, SLOT_COUNT)
	simulated.slots = store.slots.duplicate(true)
	for material: String in recipe.materials:
		var needed: int = recipe.materials[material] * batches
		if quantity(material) < needed:
			return MISSING_MATERIALS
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
	origin.take_at(source, amount)
	if dest >= 0:
		var first := mini(amount, target.limit - target.count_at(dest))
		if first > 0:
			target.put_at(dest, id, first)
		amount -= first
	if amount > 0:
		target.put(id, amount)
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
			store.take_at(i, count)
			chest.put(id, count)
	_finish_change()
	return true

func snapshot() -> Dictionary:
	return {
		"money": money,
		"selected_slot": selected_slot,
		"slots": store.slots.duplicate(true),
		"waiting_rewards": _waiting_rewards.duplicate(),
		"progression": progression.snapshot(),
	}

func validate_snapshot(data: Dictionary) -> bool:
	if typeof(data.get("money")) != TYPE_INT or data.money < 0 or typeof(data.get("selected_slot")) != TYPE_INT or data.selected_slot < 0 or data.selected_slot >= SLOT_COUNT:
		return false
	var progression_data: Variant = data.get("progression")
	if not progression_data is Dictionary or not progression_data.get("xp") is Dictionary or not progression_data.get("recipes") is Array or typeof(progression_data.get("requested_recipe")) != TYPE_STRING:
		return false
	var saved_xp: Dictionary = progression_data.xp
	var saved_recipes: Array = progression_data.recipes
	for skill_id in saved_xp:
		if not progression.skills.has(String(skill_id)) or typeof(saved_xp[skill_id]) != TYPE_INT or saved_xp[skill_id] < 0:
			return false
	var recipe_seen := {}
	for id in saved_recipes:
		if typeof(id) != TYPE_STRING or not progression.recipes.has(id) or recipe_seen.has(id):
			return false
		recipe_seen[id] = true
	var requested: String = progression_data.requested_recipe
	if not requested.is_empty() and not progression.recipes.has(requested):
		return false
	var foraging_xp: int = int(saved_xp.get("foraging", 0))
	var foraging_level: int = progression.skills.foraging.level_for_xp(foraging_xp)
	var slots: Variant = data.get("slots")
	var base_capacity := SLOT_COUNT + BAG_COLUMNS * INITIAL_BAG_ROWS
	var expected_capacity := base_capacity + BAG_COLUMNS * (foraging_level - 1)
	# 이전 저장 파일은 같은 누적 XP에서도 가방 행이 더 적을 수 있다.
	if not slots is Array or slots.size() < base_capacity or slots.size() > expected_capacity or (slots.size() - base_capacity) % BAG_COLUMNS != 0:
		return false
	var totals := {}
	var quick_ids := {}
	for i in slots.size():
		var entry: Variant = slots[i]
		if not entry is Dictionary:
			return false
		var id := String(entry.get("id", ""))
		var count: Variant = entry.get("count", 0)
		if id.is_empty():
			if int(count) != 0:
				return false
			continue
		if not catalog.has(id) or typeof(count) != TYPE_INT or count < 1 or count > store.limit:
			return false
		if i < SLOT_COUNT:
			if quick_ids.has(id):
				return false
			quick_ids[id] = true
		totals[id] = int(totals.get(id, 0)) + count
	for id in totals:
		var item: Resource = catalog[id]
		if item.max_quantity > 0 and totals[id] > item.max_quantity:
			return false
	var waiting: Variant = data.get("waiting_rewards")
	if not waiting is Dictionary:
		return false
	for id in waiting:
		if not catalog.has(String(id)) or typeof(waiting[id]) != TYPE_INT or waiting[id] <= 0:
			return false
	return true

func restore_snapshot(data: Dictionary) -> bool:
	if not validate_snapshot(data):
		return false
	_restoring = true
	progression.restore(data.progression)
	_restoring = false
	_bag_level = progression.level("foraging")
	store.slots.clear()
	store.slots.resize(SLOT_COUNT + BAG_COLUMNS * (INITIAL_BAG_ROWS + _bag_level - 1))
	for i in data.slots.size():
		var entry: Dictionary = data.slots[i]
		store.slots[i] = entry.duplicate(true)
	money = data.money
	selected_slot = data.selected_slot
	_waiting_rewards.clear()
	for id in data.waiting_rewards:
		_waiting_rewards[String(id)] = data.waiting_rewards[id]
	changed.emit()
	return true
