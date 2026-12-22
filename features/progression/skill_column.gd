extends HFlowContainer

signal inspected(card: Control)

const REWARD := preload("res://features/progression/skill_reward.tscn")

func _ready() -> void:
	resized.connect(_fit_rewards)

func present(inventory: RefCounted, skill: Resource, level: int) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for id in _reward_ids(inventory, skill.id, level):
		var reward := REWARD.instantiate()
		add_child(reward)
		reward.present(inventory, skill, level, id)
		reward.inspected.connect(inspected.emit)
	_fit_rewards()

func _fit_rewards() -> void:
	# 한 줄에 여섯 품목까지 배치한다. 보상이 적으면 긴 제작법 이름에 여백을 더 준다.
	var count := clampi(get_child_count(), 1, 6)
	var room := size.x - get_theme_constant("h_separation") * (count - 1)
	var width := clampf(floorf(room / count), 52, 100 if count >= 4 else 146)
	for reward: Control in get_children():
		reward.custom_minimum_size.x = width
		var label: Label = reward.get_node("Caption")
		var font := label.get_theme_font("font")
		var point := get_theme_font_size("font_size", "Label")
		while point > 10 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, point).x > width:
			point -= 1
		label.add_theme_font_size_override("font_size", point)
		reward.get_node("Icon").custom_minimum_size = Vector2.ONE * (36 if size.x < 390 else 44)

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
		items.append(inventory.LOG_PILE_ID)
		items.append("logging_power")
	if skill == "foraging":
		if not inventory.forage_unlocks(level, false).is_empty():
			items.append("basic_gather")
		if not inventory.forage_unlocks(level, true).is_empty():
			items.append("seasonal_gather")
	if inventory.bag_reward_slots(skill, level) > 0:
		items.append("bag_row_%d" % level)
	return items
