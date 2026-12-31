extends RefCounted

# 공고는 날짜와 슬롯으로 구분한다. 정산 전 금액과 진행량은 현재 가방 기준으로 계산한다.
signal changed
signal delivered(host: String, item: String)

const ForageItem := preload("res://config/forage_item.gd")
const Inventory := preload("res://features/inventory/inventory.gd")
const Grid := preload("res://features/farm/farm_grid.gd")
const Calendar := preload("res://game/game_calendar.gd")
const Rewards := preload("res://config/request_rewards.gd")
const ORDER := preload("res://features/greeting/shop_order.gd")
const Orders := preload("res://config/shop/resident_orders.gd")
const Cooked := preload("res://config/cooked_food.gd")
const SIZE := 6
const LIMIT := 2
const DAYS := 2
const GROUPS := ["farming", "logging", "foraging", "craft"]
const HOSTS := {
	"farming": ["shop", "eunju", "headman", "seongho", "sundeok"],
	"logging": ["woody", "headman", "seongho", "shop"],
	"foraging": ["eunju", "woody", "headman", "seongho", "sundeok"],
	"craft": ["woody", "seongho", "headman", "eunju"],
}
const NAMES := {"sundeok":"순덕 할머니", "shop":"상점 주인", "woody":"우디", "headman":"이장님", "eunju":"은주", "seongho":"성호"}
const BASE := {
	"wood": [2,4,7,10,14], "split_firewood": [3,6,10,14,18],
	"wooden_fence": [2,3,5,7,9], "wooden_chest": [1,1,2,2,3],
}

var inventory: Inventory
var calendar: Calendar
var grid: Grid
var cards: Array[Dictionary] = []
var day := -1
var tutorial_seen := false
var _pool := {}
var _rng := RandomNumberGenerator.new()

func setup(bag: Inventory, farm: Grid, clock: Calendar) -> void:
	cards.clear()
	day = -1
	tutorial_seen = false
	inventory = bag
	grid = farm
	calendar = clock
	_pool.clear()
	for item: Resource in bag.catalog.values():
		if item.crop != null:
			var crop: Resource = item.crop
			_pool[String(crop.id)] = {"skill":"farming", "source":crop, "bonus":Orders.CROP_BONUS, "amounts":
				[1,2,4,6,8] if crop.planting_level >= 2 else [2,4,6,8,10]}
	for item: Resource in bag.catalog.values():
		if not item is ForageItem or item.habitat == &"dinner":
			continue
		var id: String = item.id
		var seasonal: bool = not item.season.is_empty()
		_pool[id] = {"skill":"foraging", "source":item,
			"bonus":Orders.SEASONAL_BONUS if seasonal else Orders.GATHER_BONUS,
			"amounts":[1,2,4,5,6] if seasonal else [2,4,6,8,12]}
	for id in BASE:
		var crafted := bag.progression.product_recipes.has(id)
		_pool[id] = {"skill":"craft" if crafted else "logging", "amounts":BASE[id],
			"bonus":Orders.STRUCTURE_BONUS if crafted else Orders.LOGGING_BONUS}

	for skill in ["farming", "foraging"]:
		for row in (Orders.FARMING if skill == "farming" else Orders.FORAGING):
			for id: String in row[2]:
				_pool[id] = {"skill":skill, "minimum":row[0], "hosts":row[1], "bonus":row[3]}

func is_special(c: Dictionary) -> bool:
	return _pool[c.id].has("minimum")

func minimum_level(c: Dictionary) -> int:
	return _pool[c.id].minimum

func unlocked() -> bool:
	return inventory.paid_request_amount(ORDER.RECEIPT) > 0

# 벌목·제작 공고 규모는 소지한 최고 도끼로 정한다. 수락한 공고는 그대로 유지한다.
func _order_level(group: String) -> int:
	if group in ["logging", "craft"]:
		return [1, 1, 3, 5][inventory.best_axe_grade()]
	return inventory.progression.level(group)

# 공고에는 실제 숙련도를 기록하고 수량만 마지막으로 정해진 단계에서 유지한다.
func _order_amount(spec: Dictionary, level: int) -> int:
	return spec.amounts[mini(level, spec.amounts.size()) - 1]

