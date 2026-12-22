extends RefCounted

signal changed
signal xp_gained(skill: String, amount: int)
signal level_up(skill: String, level: int)
signal level_recipe_learned(recipe: Resource)

const Life := preload("res://config/progression/life_catalog.gd")
const RULES := preload("res://config/progression/default.tres")

var sprinkler_access := false
var life_items := Life.products()
var skills: Dictionary[String, Resource] = {}
var recipes: Dictionary[String, Resource] = {}
var product_recipes: Dictionary[String, Resource] = {}
var xp: Dictionary[String, int] = {}
var farming_xp: int:
	get: return xp.farming
var levels: Dictionary[String, int] = {}
var _crops_by_produce: Dictionary[String, Resource]
var history := preload("res://features/progression/action_history.gd").new()
var learned: Dictionary[String, bool] = {}
var unread_levels: Dictionary[String, int] = {}

func _init(crops_by_produce: Dictionary[String, Resource] = preload("res://config/initial_inventory.tres").crops_by_produce()) -> void:
	_crops_by_produce = crops_by_produce
	for skill in RULES.skills:
		skills[skill.id] = skill
		levels[skill.id] = 1
		xp[skill.id] = 0
	for recipe in RULES.recipes + Life.recipes(life_items):
		recipes[recipe.id] = recipe
		product_recipes[recipe.product.id] = recipe
		if recipe.initial:
			learned[recipe.id] = true

func level(id: String) -> int:
	return levels[id]

func learn_recipe(id: String) -> bool:
	if not recipes.has(id) or learned.has(id):
		return false
	var recipe: Resource = recipes[id]
	if recipe.learn_on_level and level(recipe.skill) < recipe.required_level:
		return false
	learned[id] = true
	changed.emit()
	return true

func delivered_crop_quantity(crop_id: String, recipient: String) -> int:
	return history.evaluate({"action": "deliver", "items": [crop_id], "detail": recipient}, _crops_by_produce)

func record_action(action: String, item := "", detail := "", amount := 1, materials := {}, batches := 1) -> void:
	if amount <= 0:
		return
	var credited := amount
	match action:
		"sell", "discard": history.record_removal(action, item, amount)
		"craft": history.record_craft(item, amount, materials, batches)
		"place":
			# 회수한 물건은 실내외 어디에 다시 놓아도 한 번만 인정한다.
			var recovered := history.count("recover", item) - history.count("place", item, "reused")
			var reused := clampi(recovered, 0, amount)
			credited -= reused
			if reused > 0:
				history.record("place", item, "reused", reused)
			if credited > 0:
				history.record("place", item, detail, credited)
		_: history.record(action, item, detail, amount)
	for id: String in skills:
		var skill: Resource = skills[id]
		var points: int = skill.action_xp.get(action, 0)
		var required: String = skill.required_xp_detail.get(action, "")
		if points == 0 or credited == 0 or (not required.is_empty() and required != detail):
			continue
		var gain := mini(points * credited, skill.xp_thresholds[-1] - xp[id])
		if gain > 0:
			xp[id] += gain
			_resolve(true)
			xp_gained.emit(id, gain)

func record_delivery(items: Dictionary[String, int], recipient: String) -> void:
	for id: String in items:
		history.take_rooted(id, items[id])
		history.record("deliver", id, recipient, items[id])

func _resolve(notify: bool) -> void:
	var promotions := {}
	for id: String in skills:
		var skill: Resource = skills[id]
		while level(id) < skill.level_cap and xp[id] >= skill.xp_thresholds[level(id)]:
			levels[id] += 1
			promotions[id] = levels[id]
		if notify and promotions.has(id):
			var first: int = unread_levels.get(id, levels[id])
			unread_levels.erase(id)
			unread_levels[id] = first
	if not notify or not promotions.is_empty():
		for recipe: Resource in recipes.values():
			if recipe.learn_on_level and level(recipe.skill) >= recipe.required_level and not learned.has(recipe.id):
				learned[recipe.id] = true
				if notify and not Life.ITEMS.has(recipe.product.id):
					level_recipe_learned.emit(recipe)
	if notify:
		changed.emit()
		for id: String in promotions:
			level_up.emit(id, promotions[id])

