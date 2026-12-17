extends VBoxContainer

const LEVEL := preload("res://features/progression/skill_level.tscn")
const DISPLAY_LEVELS := 5

var _unlocked_icon := ShaderMaterial.new()

func _ready() -> void:
	_unlocked_icon.shader = preload("res://features/progression/unlocked_icon.gdshader")

func present(inventory: RefCounted, skill: Resource, current: int) -> void:
	var count := maxi(DISPLAY_LEVELS, skill.level_cap)
	while get_child_count() > count:
		var last := get_child(-1)
		remove_child(last)
		last.queue_free()
	for i in count:
		var level := i + 1
		if i == get_child_count():
			var node := LEVEL.instantiate()
			node.name = "Level%d" % level
			add_child(node)
		var items := _reward_ids(inventory, skill.id, level)
		get_child(i).present(inventory, skill, level, current, items, i == count - 1, _unlocked_icon)

func _reward_ids(inventory: RefCounted, skill: String, level: int) -> Array[String]:
	var items: Array[String] = []
	if skill == "foraging" and level == 1:
		items.append("base_inventory")
	for id in inventory.mastery_reward_ids(skill, level):
		if id == inventory.SEASONAL_SEEDS or inventory.catalog.has(id):
			items.append(id)
	# 상점에 등록된 향후 레벨의 상품도 잠긴 상태로 미리 보여 준다.
	if level > inventory.progression.skills[skill].level_cap:
		return items
	if skill == "logging" and level == 2:
		# 통나무 더미 묶기는 Lv.2에서 쓸 수 있지만 주요 보상으로는 표시하지 않는다.
		items.append("logging_power")
	if skill == "foraging":
		if not inventory.forage_unlocks(level, false).is_empty():
			items.append("basic_gather")
		if not inventory.forage_unlocks(level, true).is_empty():
			items.append("seasonal_gather")
	if inventory.bag_reward_slots(skill, level) > 0:
		items.append("bag_row_%d" % level)
	return items