func _eligible(id: String) -> bool:
	var spec: Dictionary = _pool[id]
	if spec.has("minimum"):
		var product: Resource = inventory.catalog[id]
		return _order_level(spec.skill) >= spec.minimum and inventory.quantity(id) > 0 \
			and (not product is Cooked or product.unlocked(inventory))
	match spec.skill:
		"farming":
			var crop: Resource = spec.source
			if crop.planting_level > inventory.progression.level("farming") or calendar.season_id not in crop.seasons:
				return false
			if not crop.parent_crop.is_empty() and not inventory.cultivar_known(crop.parent_crop):
				return false
			if crop.min_harvest_grade > 0:
				for item: Resource in inventory.catalog.values():
					if item.tilling_tool and item.tilling_tool.harvest_grade >= crop.min_harvest_grade and inventory.quantity(item.id) > 0:
						return true
				return false
		"foraging":
			var item: Resource = spec.source
			if not item.can_gather(inventory.progression):
				return false
			if not item.season.is_empty():
				var last_term := (calendar.elapsed_days + DAYS - 1) / Calendar.DAYS_PER_TERM
				return item.count_for_term(calendar.term_index) > 0 and item.count_for_term(last_term) > 0
		"logging":
			return id != Grid.SPLIT_PRODUCT or not grid.blocks.is_empty()
		"craft":
			var recipe: Resource = inventory.progression.product_recipes[id]
			return inventory.progression.learned.has(recipe.id)
	return true

func active_count() -> int:
	var count := 0
	for card in cards:
		if card.has("until"):
			count += 1
	return count

func _draw(choices: Array, missing: Array, previous: Dictionary, used: Dictionary) -> Dictionary:
	var best := -INF
	var selected := ""
	for id: String in choices:
		var spec: Dictionary = _pool[id]
		var score := _rng.randf() + (3.0 if spec.skill in missing else 0.0)
		if previous.has(id):
			score -= 0.48
		if spec.skill == "farming" and spec.source.planting_level == inventory.progression.level("farming"):
			score += 0.18
		if spec.skill == "farming" and spec.source.seasons.size() == 1:
			score += 0.22
		if score > best:
			selected = id
			best = score
	choices.erase(selected)
	var skill: String = _pool[selected].skill
	missing.erase(skill)
	var who := ""
	best = -INF
	for host: String in HOSTS[skill]:
		var score := _rng.randf() - 3.0 * int(used.get(host,0))
		if host == "sundeok" and skill == "foraging" and selected not in ["shepherds_purse", "dallae", "mugwort", "wild_raspberry", "acorn"]:
			continue
		if host == "sundeok" and selected in ["spinach", "shepherds_purse", "dallae", "mugwort", "wild_raspberry"]:
			score += 0.25
		if previous.get(selected) == host:
			score -= 1.5
		if score > best:
			who = host
			best = score
	used[who] = used.get(who,0) + 1
	var level := _order_level(skill)
	var qty := _order_amount(_pool[selected], level)
	if selected != "wooden_chest":
		qty += _rng.randi_range(0,1)
	return {"id":selected, "who":who, "level":level, "qty":qty}

# 이미 수락한 건은 이틀간 같은 자리에 둔다. 미수락 공고만 승급·장비 변화를 반영한다.
func refresh() -> void:
	if not unlocked():
		return
	var today := calendar.elapsed_days
	var previous := {}
	var used := {}
	var missing := GROUPS.duplicate()
	var occupied := {}
	var gaps: Array[int] = []
	# 첫 게시판에만 현재 계절의 입문 작물을 상점 주문으로 먼저 배정한다.
	if cards.is_empty():
		for id: String in _pool:
			var spec: Dictionary = _pool[id]
			if spec.has("minimum") or spec.skill != "farming" or spec.source.planting_level != 1 or spec.source.seasons.size() != 1 or not _eligible(id):
				continue
			var level := inventory.progression.level("farming")
			cards.append({"id":id, "who":"shop", "level":level, "qty":_order_amount(spec, level) + 1})
			day = today
			break
	while cards.size() < SIZE:
		cards.append({})
	for i in SIZE:
		var c := cards[i]
		if not c.is_empty():
			previous[c.id] = c.who
			var skill: String = _pool[c.id].skill
			var keep: bool = c.get("until",0) > today or (day == today and c.has("paid"))
			if not c.has("until") and day == today and c.level == _order_level(skill) and _eligible(c.id):
				keep = true
			if keep:
				occupied[c.id] = true
				used[c.who] = used.get(c.who,0)+1
				if not is_special(c):
					missing.erase(skill)
				continue
		gaps.append(i)
	var specials := _offer_specials(gaps, missing, previous, occupied, used, today)
	if gaps.is_empty() and not specials:
		return
	day = today
	_rng.seed = hash([grid.world_seed,day,"request_board"])
	var choices := []
	for id: String in _pool:
		if not _pool[id].has("minimum") and not occupied.has(id) and _eligible(id):
			choices.append(id)
	for i in gaps:
		cards[i] = _draw(choices, missing, previous, used)
	changed.emit()