func snapshot() -> Dictionary:
	var recipe_ids := learned.keys()
	recipe_ids.sort()
	var data := {
		"levels": levels.duplicate(),
		"sprinkler_access": sprinkler_access,
		"history": history.records.duplicate(),
		"recipes": recipe_ids,
		"unread_levels": unread_levels.duplicate(),
	}
	# 구버전의 xp 사전과 단위가 달라 farming_xp와 같은 형식으로 구분한다.
	for id in skills:
		data[id + "_xp"] = xp[id]
	return data

# 구버전 경험치로 달성했던 레벨을 보존한다.
const LEGACY_THRESHOLDS := {"farming": [180, 540, 1260], "logging": [120], "foraging": [36, 108]}

func saved_level(data: Dictionary, id: String) -> int:
	if data.has("levels"):
		return clampi(data.levels.get(id, 1), 1, skills[id].level_cap)
	var result := 1
	for minimum: int in LEGACY_THRESHOLDS.get(id, []):
		if data.get("xp", {}).get(id, 0) >= minimum:
			result += 1
	return result

func valid_records(data: Dictionary) -> bool:
	if not data.get("sprinkler_access", false) is bool:
		return false
	for id: String in skills:
		var key := id + "_xp"
		if data.has(key) and (not data[key] is int or data[key] < 0 or data[key] > skills[id].xp_thresholds[-1]):
			return false
	var legacy := not data.has("levels")
	var values: Variant = data.get("xp" if legacy else "levels")
	if not values is Dictionary:
		return false
	for id in values:
		if not skills.has(id) or not values[id] is int or values[id] < (0 if legacy else 1) or (not legacy and values[id] > skills[id].level_cap):
			return false
	var records: Variant = data.get("history", {})
	if not records is Dictionary:
		return false
	for field in ["completed", "unread_missions"]:
		var ids: Variant = data.get(field, [])
		if not ids is Array or not ids.all(func(id): return id is String):
			return false
	for key in records:
		if not key is String or key.count("/") != 2 or not records[key] is int or records[key] <= 0:
			return false
	return true

func restore(data: Dictionary) -> void:
	# 이전 설치 자격은 최초 이관 때만 확인한다. 이후 설치 승급으로는 구매할 수 없다.
	sprinkler_access = data.get("sprinkler_access", data.has("recipes") and saved_level(data, "installation") >= 2)
	var known: Array = data.get("recipes", [])
	history.records.assign(data.get("history", {}))
	for id: String in skills:
		levels[id] = saved_level(data, id)
		var skill: Resource = skills[id]
		var thresholds: PackedInt32Array = skill.xp_thresholds
		var key := id + "_xp"
		var total := 0
		if data.has("levels") and data.has(key):
			total = data[key]
		else:
			for action: String in skill.action_xp:
				var detail: String = skill.required_xp_detail.get(action, "")
				var count := history.count(action, "", detail)
				if action == "place":
					count -= history.count("place", "", "reused") + history.count("place", "", "legacy")
				total += count * skill.action_xp[action]
		xp[id] = clampi(total, thresholds[level(id) - 1], thresholds[-1])
	unread_levels.clear()
	var unread: Variant = data.get("unread_levels", {})
	if unread is Dictionary:
		for id in unread:
			if id is String and skills.has(id) and unread[id] is int and unread[id] >= 2 and unread[id] <= level(id):
				unread_levels[id] = unread[id]
	learned.clear()
	for recipe in recipes.values():
		if recipe.initial or (recipe.id in known and (not recipe.learn_on_level or recipe.id == "recipe_felling_axe")):
			learned[recipe.id] = true
	_resolve(false)
	changed.emit()
