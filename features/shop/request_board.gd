extends RefCounted

# 공고는 날짜와 슬롯으로 구분한다. 정산 전 금액과 진행량은 현재 가방 기준으로 계산한다.
signal changed
signal delivered(host: String, item: String)

const Inventory := preload("res://features/inventory/inventory.gd")
const Grid := preload("res://features/farm/farm_grid.gd")
const Calendar := preload("res://game/game_calendar.gd")
const Rewards := preload("res://config/request_rewards.gd")
const ORDER := preload("res://features/greeting/shop_order.gd")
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
const PLACES := {"sundeok":"회관 평상 또는 할머니 댁", "shop":"농장 상점 카운터", "woody":"우디의 목공소", "headman":"이장님 댁", "eunju":"부부네 집", "seongho":"부부네 집"}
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
			_pool[String(crop.id)] = {"skill":"farming", "source":crop, "amounts":
				[1,2,4,6,8] if crop.planting_level >= 2 else [2,4,6,8,10]}
	for id in ["twig","vine","pebble","shepherds_purse","wild_raspberry","acorn","silvergrass"]:
		var item: Resource = bag.catalog[id]
		_pool[id] = {"skill":"foraging", "source":item, "amounts":
			[2,4,6,8,12] if item.season.is_empty() else [1,2,4,5,6]}
	for id in BASE:
		_pool[id] = {"skill":"craft" if bag.progression.product_recipes.has(id) else "logging", "amounts":BASE[id]}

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
	match spec.skill:
		"farming":
			var crop: Resource = spec.source
			if crop.planting_level > inventory.progression.level("farming") or calendar.season_id not in crop.seasons:
				return false
			if crop.min_harvest_grade > 0:
				for item: Resource in inventory.catalog.values():
					if item.tilling_tool and item.tilling_tool.harvest_grade >= crop.min_harvest_grade and inventory.quantity(item.id) > 0:
						return true
				return false
		"foraging":
			var item: Resource = spec.source
			return item.can_gather(inventory.progression) and (item.season.is_empty() or item.season == calendar.season_id)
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
		if host == "sundeok" and skill == "foraging" and selected not in ["shepherds_purse", "wild_raspberry", "acorn"]:
			continue
		if host == "sundeok" and selected in ["spinach", "shepherds_purse", "wild_raspberry"]:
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
			if spec.skill != "farming" or spec.source.planting_level != 1 or spec.source.seasons.size() != 1 or not _eligible(id):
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
				missing.erase(skill)
				continue
		gaps.append(i)
	if gaps.is_empty():
		return
	day = today
	_rng.seed = hash([grid.world_seed,day,"request_board"])
	var choices := []
	for id: String in _pool:
		if not occupied.has(id) and _eligible(id):
			choices.append(id)
	for i in gaps:
		cards[i] = _draw(choices, missing, previous, used)
	changed.emit()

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
	if skill_of(c) == "farming":
		var basket := inventory.harvest_for_delivery(c.id,c.qty,false)
		for id: String in basket:
			if id != c.id:
				total += (inventory.catalog[id].sell_price-base)*basket[id]
	return Rewards.delivery_price(total)

func ready(c: Dictionary, hosts: Array) -> bool:
	return c.get("until",0) > calendar.elapsed_days and c.who in hosts and available(c) == c.qty

func ready_for(hosts: Array) -> int:
	return cards.find_custom(func(card): return ready(card, hosts))

func deliver(index: int, hosts: Array) -> bool:
	if not unlocked() or index < 0 or index >= cards.size():
		return false
	var c := cards[index]
	if not ready(c,hosts):
		return false
	var reward := price(c)
	var recipient: String = "board_"+c.who
	var until_day: int = c.until
	# 인벤토리 변경 신호가 발생할 때 이미 정산된 상태여야 한다.
	c.erase("until")
	c.paid = reward
	inventory.money += reward
	var ok := inventory.deliver_harvest(c.id,c.qty,recipient) if skill_of(c) == "farming" else inventory.deliver_material(c.id,c.qty,recipient)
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
	for c in data.cards:
		if not c is Dictionary or not c.get("id") is String or not _pool.has(c.id) or seen.has(c.id):
			return false
		seen[c.id] = true
		var spec: Dictionary = _pool[c.id]
		# 옛 벌목·설치 레벨로 받은 수량과 기한은 유지한다. 새 공고는 refresh에서 갱신한다.
		var max_rank: int = spec.amounts.size() if spec.skill in ["craft", "logging"] else _order_level(spec.skill)
		if not c.get("who") in HOSTS[spec.skill] or not c.get("level") is int or c.level < 1 or c.level > max_rank:
			return false
		var low := _order_amount(spec, c.level)
		if not c.get("qty") is int or c.qty < low or c.qty > low + (0 if c.id=="wooden_chest" else 1):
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