func _draw_special(skill: String, today: int, previous: Dictionary, used: Dictionary, old_host: String) -> Dictionary:
	var level := _order_level(skill)
	var best := -INF
	var offer := {}
	for id: String in _pool:
		var spec: Dictionary = _pool[id]
		if spec.skill != skill or not spec.has("minimum") or not _eligible(id):
			continue
		for host: String in spec.hosts:
			var load_count: int = used.get(host, 0) - int(host == old_host)
			if load_count >= 2:
				continue
			var score := float(hash([grid.world_seed, today, id, host])) / 4294967296.0
			score += 0.35 * int(spec.minimum == level) - 0.6 * int(previous.has(id)) - load_count
			if score > best:
				best = score
				offer = {"id":id, "who":host, "level":level, "qty":1}
	return offer

# 기본 네 분야를 남기고 빈칸이나 중복 분야의 미수락 공고를 사용한다.
# 특산물은 날짜와 품목·주민 해시로 뽑아 기본 공고의 난수를 소모하지 않는다.
func _offer_specials(gaps: Array[int], missing: Array, previous: Dictionary, occupied: Dictionary, used: Dictionary, today: int) -> bool:
	var counts := {}
	var filled := {}
	for id: String in occupied:
		var spec: Dictionary = _pool[id]
		if spec.has("minimum"):
			filled[spec.skill] = true
		else:
			counts[spec.skill] = counts.get(spec.skill, 0) + 1
	var updated := false
	for skill in ["farming", "foraging"]:
		if filled.has(skill):
			continue
		var slot := -1
		if gaps.size() > missing.size():
			slot = gaps.back()
		else:
			for i in range(SIZE - 1, 0, -1):
				if i in gaps:
					continue
				var card := cards[i]
				if not card.has("paid") and not card.has("until") and not is_special(card) and counts[skill_of(card)] > 1:
					slot = i
					break
		if slot < 0:
			continue
		var replacing := slot not in gaps
		var old_host: String = cards[slot].who if replacing else ""
		var offer := _draw_special(skill, today, previous, used, old_host)
		if offer.is_empty():
			continue
		if replacing:
			used[old_host] -= 1
			counts[skill_of(cards[slot])] -= 1
		else:
			gaps.erase(slot)
		cards[slot] = offer
		used[offer.who] = used.get(offer.who, 0) + 1
		updated = true
	return updated

func accept(index: int) -> bool:
	if index < 0 or index >= cards.size() or day != calendar.elapsed_days or not unlocked() or active_count() >= LIMIT:
		return false
	var c := cards[index]
	if c.has("paid") or c.has("until") or not _eligible(c.id) or c.level != _order_level(_pool[c.id].skill):
		return false
	c.until = day + DAYS
	changed.emit()
	return true

func skill_of(c: Dictionary) -> String:
	return _pool[c.id].skill

func available(c: Dictionary) -> int:
	var id: String = c.id
	if is_special(c):
		return mini(c.qty, inventory.quantity(id))
	var history = inventory.progression.history
	var count := 0
	match skill_of(c):
		"farming":
			for amount: int in inventory.harvest_for_delivery(id,c.qty,false).values():
				count += amount
			return count
		"foraging":
			count = history.gathered_available(id)
		"craft":
			count = history.count("craft",id) - history.count("deliver",id) - history.count("discard",id)
		"logging":
			count = history.count("split","wood") * Grid.SPLIT_YIELD if id == Grid.SPLIT_PRODUCT else history.count("acquire",id)
			count -= history.count("deliver",id) + history.count("sell",id) + history.count("discard",id)
	return clampi(count,0,mini(c.qty,inventory.quantity(id)))

