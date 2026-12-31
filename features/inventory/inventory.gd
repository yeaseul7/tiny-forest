extends RefCounted

const RETIRED_RECIPES := ["recipe_pesticide", "recipe_twig"]
const ShopOrder := preload("res://features/greeting/shop_order.gd")

signal changed
signal quick_slot_selected
signal request_rewards_changed

const CookedFood := preload("res://config/cooked_food.gd")
const ForageItem := preload("res://config/forage_item.gd")
const SHOP = preload("res://config/shop/farm_shop.tres")
const RequestRewards := preload("res://config/request_rewards.gd")
const Seasons := preload("res://config/season_catalog.gd")
const SEASONAL_SEEDS := "seasonal_seeds"
const SEASONAL_SEEDS_TITLE := "제철 씨앗"
const MISSING_MATERIALS := "재료 부족"
const SLOT_COUNT := 10
const LEGACY_SLOT_COUNT := 4
const PREVIOUS_SLOT_COUNT := 6
const BAG_COLUMNS := 6
const INITIAL_BAG_ROWS := 3
const BAG_ROW_LEVELS := [2, 3, 4, 5, 7, 9, 10]
const Bundles := preload("res://config/material_bundles.gd")
const LOG_PILE_ID := "log_pile"
var _bag_level := 1
var _restoring := false
const Progression := preload("res://features/progression/progression.gd")
var progression: Progression
var catalog: Dictionary[String, Resource] = {}
var cultivar_seeds: Dictionary[String, String] = {}
var _crops_by_produce: Dictionary[String, Resource]
const StackStore = preload("res://features/inventory/stack_store.gd")
var store: StackStore
var _waiting_rewards: Dictionary[String, int] = {}
var bargain_roll: Callable = func() -> int: return randi_range(0, 199)
var _paid_request_rewards: Dictionary[String, int] = {}

var selected_slot: int = 0
var money: int = 0
var sale_income := 0
# 제철 씨앗 판매 판정에 쓰는 현재 계절. 비어 있으면 계절 제한을 두지 않는다.
var season_id := ""
var term_index := 0

func _init(settings: Resource) -> void:
	_crops_by_produce = settings.crops_by_produce()
	progression = Progression.new(_crops_by_produce)
	for item in settings.items:
		assert(not item.id.is_empty() and not catalog.has(item.id))
		catalog[item.id] = item
		if item.crop != null:
			var crop = item.crop
			if not crop.parent_crop.is_empty():
				cultivar_seeds[crop.parent_crop] = item.id
			_register_produce(crop.id, crop.display_name, crop.produce_icon, crop.produce_sell_price)
			if not crop.rare_id.is_empty():
				_register_produce(crop.rare_id, crop.rare_display_name, crop.rare_icon if crop.rare_icon != null else crop.rare_art, crop.produce_sell_price * settings.rarity.sell_multiplier, true)
	catalog.merge(progression.life_items)
	Bundles.register(catalog)
	var item_limits := {}
	for id in catalog:
		item_limits[id] = catalog[id].max_stack(settings.stack_limit)
	store = StackStore.new(SLOT_COUNT + BAG_COLUMNS * INITIAL_BAG_ROWS, settings.stack_limit, SLOT_COUNT, item_limits)
	progression.changed.connect(_sync_bag_level)
	for id in settings.initial_quantities:
		var added := add_item(id, settings.initial_quantities[id])
		assert(added)
	for slot in mini(SLOT_COUNT, settings.initial_slots.size()):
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
	produce.is_rare_produce = rare
	catalog[id] = produce

func bag_reward_slots(skill: String, level: int) -> int:
	return BAG_COLUMNS if skill == "foraging" and level in BAG_ROW_LEVELS else 0

func _bag_capacity(level: int) -> int:
	var rows := INITIAL_BAG_ROWS
	for rank: int in BAG_ROW_LEVELS:
		if level >= rank:
			rows += 1
	return BAG_COLUMNS * rows

func _sync_bag_level() -> void:
	var level: int = progression.level("foraging")
	if _restoring:
		_bag_level = level
		return
	if level > _bag_level:
		store.slots.resize(SLOT_COUNT + _bag_capacity(level))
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
		var count := mini(store.count_at(source), store.max_stack(id) - store.count_at(dest))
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

func axe_grade(id: String) -> int:
	var item: Resource = catalog.get(id)
	return item.tilling_tool.axe_grade if item != null and item.tilling_tool != null else 0

