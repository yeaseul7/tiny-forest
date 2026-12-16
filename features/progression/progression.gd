extends RefCounted

signal changed
signal level_up(skill: String, level: int)

const RULES := preload("res://config/progression/default.tres")
const LEGACY_MISSIONS := {
	"farming_deliver_lettuce": "farming_harvest_spinach",
	"shop_hoe_lesson": "farming_harvest_with_hoe",
	"shop_wood_order": "logging_collect_wood",
	"farming_deliver_scallion": "farming_harvest_scallion",
}

var skills: Dictionary[String, Resource] = {}
var recipes: Dictionary[String, Resource] = {}
var product_recipes: Dictionary[String, Resource] = {}
var levels: Dictionary[String, int] = {}
var _crops_by_produce: Dictionary[String, Resource]
var history := preload("res://features/progression/action_history.gd").new()
var completed: Dictionary[String, bool] = {}
var unread_missions: Dictionary[String, bool] = {}
var learned: Dictionary[String, bool] = {}
var unread_levels: Dictionary[String, int] = {}

func _init(crops_by_produce: Dictionary[String, Resource] = preload("res://config/initial_inventory.tres").crops_by_produce()) -> void:
	_crops_by_produce = crops_by_produce
	for skill in RULES.skills:
		skills[skill.id] = skill
		levels[skill.id] = 1
	for recipe in RULES.recipes:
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
	var goal := recipe_goal(recipe)
	if not goal.is_empty():
		unread_missions[goal] = true
	changed.emit()
	return true

func active_missions(id: String) -> Array:
	if level(id) >= skills[id].level_cap:
		return []
	return skills[id].missions.get(level(id) + 1, [])

func recipe_goal(recipe: Resource) -> String:
	if learned.has(recipe.id):
		for mission: Dictionary in active_missions(recipe.skill):
			if mission.get("required_recipe", "") == recipe.id and not completed.has(mission.id):
				return mission.id
	return ""

func unread_goal_skill() -> String:
	for id in skills:
		for mission: Dictionary in active_missions(id):
			if unread_missions.has(mission.id) and not completed.has(mission.id):
				return id
	return ""

func _locked(mission: Dictionary) -> bool:
	return mission.has("required_recipe") and not learned.has(mission.required_recipe)

func goal_timeline(id: String) -> Dictionary[int, Array]:
	var groups: Dictionary[int, Array] = {}
	for target in range(2, level(id) + 2):
		for mission: Dictionary in skills[id].missions.get(target, []):
			if target <= level(id) and not completed.has(mission.id):
				continue
			var entry := mission.duplicate()
			entry.complete = completed.has(mission.id)
			entry.locked = not entry.complete and _locked(mission)
			entry.value = mission.get("goal", 1) if entry.complete else progress_for(mission)
			if not groups.has(target - 1):
				groups[target - 1] = []
			groups[target - 1].append(entry)
	return groups

func progress_for(mission: Dictionary) -> int:
	var goal: int = mission.get("goal", 1)
	if completed.has(mission.id):
		return goal
	if _locked(mission):
		return 0
	return mini(history.evaluate(mission, _crops_by_produce), goal) if mission.has("action") else 0

func delivered_crop_quantity(crop_id: String, recipient: String) -> int:
	return history.evaluate({"action": "deliver", "items": [crop_id], "detail": recipient}, _crops_by_produce)

func completed_count(id: String) -> int:
	var result := 0
	for mission: Dictionary in active_missions(id):
		if completed.has(mission.id):
			result += 1
	return result

func record_action(action: String, item := "", detail := "", amount := 1, materials := {}, batches := 1) -> void:
	if amount <= 0:
		return
	var before := _progress_values()
	match action:
		"sell", "discard": history.record_removal(action, item, amount)
		"craft": history.record_craft(item, amount, materials, batches)
		_: history.record(action, item, detail, amount)
	_resolve(before, true)

func record_delivery(items: Dictionary[String, int], recipient: String) -> void:
	var before := _progress_values()
	for id: String in items:
		history.take_rooted(id, items[id])
		history.record("deliver", id, recipient, items[id])
	_resolve(before, true)

func _progress_values() -> Dictionary:
	var values := {}
	for id in skills:
		for mission: Dictionary in active_missions(id):
			values[mission.id] = progress_for(mission)
	return values

func _resolve(before: Dictionary, notify: bool) -> void:
	var promotions := {}
	var dirty := false
	for id in skills:
		var missions := active_missions(id)
		while not missions.is_empty():
			var complete := true
			for mission: Dictionary in missions:
				var value := progress_for(mission)
				var done: bool = value == mission.get("goal", 1)
				if done:
					completed[mission.id] = true
				if value != before.get(mission.id, 0):
					dirty = true
					if done and notify:
						unread_missions[mission.id] = true
				complete = complete and done
			if not complete:
				break
			levels[id] += 1
			promotions[id] = levels[id]
			if notify:
				var first: int = unread_levels.get(id, levels[id])
				unread_levels.erase(id)
				unread_levels[id] = first
			missions = active_missions(id)
	if not notify or not promotions.is_empty():
		for recipe: Resource in recipes.values():
			if recipe.learn_on_level and level(recipe.skill) >= recipe.required_level:
				learned[recipe.id] = true
	if notify and (dirty or not promotions.is_empty()):
		changed.emit()
		for id: String in promotions:
			level_up.emit(id, promotions[id])

func snapshot() -> Dictionary:
	var recipe_ids := learned.keys()
	recipe_ids.sort()
	return {
		"levels": levels.duplicate(),
		"history": history.records.duplicate(),
		"completed": completed.keys(),
		"unread_missions": unread_missions.keys(),
		"recipes": recipe_ids,
		"unread_levels": unread_levels.duplicate(),
	}

# 구버전 파일의 누적값을 읽는 일회성 변환. 이후에는 레벨만 저장한다.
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
	var known: Array = data.get("recipes", [])
	history.records.assign(data.get("history", {}))
	var mission_ids := {}
	for skill: Resource in skills.values():
		for missions: Array in skill.missions.values():
			for mission: Dictionary in missions:
				mission_ids[mission.id] = true
	completed.clear()
	for old_id in data.get("completed", []):
		var id: String = LEGACY_MISSIONS.get(old_id, old_id)
		if mission_ids.has(id):
			completed[id] = true
	unread_missions.clear()
	for old_id in data.get("unread_missions", []):
		var id: String = LEGACY_MISSIONS.get(old_id, old_id)
		if mission_ids.has(id):
			unread_missions[id] = true
	for id in skills:
		levels[id] = saved_level(data, id)
	unread_levels.clear()
	var unread: Variant = data.get("unread_levels", {})
	if unread is Dictionary:
		for id in unread:
			if id is String and skills.has(id) and unread[id] is int and unread[id] >= 2 and unread[id] <= level(id):
				unread_levels[id] = unread[id]
	learned.clear()
	for recipe in recipes.values():
		if recipe.initial or (not recipe.learn_on_level and recipe.id in known):
			learned[recipe.id] = true
	_resolve({}, false)
	changed.emit()
