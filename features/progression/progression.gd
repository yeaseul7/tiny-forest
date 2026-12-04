extends RefCounted

signal changed
signal level_up(skill: String, level: int)

const RULES := preload("res://config/progression/default.tres")
var skills: Dictionary[String, Resource] = {}
var recipes: Dictionary[String, Resource] = {}
var product_recipes: Dictionary[String, Resource] = {}
var totals: Dictionary[String, int] = {}
var learned: Dictionary[String, bool] = {}
var requested_recipe_id := ""
var unread_levels: Dictionary[String, int] = {}

func _init() -> void:
	for skill in RULES.skills:
		skills[skill.id] = skill
		totals[skill.id] = 0
	for recipe in RULES.recipes:
		recipes[recipe.id] = recipe
		product_recipes[recipe.product.id] = recipe
		if recipe.initial:
			learned[recipe.id] = true

func level(id: String) -> int:
	return skills[id].level_for_xp(totals[id])

func current_xp(id: String) -> int:
	var xp := totals[id]
	for i in level(id) - 1:
		xp -= int(skills[id].requirements[i])
	return xp

func complete_action(action: String) -> void:
	for skill in skills.values():
		var xp: int = skill.action_xp.get(action, 0)
		if xp <= 0:
			continue
		var before := level(skill.id)
		totals[skill.id] += xp
		var after := level(skill.id)
		if after > before:
			# 같은 숙련도가 다시 오르면 첫 미확인 레벨을 보존하고 최근 항목으로 옮긴다.
			var first: int = unread_levels.get(skill.id, before + 1)
			unread_levels.erase(skill.id)
			unread_levels[skill.id] = first
			for recipe in recipes.values():
				if recipe.available and recipe.auto_learn and recipe.skill == skill.id and recipe.required_level <= after:
					learned[recipe.id] = true
		changed.emit()
		if after > before:
			level_up.emit(skill.id, after)

func eligible_for_request(id: String) -> bool:
	var recipe: Resource = recipes.get(id)
	return recipe != null and recipe.available and not learned.has(id) and level(recipe.skill) >= recipe.required_level

func request_recipe(id: String) -> bool:
	if not requested_recipe_id.is_empty() or not eligible_for_request(id):
		return false
	requested_recipe_id = id
	changed.emit()
	return true

func clear_request() -> void:
	if not requested_recipe_id.is_empty():
		requested_recipe_id = ""
		changed.emit()

func snapshot() -> Dictionary:
	return {"xp": totals.duplicate(), "recipes": learned.keys(), "requested_recipe": requested_recipe_id, "unread_levels": unread_levels.duplicate()}

func restore(data: Dictionary) -> void:
	var saved: Dictionary = data.get("xp", {})
	var known: Array = data.get("recipes", [])
	for id in skills:
		totals[id] = maxi(0, int(saved.get(id, 0)))
	unread_levels.clear()
	var unread: Variant = data.get("unread_levels", {})
	if unread is Dictionary:
		for id in unread:
			if id is String and skills.has(id) and unread[id] is int and unread[id] >= 2 and unread[id] <= level(id):
				unread_levels[id] = unread[id]
	learned.clear()
	for recipe in recipes.values():
		if recipe.auto_learn:
			if (recipe.available and level(recipe.skill) >= recipe.required_level) or (not recipe.available and recipe.id in known):
				learned[recipe.id] = true
		elif recipe.initial or recipe.id in known:
			learned[recipe.id] = true
	var request = data.get("requested_recipe", "")
	requested_recipe_id = ""
	if request is String and (learned.has(request) or eligible_for_request(request)):
		requested_recipe_id = request
	changed.emit()