func best_axe_grade() -> int:
	var grade := 0
	for stack in store.slots:
		if not stack.is_empty():
			grade = maxi(grade, axe_grade(stack.id))
	return grade

func select_slot(slot: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT:
		return false
	if selected_slot != slot:
		selected_slot = slot
		changed.emit()
	quick_slot_selected.emit()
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

func available(id: String, bag_only := false) -> int:
	var item: Resource = catalog.get(id)
	if item == null:
		return 0
	return store.room(id, SLOT_COUNT if bag_only else 0)

func can_store(id: String, amount: int) -> bool:
	return amount > 0 and amount <= available(id)

func add_item(id: String, amount := 1, harvested_crop := "", harvest_tool := "") -> bool:
	if not harvested_crop.is_empty():
		var crop: Resource = _crops_by_produce.get(id)
		if crop == null or crop.id != harvested_crop:
			return false
	if not can_store(id, amount):
		return false
	store.put(id, amount)
	if not harvested_crop.is_empty():
		progression.record_action("harvest", harvested_crop, id, amount)
		if not harvest_tool.is_empty():
			progression.record_action("harvest_tool", harvested_crop, harvest_tool, amount)
	if id == ShopOrder.WOOD_ID:
		progression.record_action("acquire", id, "", amount)
	changed.emit()
	return true

func put_in_bag(id: String) -> bool:
	if not catalog.has(id) or not store.put(id, 1, SLOT_COUNT):
		return false
	changed.emit()
	return true

func research_parent() -> String:
	var crop: Resource = _crops_by_produce.get(selected_id())
	return String(crop.id) if crop != null and cultivar_seeds.has(crop.id) else ""

func cultivar_known(parent: String) -> bool:
	return progression.history.count("discover_cultivar", parent) > 0

func research_cost(parent: String) -> Dictionary:
	if cultivar_known(parent):
		return {parent: 2}
	var crop: Resource = _crops_by_produce[parent]
	return {parent: 1, String(crop.rare_id): 1}

func harvested_quantity(id: String) -> int:
	return mini(quantity(id), progression.history.harvested_available(id))

func paid_request_amount(id: String) -> int:
	return _paid_request_rewards.get(id, 0)

func remaining_request_amount(id: String, reward: int) -> int:
	if _paid_request_rewards.has(id):
		return 0
	if id == RequestRewards.FEAST_DELIVERY:
		return maxi(0, reward - paid_request_amount(RequestRewards.LEGACY_FEAST_PREPARATION))
	return reward

# 예전 두 영수증을 한 건으로 합친다. 지갑에는 이미 입금된 금액이다.
func _merge_feast_receipts() -> void:
	if _paid_request_rewards.has(RequestRewards.FEAST_DELIVERY) and _paid_request_rewards.has(RequestRewards.LEGACY_FEAST_PREPARATION):
		_paid_request_rewards[RequestRewards.FEAST_DELIVERY] += _paid_request_rewards[RequestRewards.LEGACY_FEAST_PREPARATION]
		_paid_request_rewards.erase(RequestRewards.LEGACY_FEAST_PREPARATION)

func credit_request_rewards(earned: Dictionary[String, int]) -> int:
	var total := 0
	var settled := false
	for id: String in earned:
		if earned[id] > 0 and not _paid_request_rewards.has(id):
			var due := remaining_request_amount(id, earned[id])
			_paid_request_rewards[id] = due
			total += due
			settled = true
	if settled:
		_merge_feast_receipts()
		money += total
		request_rewards_changed.emit()
		changed.emit()
	return total

func harvest_for_delivery(id: String, amount: int, require_full := true, rooted_only := false) -> Dictionary[String, int]:
	var items: Dictionary[String, int] = {}
	var crop: Resource = _crops_by_produce.get(id)
	if amount <= 0 or crop == null:
		return items
	for item: String in [crop.id, crop.rare_id]:
		if item.is_empty():
			break
		var take := mini(amount, harvested_quantity(item))
		if rooted_only:
			take = mini(take, progression.history.rooted(item))
		if take > 0:
			items[item] = take
			amount -= take
		if amount == 0:
			return items
	if require_full:
		items.clear()
	return items

func deliver_harvest(id: String, amount: int, recipient: String, rooted_only := false) -> bool:
	return _deliver_items(harvest_for_delivery(id, amount, true, rooted_only), recipient)

func deliver_material(id: String, amount: int, recipient: String) -> bool:
	if amount <= 0 or not catalog.has(id) or _crops_by_produce.has(id) or quantity(id) < amount:
		return false
	var items: Dictionary[String, int] = {id: amount}
	return _deliver_items(items, recipient)

# 선물은 가방에서 고른 품질 그대로 한 개를 건넨다.
func deliver_selected_harvest(id: String, recipient: String) -> bool:
	if not _crops_by_produce.has(id) or harvested_quantity(id) < 1:
		return false
	var items: Dictionary[String, int] = {id: 1}
	return _deliver_items(items, recipient)

func _deliver_items(items: Dictionary[String, int], recipient: String) -> bool:
	if items.is_empty():
		return false
	for item: String in items:
		store.take(item, items[item])
	progression.record_delivery(items, recipient)
	_finish_change()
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
	if progression.Life.ITEMS.has(id):
		return progression.Life.ITEMS[id].get("skill", "")
	var item: Resource = catalog.get(id)
	if item != null and item.crop != null:
		return "farming"
	var recipe: Resource = progression.recipes.get(id, progression.product_recipes.get(id))
	return recipe.skill if recipe else SHOP.required_skills.get(id, "")

func required_level(id: String) -> int:
	if progression.Life.ITEMS.has(id):
		return progression.Life.ITEMS[id].get("level", 1)
	var item: Resource = catalog.get(id)
	if item != null and item.crop != null:
		return item.crop.planting_level
	var recipe: Resource = progression.recipes.get(id, progression.product_recipes.get(id))
	return recipe.required_level if recipe else SHOP.required_levels.get(id, 1)

# 획득 조건 안내에만 쓴다. 이미 소지한 물건의 사용·판매는 제한하지 않는다.
func unlock_label(id: String) -> String:
	if id.is_empty() or (id == "sprinkler" and progression.sprinkler_access):
		return ""
	var skill := required_skill(id)
	var level := required_level(id)
	if skill.is_empty() or level <= 1:
		return ""
	return "%s Lv.%d" % [tr(progression.skills[skill].title), level]

func unlock_ids(skill: String, at_level: int) -> Array[String]:
	var ids: Array[String] = []
	for id in catalog:
		var recipe: Resource = progression.product_recipes.get(id)
		if recipe != null and not recipe.available:
			# 건축 자격만 해금하며 공임 계산용 제작법은 보상에 넣지 않는다.
			if progression.Life.WOODY_BUILDINGS.has(id) and required_skill(id) == skill and required_level(id) == at_level:
				ids.append(id)
			continue
		var cultivar: bool = catalog[id].crop != null and not catalog[id].crop.parent_crop.is_empty()
		if (SHOP.offers(catalog[id]) or recipe != null or progression.Life.ITEMS.has(id) or cultivar) and required_skill(id) == skill and required_level(id) == at_level:
			ids.append(id)
			if recipe:
				ids.append(recipe.id)
	return ids

func mastery_reward_ids(skill: String, at_level: int) -> Array[String]:
	var rewards: Array[String] = []
	for id in unlock_ids(skill, at_level):
		var item: Resource = catalog.get(id)
		if skill == "farming" and item != null and item.crop != null and item.crop.parent_crop.is_empty() and item.crop.seasons.size() < Seasons.SEASONS.size():
			if SEASONAL_SEEDS not in rewards:
				rewards.append(SEASONAL_SEEDS)
		else:
			rewards.append(id)
	return rewards

func cooking_unlocks(at_level: int) -> Array[Resource]:
	var dishes: Array[Resource] = []
	if at_level > 1:
		for food in catalog.values():
			if food is CookedFood and food.foraging_level == at_level:
				dishes.append(food)
	return dishes

func forage_unlocks(at_level: int, seasonal: bool) -> Array[Resource]:
	var items: Array[Resource] = []
	for item: Resource in catalog.values():
		if item is ForageItem and item.habitat != &"dinner" and item.required_gather_level == at_level and seasonal == (not item.season.is_empty()):
			items.append(item)
	return items

func unlock_names(skill: String, at_level: int) -> PackedStringArray:
	var names := PackedStringArray()
	for id in mastery_reward_ids(skill, at_level):
		if id == SEASONAL_SEEDS:
			names.append(tr(SEASONAL_SEEDS_TITLE))
			continue
		var recipe: Resource = progression.recipes.get(id)
		if recipe and (recipe.initial or progression.Life.ITEMS.has(recipe.product.id)):
			continue
		if not recipe and not SHOP.offers(catalog[id]) and not progression.Life.ITEMS.has(id):
			# 기본 제작법으로만 얻는 품목은 제작법 대신 완성품 이름을 표시한다.
			var product_recipe: Resource = progression.product_recipes.get(id)
			if not product_recipe or not product_recipe.initial:
				continue
		names.append(tr(recipe.product.display_name) + tr(" 제작법") if recipe else tr(catalog[id].display_name))
	return names

func purchase_lock_reason(id: String) -> String:
	if id == "sprinkler" and progression.sprinkler_access:
		return ""
	var conditions := PackedStringArray()
	var recipe: Resource = progression.recipes.get(id)
	if recipe != null and not recipe.learning_hint.is_empty() and not progression.learned.has(id):
		conditions.append(tr(recipe.learning_hint))
	var skill := required_skill(id)
	if not skill.is_empty() and progression.level(skill) < required_level(id):
		conditions.append(tr("%s Lv.%d 필요") % [tr(progression.skills[skill].title), required_level(id)])
	var item: Resource = catalog.get(id)
	if not season_id.is_empty() and item != null and item.crop != null and not item.crop.seasons.is_empty() and not item.crop.seasons.has(season_id):
		conditions.append(tr("%s에만 판매") % Seasons.planting_label(item.crop.seasons))
	return " · ".join(conditions)

func purchase_price(id: String) -> int:
	if progression.recipes.has(id):
		return progression.recipes[id].price
	if progression.Life.WOODY_UPGRADES.has(id):
		return progression.Life.WOODY_UPGRADES[id]
	return progression.Life.WOODY_BUILDINGS.get(id, catalog[id].buy_price)

func purchase_error(id: String, amount: int = 1, at_workshop := false) -> String:
	if at_workshop != progression.Life.workshop_offer(id):
		return tr("구매할 수 없는 품목 또는 수량입니다.")
	var lock_reason := purchase_lock_reason(id)
	if not lock_reason.is_empty():
		return lock_reason
	var product_recipe: Resource = progression.product_recipes.get(id)
	if not at_workshop and product_recipe != null and not product_recipe.available and not progression.learned.has(product_recipe.id):
		return tr("현재 해금되지 않은 품목입니다.")
	if progression.recipes.has(id):
		if not progression.recipes[id].available:
			return tr("현재 구매할 수 없는 제작법입니다.")
		if progression.learned.has(id):
			return tr("이미 습득한 제작법이야.")
		if not at_workshop and not progression.recipes[id].listed_in_shop:
			return tr("현재 구매할 수 없는 제작법입니다.")
		if amount != 1:
			return tr("제작법은 한 번만 살 수 있어.")
		if money < progression.recipes[id].price:
			return tr("잔액 부족")
		return ""
	var item: Resource = catalog.get(id)
	if (not at_workshop and not SHOP.offers(item)) or amount <= 0:
		return tr("구매할 수 없는 품목 또는 수량입니다.")
	if progression.Life.service(id):
		if amount != 1:
			return tr("구매할 수 없는 품목 또는 수량입니다.")
		var materials: Dictionary = progression.product_recipes[id].materials
		for source: String in materials:
			if quantity(source) < materials[source]:
				return tr(MISSING_MATERIALS)
		if not exchange(materials, {id: 1}, true):
			return tr("소지품 공간 부족")
	elif not can_store(id, amount):
		return tr("소지품 공간 부족")
	if money < purchase_price(id) * amount:
		return tr("잔액 부족")
	return ""

func can_purchase(id: String, amount: int = 1, at_workshop := false) -> bool:
	return purchase_error(id, amount, at_workshop).is_empty()

func purchase(id: String, amount: int = 1, at_workshop := false) -> bool:
	if not can_purchase(id, amount, at_workshop):
		return false
	if progression.recipes.has(id):
		money -= progression.recipes[id].price
		progression.learn_recipe(id)
		changed.emit()
		return true
	money -= purchase_price(id) * amount
	if progression.Life.service(id):
		if exchange(progression.product_recipes[id].materials, {id: 1}):
			return true
		money += purchase_price(id)
		return false
	var added := add_item(id, amount)
	if added and catalog[id].crop != null:
		progression.history.record("buy", id, "", amount)
	return added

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

func can_bargain(order: Dictionary) -> bool:
	if order.size() == 1:
		var item: Resource = catalog.get(order.keys().front())
		if item != null and item.kind in [item.Kind.MATERIAL, item.Kind.FOOD]:
			# 벌목 원재료는 기본가로만 판매하고 가공한 목재는 흥정을 허용한다.
			return item.id not in ["wood", "hardwood", "timber"] and sale_quote(order) > 0
	return not bargain_crop(order).is_empty()

## 같은 품종의 직접 수확분만 흥정한다. 일반·희귀 품질을 함께 납품할 수 있다.
func bargain_crop(order: Dictionary) -> String:
	if sale_quote(order) == 0:
		return ""
	var variety := ""
	for id: String in order:
		var crop: Resource = _crops_by_produce.get(id)
		if crop == null or harvested_quantity(id) < order[id]:
			return ""
		if not variety.is_empty() and variety != crop.id:
			return ""
		variety = crop.id
	return variety

static func offer_total(base: int, markup: int, delivery := false) -> int:
	var total := ceili(base * (100 + markup) / 100.0)
	return RequestRewards.round_up(total) if delivery else total

## 올림으로 같은 금액이 되는 구간은 반응과 판정도 같다.
static func effective_markup(base: int, markup: int, delivery := false) -> int:
	var price := offer_total(base, markup, delivery)
	while markup > 0 and offer_total(base, markup - 1, delivery) == price:
		markup -= 1
	return markup

func sell(order: Dictionary) -> bool:
	return settle_shop_sale(order) > 0

func fulfill_shop_order(request: ShopOrder) -> int:
	if not request.active(self):
		return 0
	return settle_shop_sale(request.basket(self), 0, request)

## 200칸 중 성공 칸 수. 보정은 퍼센트포인트 단위로 받아 0.5% 단위까지 유지한다.
static func bargain_threshold(rate: int, adjustment_points := 0) -> int:
	var threshold := mini(190, 200 - 6 * rate)
	if rate > 10:
		threshold = maxi(5, 100 - 5 * (rate - 10))
	elif rate > 5:
		threshold = 170 - 14 * (rate - 5)
	return clampi(threshold + 2 * adjustment_points, 5, 195)

## 같은 제안가를 만드는 최저 인상률을 사용한다. 묶음 기본가에서 한 번만 차감하고 최소 1원을 지급한다.
static func failed_bargain_total(base: int, rate: int) -> int:
	if rate <= 0 or base <= 0:
		return base
	var loss := 2
	if rate > 15:
		loss = 10
	elif rate > 10:
		loss = 5
	elif rate > 5:
		loss = 3
	return maxi(1, base - ceili(base * loss / 100.0))

## 판정과 정산을 한 번에 처리한다. 0은 거래 불가, 첫 납품은 거절되어도 원래 납품액을 보장한다.
func settle_shop_sale(order: Dictionary, markup := 0, request: ShopOrder = null, adjustment_points := 0) -> int:
	if markup < 0 or markup > SHOP.markup_limit():
		return 0
	if request and (not request.active(self) or request.basket(self) != order):
		return 0
	var total := request.price(self, order) if request else sale_quote(order)
	if total <= 0:
		return 0
	if markup > 0:
		if not can_bargain(order):
			return 0
		var rate := effective_markup(total, markup, request != null)
		if bargain_roll.call() < bargain_threshold(rate, 0 if request else adjustment_points):
			total = offer_total(total, rate, request != null)
		elif not request:
			total = failed_bargain_total(total, rate)
	if request:
		_paid_request_rewards[request.RECEIPT] = total
	_settle_sale(order, total)
	if request:
		request_rewards_changed.emit()
	return total

func _settle_sale(order: Dictionary, total: int) -> void:
	for id in order:
		store.take(id, order[id])
	money += total
	sale_income += total
	for id: String in order:
		progression.record_action("sell", id, "", order[id])
	_finish_change()

func discard_from_bag(index: int, id: String, amount: int) -> bool:
	if id.is_empty() or bag_item(index) != id or amount < 1 or amount > store.count_at(SLOT_COUNT + index):
		return false
	store.take_at(SLOT_COUNT + index, amount)
	progression.record_action("discard", id, "", amount)
	_finish_change()
	return true

func eat(id: String, stamina: RefCounted) -> bool:
	var food: Resource = catalog.get(id)
	if food == null or food.stamina_gain <= 0 or stamina.current >= stamina.MAXIMUM:
		return false
	if not consume(id):
		return false
	stamina.restore(stamina.current + food.stamina_gain)
	return true

func consume(id: String, amount: int = 1) -> bool:
	return catalog.has(id) and catalog[id].consumable and remove_item(id, amount)

# 재료 소비 뒤 남을 칸까지 포함해 모든 결과물이 들어갈 때만 한 번에 반영한다.
func exchange(inputs: Dictionary, outputs: Dictionary, preview := false) -> bool:
	var trial := StackStore.new(0, store.limit, SLOT_COUNT, store.item_limits)
	trial.slots = store.slots.duplicate(true)
	for id: String in inputs:
		if inputs[id] <= 0 or quantity(id) < inputs[id]:
			return false
		trial.take(id, inputs[id])
	for id: String in outputs:
		if not catalog.has(id) or outputs[id] <= 0 or not trial.put(id, outputs[id]):
			return false
	if preview:
		return true
	store.slots = trial.slots
	for id: String in inputs:
		progression.record_action("discard", id, "", inputs[id])
	if outputs.has("wood"):
		progression.record_action("acquire", "wood", "", outputs.wood)
	_finish_change()
	return true

# 조리에 맡긴 재료는 폐기 기록을 남기지 않고 한 번에 옮긴다.
func reserve_meal(food: CookedFood, key: String) -> bool:
	if not food.can_prepare(self):
		return false
	for id: String in food.materials():
		progression.history.move_stored_harvest(id, key, 1, true)
		store.take(id, 1)
	_finish_change()
	return true

func remove_item(id: String, amount: int) -> bool:
	if amount <= 0 or quantity(id) < amount:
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

# 가장 작은 재료 스택부터 비워 가방이 가득 찬 경우에도 가능한 교환을 찾는다.
func _converted_bag(input_id: String, needed: int, output_id: String, amount: int) -> StackStore:
	var simulated := StackStore.new(0, store.limit, SLOT_COUNT, store.item_limits)
	simulated.slots = store.slots.duplicate(true)
	var sources: Array[int] = []
	for slot in range(SLOT_COUNT, store.slots.size()):
		if store.item(slot) == input_id:
			sources.append(slot)
	sources.sort_custom(func(a: int, b: int): return store.count_at(a) < store.count_at(b))
	for slot in sources:
		var removed := mini(needed, simulated.count_at(slot))
		simulated.take_at(slot, removed)
		needed -= removed
		if needed == 0:
			break
	if needed > 0 or not simulated.put(output_id, amount, SLOT_COUNT):
		return null
	return simulated

func _bag_conversion(index: int, input_id: String, input_count: int, output_id: String, output_count: int) -> bool:
	if index < 0 or index >= bag_size() or bag_item(index) != input_id:
		return false
	var converted := _converted_bag(input_id, input_count, output_id, output_count)
	if converted == null:
		return false
	store.slots = converted.slots
	_finish_change()
	return true

func pack_wood(index: int) -> bool:
	return apply_bag_conversion(index, "pack_wood")

func unpack_wood(index: int) -> bool:
	return apply_bag_conversion(index, "unpack_wood")

func _conversion_rule(id: String) -> Dictionary:
	var wood := id in ["wood", LOG_PILE_ID]
	var packing := id == "wood" or Bundles.MATERIALS.has(id)
	if not wood and not Bundles.is_bundle(id) and not packing:
		return {}
	if not wood and packing and progression.level("foraging") < Bundles.LEVEL:
		return {}
	# 기존 저장에 있는 묶음은 현재 레벨과 관계없이 풀 수 있다.
	var material := "wood" if wood else id.trim_suffix("_bundle")
	var bundle := LOG_PILE_ID if wood else material + "_bundle"
	var units := 100 if wood else Bundles.UNITS
	var title := tr("%d개 묶기") % units if packing else tr("묶음 해제")
	if wood:
		title = tr("목재 100개 더미 만들기") if packing else tr("통나무 더미 풀기")
	return {
		"action": ("pack_" if packing else "unpack_") + material,
		"title": title, "packing": packing, "wood": wood,
		"required_count": units if packing else 1,
		"output": bundle if packing else material,
		"amount": 1 if packing else units,
	}

func bag_conversion(index: int) -> Dictionary:
	var id := bag_item(index)
	var rule := _conversion_rule(id)
	if rule.is_empty():
		return {}
	rule.count = _bag_total(id)
	rule.enabled = rule.count >= rule.required_count and _converted_bag(id, rule.required_count, rule.output, rule.amount) != null
	return rule

func apply_bag_conversion(index: int, action: String) -> bool:
	var id := bag_item(index)
	var rule := _conversion_rule(id)
	if rule.is_empty() or rule.action != action:
		return false
	return _bag_conversion(index, id, rule.required_count, rule.output, rule.amount)

# 재료를 꺼낸 뒤 비는 스택까지 포함한다. 작은 수량이 실패해도 큰 수량은 들어갈 수 있다.
func max_craft_batches(id: String) -> int:
	if not progression.learned.has(id) or not progression.recipes.has(id):
		return 0
	var recipe: Resource = progression.recipes[id]
	var upper: int = store.slots.size() * store.max_stack(recipe.product.id) / recipe.output_count
	if recipe.product.kind == recipe.product.Kind.TOOL:
		upper = mini(upper, 1)
	if recipe.batch_limit > 0:
		upper = mini(upper, recipe.batch_limit)
	for material: String in recipe.materials:
		upper = mini(upper, quantity(material) / recipe.materials[material])
	for count in range(upper, 0, -1):
		if craft_error(id, count).is_empty():
			return count
	return 0

func craft_error(id: String, batches: int) -> String:
	if batches < 1 or not progression.learned.has(id) or not progression.recipes.has(id):
		return tr("습득한 제작법을 선택하세요.")
	var recipe: Resource = progression.recipes[id]
	var product: Resource = recipe.product
	if product.kind == product.Kind.TOOL and (batches != 1 or recipe.output_count != 1):
		return tr("도구는 한 개씩 제작합니다.")
	if recipe.batch_limit > 0 and batches > recipe.batch_limit:
		return tr("제작 수량 한도")
	var simulated := StackStore.new(0, store.limit, SLOT_COUNT, store.item_limits)
	simulated.slots = store.slots.duplicate(true)
	for material: String in recipe.materials:
		var needed: int = recipe.materials[material] * batches
		if quantity(material) < needed:
			return tr(MISSING_MATERIALS)
		simulated.take(material, needed)
	return "" if simulated.room(product.id) >= batches * recipe.output_count else tr("인벤토리에 빈칸이 필요합니다.")

func craft(id: String, batches: int) -> bool:
	if not craft_error(id, batches).is_empty():
		return false
	var recipe: Resource = progression.recipes[id]
	for material: String in recipe.materials:
		store.take(material, recipe.materials[material] * batches)
	store.put(recipe.product.id, recipe.output_count * batches)
	progression.record_action("craft", recipe.product.id, "", recipe.output_count * batches, recipe.materials, batches)
	if recipe.product.id == "pine_nut":
		progression.record_action("gather", "pine_nut", "pine_cone", recipe.output_count * batches)
	_finish_change()
	return true

# 목적지 검사를 끝낸 후 두 저장소를 함께 갱신하고 마지막에만 UI에 알린다.
func transfer(chest: StackStore, deposit: bool, source: int, amount: int, dest := -1) -> bool:
	chest.item_limits = store.item_limits.duplicate()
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
	if _crops_by_produce.has(id):
		progression.history.move_stored_harvest(id, chest.storage_key, amount, deposit)
	origin.take_at(source, amount)
	if dest >= 0:
		var first := mini(amount, target.max_stack(id) - target.count_at(dest))
		if first > 0:
			target.put_at(dest, id, first)
		amount -= first
	if amount > 0:
		target.put(id, amount)
	_finish_change()
	return true

func deposit_all(chest: StackStore) -> bool:
	chest.item_limits = store.item_limits.duplicate()
	var planned := StackStore.new(0, chest.limit, 0, chest.item_limits)
	planned.slots = chest.slots.duplicate(true)
	for i in range(SLOT_COUNT, store.slots.size()):
		if not store.item(i).is_empty() and not planned.put(store.item(i), store.count_at(i)):
			return false
	for i in range(SLOT_COUNT, store.slots.size()):
		var id := store.item(i)
		if not id.is_empty():
			var count := store.count_at(i)
			if _crops_by_produce.has(id):
				progression.history.move_stored_harvest(id, chest.storage_key, count, true)
			store.take_at(i, count)
			chest.put(id, count)
	_finish_change()
	return true

# 상자별 기록이 없던 저장은 가방의 기존 인정 수량을 먼저 보존한다.
func restore_stored_harvest(chests: Dictionary) -> void:
	var history = progression.history
	for chest in chests.values():
		var store_key: String = chest.store.storage_key
		for slot: Dictionary in chest.store.slots:
			var id: String = slot.get("id", "")
			if not _crops_by_produce.has(id):
				continue
			var surplus: int = history.harvested_available(id) - quantity(id)
			var untracked: int = chest.store.total(id) - history.count("stored_harvest", id, store_key)
			if surplus > 0 and untracked > 0:
				history.move_stored_harvest(id, store_key, mini(surplus, untracked), true)

func snapshot() -> Dictionary:
	return {
		"money": money, "sale_income": sale_income,
		"paid_request_rewards": _paid_request_rewards.duplicate(),
		"quick_slot_count": SLOT_COUNT,
		"selected_slot": selected_slot,
		"slots": store.slots.duplicate(true),
		"waiting_rewards": _waiting_rewards.duplicate(),
		"progression": progression.snapshot(),
	}

static func saved_quick_slot_count(data: Dictionary) -> int:
	var count: Variant = data.get("quick_slot_count", LEGACY_SLOT_COUNT)
	return count if count is int and count in [LEGACY_SLOT_COUNT, PREVIOUS_SLOT_COUNT, SLOT_COUNT] else 0

func validate_snapshot(data: Dictionary) -> bool:
	var quick_count := saved_quick_slot_count(data)
	if not data.get("sale_income", 0) is int or data.get("sale_income", 0) < 0:
		return false
	if typeof(data.get("money")) != TYPE_INT or data.money < 0 or typeof(data.get("selected_slot")) != TYPE_INT or data.selected_slot < 0 or data.selected_slot >= quick_count:
		return false
	var paid: Variant = data.get("paid_request_rewards", {})
	if not paid is Dictionary:
		return false
	for id in paid:
		if not id is String or id.is_empty() or not paid[id] is int or paid[id] <= 0:
			return false
	var progression_data: Variant = data.get("progression")
	if not progression_data is Dictionary or not progression.valid_records(progression_data) or not progression_data.get("recipes") is Array:
		return false
	var saved_recipes: Array = progression_data.recipes
	var recipe_seen := {}
	# 폐지된 농약 제작법과 장작 받침대로 옮긴 나뭇가지 가공 제작법은 옛 저장에서만 허용하고,
	# 복원한 제작법 목록에서는 빠진다.
	for id in saved_recipes:
		if typeof(id) != TYPE_STRING or (id not in RETIRED_RECIPES and not progression.recipes.has(id)) or recipe_seen.has(id):
			return false
		recipe_seen[id] = true
	var foraging_level: int = progression.saved_level(progression_data, "foraging")
	var slots: Variant = data.get("slots")
	var base_capacity := quick_count + BAG_COLUMNS * INITIAL_BAG_ROWS
	var expected_capacity := quick_count + _bag_capacity(foraging_level)
	# 이전 저장 파일은 같은 숙련도에서도 가방 행이 더 적을 수 있다.
	if not slots is Array or slots.size() < base_capacity or slots.size() > expected_capacity or (slots.size() - base_capacity) % BAG_COLUMNS != 0:
		return false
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
		if not catalog.has(id) or typeof(count) != TYPE_INT or count < 1 or count > store.max_stack(id):
			return false
		if i < quick_count:
			if quick_ids.has(id):
				return false
			quick_ids[id] = true
	var waiting: Variant = data.get("waiting_rewards")
	if not waiting is Dictionary:
		return false
	for id in waiting:
		if not catalog.has(String(id)) or typeof(waiting[id]) != TYPE_INT or waiting[id] <= 0:
			return false
	return true

func restore_snapshot(data: Dictionary) -> bool:
	data = data.duplicate(true)
	var quick_count := saved_quick_slot_count(data)
	if data.get("slots") is Array:
		data.slots = store.separated_tools(data.slots, quick_count)
	if not validate_snapshot(data):
		return false
	# 가방 첫 칸 앞에 새 퀵슬롯을 끼워서 가방 안의 순서를 보존한다.
	for index in range(quick_count, SLOT_COUNT):
		data.slots.insert(index, {})
	_restoring = true
	progression.restore(data.progression)
	_restoring = false
	_bag_level = progression.level("foraging")
	store.slots.clear()
	store.slots.resize(SLOT_COUNT + _bag_capacity(_bag_level))
	for i in data.slots.size():
		var entry: Dictionary = data.slots[i]
		store.slots[i] = entry.duplicate(true)
	money = data.money
	sale_income = data.get("sale_income", 0)
	if not data.has("sale_income"):
		for id: String in catalog:
			sale_income += progression.history.count("sell", id) * catalog[id].sell_price
	_paid_request_rewards.assign(data.get("paid_request_rewards", {}))
	_merge_feast_receipts()
	selected_slot = data.selected_slot
	_waiting_rewards.clear()
	for id in data.waiting_rewards:
		_waiting_rewards[String(id)] = data.waiting_rewards[id]
	request_rewards_changed.emit()
	changed.emit()
	return true
