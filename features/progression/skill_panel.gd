extends Control

const HEADER := preload("res://features/progression/skill_row.tscn")
const COLUMN := preload("res://features/progression/skill_column.gd")

@onready var columns: HBoxContainer = $SkillsScroll/TreeMargin/Columns

func _ready() -> void:
	%SkillsScroll.get_v_scroll_bar().custom_minimum_size.x = 10
	columns.resized.connect(_align_headers)

func _align_headers() -> void:
	$Headers.size.x = columns.size.x

func scroll_to_current(skill := "") -> void:
	if not is_visible_in_tree() or columns.get_child_count() == 0:
		return
	var current_column = columns.get_child(0)
	if not skill.is_empty() and columns.has_node(NodePath(skill)):
		current_column = columns.get_node(NodePath(skill))
	else:
		for column in columns.get_children():
			if column.current_level < current_column.current_level:
				current_column = column
	var rank: Label = current_column.ranks[current_column.current_level - 1]
	%SkillsScroll.scroll_vertical = maxi(0, roundi(rank.position.y) - COLUMN.TOP_MARGIN)

func refresh(inventory: RefCounted) -> void:
	var progress = inventory.progression
	var rows_per_level: Array[int] = []
	for skill: Resource in progress.skills.values():
		if skill.level_cap > rows_per_level.size():
			rows_per_level.resize(skill.level_cap)
	var rewards_by_skill := {}
	for skill: String in progress.skills:
		var levels: Array[Array] = []
		for i in progress.skills[skill].level_cap:
			var items: Array[String] = []
			if skill == "foraging" and i == 0:
				items.append("base_inventory")
			for id in inventory.mastery_reward_ids(skill, i + 1):
				if id == inventory.SEASONAL_SEEDS or inventory.catalog.has(id):
					items.append(id)
			if skill == "logging" and i == 1:
				items.append_array(["logging_power", "log_pile_reward"])
			if skill == "foraging" and not inventory.forage_unlocks(i + 1).is_empty():
				items.append("basic_gather" if i == 0 else "seasonal_gather")
			if inventory.bag_reward_slots(skill, i + 1) > 0:
				items.append("bag_row_%d" % (i + 1))
			levels.append(items)
			rows_per_level[i] = maxi(rows_per_level[i], ceili(float(items.size()) / COLUMN.ITEMS_PER_ROW))
		rewards_by_skill[skill] = levels
	for skill: Resource in progress.skills.values():
		var id: String = skill.id
		if not columns.has_node(id):
			var column := COLUMN.new()
			column.name = id
			columns.add_child(column)
			var header := HEADER.instantiate()
			header.name = id
			$Headers.add_child(header)
		var header := $Headers.get_node(id)
		var level: int = progress.level(id)
		var capped: bool = level >= skill.level_cap
		header.get_node("Icon").texture = skill.icon
		header.get_node("Title").text = tr(skill.title)
		header.get_node("Level").text = "Lv.%d" % level
		var gauge: ProgressBar = header.get_node("Gauge")
		gauge.max_value = 1 if capped else skill.requirements[level - 1]
		gauge.value = 1 if capped else progress.current_xp(id)
		header.get_node("XP").text = "MAX" if capped else "%d / %d XP" % [gauge.value, gauge.max_value]
		columns.get_node(id).refresh(inventory, skill, level, rewards_by_skill[id], rows_per_level)
	_align_headers()