func price(c: Dictionary) -> int:
	if c.has("paid"):
		return c.paid
	var base: int = inventory.catalog[c.id].sell_price
	if skill_of(c) == "craft":
		var recipe: Resource = inventory.progression.product_recipes[c.id]
		var cost := 0
		for material: String in recipe.materials:
			cost += inventory.catalog[material].sell_price * recipe.materials[material]
		base = ceili(cost / float(recipe.output_count))
	var total: int = base * c.qty
	if skill_of(c) == "farming" and not is_special(c):
		var basket := inventory.harvest_for_delivery(c.id,c.qty,false)
		for id: String in basket:
			if id != c.id:
				total += (inventory.catalog[id].sell_price-base)*basket[id]
	# 게시판은 품질별 판매액을 합산한 뒤 공고당 보너스를 한 번만 지급한다.
	return Rewards.round_up(ceili(total * 1.3) + _pool[c.id].bonus)

func can_complete(c: Dictionary) -> bool:
	return c.get("until", 0) > calendar.elapsed_days and not c.has("paid") and available(c) == c.qty

func ready(c: Dictionary, hosts: Array) -> bool:
	return c.who in hosts and can_complete(c)

func ready_for(hosts: Array) -> int:
	return cards.find_custom(func(card): return ready(card, hosts))

func deliver(index: int, hosts: Array) -> bool:
	if index < 0 or index >= cards.size() or cards[index].who not in hosts:
		return false
	return complete(index)

# 게시판과 의뢰인에게 직접 건네는 경우 모두 같은 공고를 한 번만 정산한다.
func complete(index: int) -> bool:
	if not unlocked() or index < 0 or index >= cards.size():
		return false
	var c := cards[index]
	if not can_complete(c):
		return false
	var reward := price(c)
	var recipient: String = "board_"+c.who
	var until_day: int = c.until
	# 인벤토리 변경 신호가 발생할 때 이미 정산된 상태여야 한다.
	c.erase("until")
	c.paid = reward
	inventory.money += reward
	var crop := skill_of(c) == "farming" and not is_special(c)
	var ok := inventory.deliver_harvest(c.id,c.qty,recipient) if crop else inventory.deliver_material(c.id,c.qty,recipient)
	if not ok:
		c.erase("paid")
		c.until = until_day
		inventory.money -= reward
		return false
	delivered.emit(c.who, c.id)
	changed.emit()
	return true

func snapshot() -> Dictionary:
	return {"day":day,"cards":cards.duplicate(true),"tutorial_seen":tutorial_seen}

func restore(data: Variant, today: int) -> bool:
	if not data is Dictionary or not data.get("day") is int or data.day < 0 or data.day > today or not unlocked():
		return false
	if not data.get("cards") is Array or data.cards.size() != SIZE:
		return false
	if not data.get("tutorial_seen", false) is bool:
		return false
	var seen := {}
	var active := 0
	var specialties := {}
	for c in data.cards:
		if not c is Dictionary or not c.get("id") is String or not _pool.has(c.id) or seen.has(c.id):
			return false
		seen[c.id] = true
		var spec: Dictionary = _pool[c.id]
		# 옛 벌목·설치 레벨로 받은 수량과 기한은 유지한다. 새 공고는 refresh에서 갱신한다.
		var max_rank: int = spec.amounts.size() if spec.skill in ["craft", "logging"] else _order_level(spec.skill)
		if not c.get("level") is int or c.level < spec.get("minimum", 1) or c.level > max_rank or not c.get("qty") is int:
			return false
		if is_special(c):
			var product: Resource = inventory.catalog[c.id]
			if product is Cooked and not product.unlocked(inventory):
				return false
			if c.get("who") not in spec.hosts or c.qty != 1 or specialties.has(spec.skill):
				return false
			specialties[spec.skill] = true
		else:
			var low := _order_amount(spec, c.level)
			if c.get("who") not in HOSTS[spec.skill] or c.qty < low or c.qty > low + (0 if c.id == "wooden_chest" else 1):
				return false
		if c.has("until"):
			if c.has("paid") or not c.until is int or c.until <= data.day or c.until > data.day+DAYS:
				return false
			active += 1
		if c.has("paid") and (not c.paid is int or c.paid <= 0):
			return false
	if active > LIMIT:
		return false
	day = data.day
	tutorial_seen = data.get("tutorial_seen", false)
	cards.assign(data.cards.duplicate(true))
	return true
