extends RefCounted

signal changed
signal level_up(skill: String, level: int)

const RULES := preload("res://config/progression/default.tres")
# 아직 받지 않은 의뢰를 의뢰인별로 안내하는 목표 문구.
const REQUEST_GIVERS := {"headman": "이장님께 의뢰 받기", "shopkeeper": "상점 주인에게 의뢰 받기"}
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
	changed.emit()
	return true

func active_missions(id: String) -> Array:
	if level(id) >= skills[id].level_cap:
		return []
	return skills[id].missions.get(level(id) + 1, [])

## captions는 받은 의뢰의 진행 단계에 맞춘 문구로, 완료 전까지 기본 문구를 대신한다.
func goal_timeline(id: String, requests: Dictionary, captions: Dictionary = {}) -> Dictionary[int, Array]:
	var groups: Dictionary[int, Array] = {}
	var current := level(id)
	for issued_level in range(1, current + 1):
		for mission: Dictionary in skills[id].missions.get(issued_level + 1, []):
			var unreceived: bool = mission.get("on_request", false) and not completed.has(mission.id) and not requests.has(mission.id)
			if unreceived and issued_level < current:
				continue
			if unreceived and not mission.has("preview"):
				var giver: String = mission.get("giver", "")
				var row_id := "receive_request_" + giver
				if REQUEST_GIVERS.has(giver) and _previous_request_done(id, mission, requests) and not groups.get(issued_level, []).any(func(entry: Dictionary) -> bool: return entry.id == row_id):
					if not groups.has(issued_level):
						groups[issued_level] = []
					groups[issued_level].append({"id": row_id, "label": REQUEST_GIVERS[giver], "value": 0, "complete": false, "placeholder": true})
				continue
			var goal: int = mission.get("goal", 1)
			var value := maxi(progress_for(mission), requests.get(mission.id, 0))
			# 레벨만 남은 옛 저장은 플레이하지 않은 목표에 완료 표시를 만들지 않는다.
			if issued_level < current and value < goal and not requests.has(mission.id):
				continue
			if not groups.has(issued_level):
				groups[issued_level] = []
			var entry := mission.duplicate()
			entry.value = value
			entry.complete = value == goal
			if unreceived:
				entry.label = mission.preview
			elif not entry.complete and captions.has(mission.id):
				entry.label = captions[mission.id]
			groups[issued_level].append(entry)
	return groups

## 같은 의뢰인의 정해진 의뢰 순서에서 바로 앞 의뢰를 이행했는지 본다. 첫 의뢰는 앞 의뢰가 없으므로 안내하지 않는다.
func _previous_request_done(id: String, mission: Dictionary, requests: Dictionary) -> bool:
	var previous := {}
	var levels_in_order: Array = skills[id].missions.keys()
	levels_in_order.sort()
	for key: int in levels_in_order:
		for other: Dictionary in skills[id].missions[key]:
			if other.id == mission.id:
				return not previous.is_empty() and (completed.has(previous.id) or requests.get(previous.id, 0) >= previous.get("goal", 1))
			if other.get("on_request", false) and other.get("giver", "") == mission.giver:
				previous = other
	return false

func progress_for(mission: Dictionary) -> int:
	var goal: int = mission.get("goal", 1)
	if completed.has(mission.id):
		return goal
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
		history.record("deliver", id, recipient, items[id])
	_resolve(before, true)

func complete_request(id: String, notify := true) -> void:
	if completed.has(id):
		return
	var before := _progress_values()
	completed[id] = true
	_resolve(before, notify)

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
	for id in data.get("completed", []):
		if mission_ids.has(id):
			completed[id] = true
	unread_missions.clear()
	for id in data.get("unread_missions", []):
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
