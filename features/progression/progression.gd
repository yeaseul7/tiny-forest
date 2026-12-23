extends RefCounted

signal changed
signal xp_gained(skill: String, amount: int)
signal level_up(skill: String, level: int)
signal level_recipe_learned(recipe: Resource)

const Life := preload("res://config/progression/life_catalog.gd")
const RULES := preload("res://config/progression/default.tres")
const XP_VERSION := 4
const PREVIOUS_LEVEL_TWO := {"farming": 96, "foraging": 30}
const XP_V2 := {
	"farming": [0, 288, 384, 504, 672],
	"foraging": [0, 90, 135, 210, 310],
}
const XP_V3 := {
	"farming": [0, 288, 1128, 4188, 10908],
	"foraging": [0, 90, 255, 540, 1020],
}
const OLD_XP := {2: XP_V2, 3: XP_V3}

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
		if Life.WOODY_RECIPES.has(recipe.id):
			recipe = recipe.duplicate()
			recipe.price = Life.WOODY_RECIPES[recipe.id]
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
	if not recipe.available or (recipe.learn_on_level and level(recipe.skill) < recipe.required_level):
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
	# 우디의 대화와 할 일은 승급 없이도 실제 작업 직후 갱신한다.
	if action in ["chop", "split", "uproot"]:
		changed.emit()
		return
	for id: String in skills:
		var skill: Resource = skills[id]
		var points: int = skill.points_for(action, item, detail)
		if points == 0 or credited == 0:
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
		"xp_version": XP_VERSION,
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
		return clampi(data.levels.get(id, 1), 1, 5 if id == "logging" else skills[id].level_cap)
	var result := 1
	for minimum: int in LEGACY_THRESHOLDS.get(id, []):
		if data.get("xp", {}).get(id, 0) >= minimum:
			result += 1
	return result

func valid_records(data: Dictionary) -> bool:
	var version: Variant = data.get("xp_version", 2)
	if not version is int or (version != XP_VERSION and not OLD_XP.has(version)):
		return false
	if not data.get("sprinkler_access", false) is bool:
		return false
	for id: String in skills:
		var key := id + "_xp"
		var maximum: int = skills[id].xp_thresholds[-1] if version == XP_VERSION else OLD_XP[version][id][-1]
		if data.has(key) and (not data[key] is int or data[key] < 0 or data[key] > maximum):
			return false
	var legacy := not data.has("levels")
	var values: Variant = data.get("xp" if legacy else "levels")
	if not values is Dictionary:
		return false
	for id in values:
		if not id is String or (id not in ["installation", "logging"] and not skills.has(id)):
			return false
		var cap: int = 5 if id in ["installation", "logging"] or version != XP_VERSION else skills[id].level_cap
		if not values[id] is int or values[id] < (0 if legacy else 1) or (not legacy and values[id] > cap):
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

# 레벨만 남은 옛 저장도 당시 획득한 제작법으로 한 번 이관한다.
const OLD_LOGGING_UNLOCKS := {
	"felling_axe": 2, "plank": 2, "chair": 2, "sap_tap": 3, "kiln": 4,
	"log_bench": 4, "master_axe": 5, "beam": 5, "treehouse": 5,
}

# 이전 기준에서 달성한 레벨과 해당 구간의 진행률을 새 점수로 옮긴다.
func _convert_old_xp(id: String, total: int, old: Array, thresholds: PackedInt32Array) -> int:
	var index := level(id) - 1
	while index < old.size() - 1 and total >= old[index + 1]:
		index += 1
	# 이전 최고 레벨에는 다음 단계로 쌓인 점수가 없다.
	if index >= old.size() - 1:
		return thresholds[index]
	var ratio := inverse_lerp(old[index], old[index + 1], max(total, old[index]))
	# 구간이 짧아져도 반올림만으로 승급하지 않는다.
	return mini(roundi(lerpf(thresholds[index], thresholds[index + 1], ratio)), thresholds[index + 1] - 1)

func restore(data: Dictionary) -> void:
	# 이전 설치 자격은 최초 이관 때만 확인한다. 이후 설치 승급으로는 구매할 수 없다.
	var old_installation: int = data.get("levels", {}).get("installation", 1)
	sprinkler_access = data.get("sprinkler_access", data.has("recipes") and old_installation >= 2)
	var known: Array = data.get("recipes", [])
	var old_logging := saved_level(data, "logging")
	var version: int = data.get("xp_version", 2)
	history.records.assign(data.get("history", {}))
	for id: String in skills:
		levels[id] = saved_level(data, id)
		var skill: Resource = skills[id]
		var thresholds: PackedInt32Array = skill.xp_thresholds
		var key := id + "_xp"
		var total := 0
		if data.has("levels") and data.has(key):
			total = data[key]
			# 버전 표기 전 저장은 먼저 Lv.1 구간을 늘린 v2 기준으로 환산한다.
			if not data.has("xp_version") and level(id) >= 2:
				total += XP_V2[id][1] - PREVIOUS_LEVEL_TWO[id]
		else:
			for record: String in history.records:
				var parts := record.split("/")
				# 구버전 기록에는 품목별 가중치를 소급하지 않는다.
				var item := parts[1] if version == XP_VERSION else ""
				total += history.records[record] * skill.points_for(parts[0], item, parts[2])
		if version != XP_VERSION:
			total = _convert_old_xp(id, total, OLD_XP[version][id], thresholds)
		xp[id] = clampi(total, thresholds[level(id) - 1], thresholds[-1])
	unread_levels.clear()
	var unread: Variant = data.get("unread_levels", {})
	if unread is Dictionary:
		for id in unread:
			if id is String and skills.has(id) and unread[id] is int and unread[id] >= 2 and unread[id] <= level(id):
				unread_levels[id] = unread[id]
	learned.clear()
	for recipe in recipes.values():
		var product: String = recipe.product.id
		var inherited: bool = OLD_LOGGING_UNLOCKS.has(product) and old_logging >= OLD_LOGGING_UNLOCKS[product]
		if recipe.initial or inherited or (recipe.id in known and not recipe.learn_on_level):
			learned[recipe.id] = true
	_resolve(false)
	changed.emit()
