extends Control

const Fertilizer := preload("res://config/fertilizer_definition.gd")
const REWARD := preload("res://features/progression/skill_reward.tscn")
const RANK_SIZE := Vector2(72, 28)
const REWARD_HEIGHT := 28
const TOP_MARGIN := 6
const REWARD_TOP := 38
const ITEMS_PER_ROW := 3
const ROW_STEP := 42
const LEVEL_GAP := 3
const ACTIVE := Color("#617b2e")
const INACTIVE := Color("#ae9272")

var current_level := 1
var ranks: Array[Label] = []
var rewards: Array[Array] = []

var _unlocked_icon := ShaderMaterial.new()

func _init() -> void:
	_unlocked_icon.shader = preload("res://features/progression/unlocked_icon.gdshader")
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func refresh(inventory: RefCounted, skill: Resource, current: int, items_by_level: Array[Array], bands: Array[int]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	ranks.clear()
	rewards.clear()
	current_level = current
	var min_height := TOP_MARGIN - LEVEL_GAP
	for rows in bands:
		min_height += REWARD_TOP + rows * ROW_STEP + LEVEL_GAP
	custom_minimum_size.y = min_height
	var top := TOP_MARGIN
	for index in items_by_level.size():
		var level := index + 1
		var rank := Label.new()
		rank.name = "Level%d" % level
		rank.text = "Lv.%d" % level
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rank.add_theme_font_size_override("font_size", 11)
		var outline := "inactive_outline"
		if level == current:
			outline = "current_outline"
		elif level < current:
			outline = "reached_outline"
		rank.add_theme_stylebox_override("normal", get_theme_stylebox(outline, "MasteryTree"))
		rank.accessibility_name = "%s %s" % [tr(skill.title), rank.text]
		if level == current:
			rank.accessibility_name += tr(" · 현재 레벨")
		add_child(rank)
		rank.anchor_left = 0.5
		rank.anchor_right = 0.5
		rank.offset_left = -RANK_SIZE.x / 2
		rank.offset_right = RANK_SIZE.x / 2
		_place_y(rank, top, RANK_SIZE.y, (index + 0.22) / bands.size())
		ranks.append(rank)
		var leaves: Array[Control] = []
		var ids: Array = items_by_level[index]
		for i in ids.size():
			var leaf := _reward(inventory, skill, level, ids[i])
			add_child(leaf)
			var remaining := mini(ITEMS_PER_ROW, ids.size() - (i - i % ITEMS_PER_ROW))
			var slot := i % ITEMS_PER_ROW
			leaf.anchor_left = (slot + 0.5) / remaining
			leaf.anchor_right = leaf.anchor_left
			leaf.offset_left = -23
			leaf.offset_right = 23
			var row := floori(float(i) / ITEMS_PER_ROW)
			_place_y(leaf, top + REWARD_TOP + row * ROW_STEP, REWARD_HEIGHT, (index + 0.70) / bands.size())
			leaves.append(leaf)
		rewards.append(leaves)
		top += REWARD_TOP + bands[index] * ROW_STEP + LEVEL_GAP
	queue_redraw()

func _place_y(node: Control, top: int, height: float, spare_fraction: float) -> void:
	# 최소 높이를 넘는 여백을 헤더·명패·보상 사이에 나눈다.
	node.anchor_top = spare_fraction
	node.anchor_bottom = spare_fraction
	node.offset_top = top - custom_minimum_size.y * spare_fraction
	node.offset_bottom = node.offset_top + height

func _reward(inventory: RefCounted, skill: Resource, level: int, id: String) -> Control:
	var leaf := REWARD.instantiate() as Control
	leaf.name = "%s_lv%d" % [id, level] if id == inventory.SEASONAL_SEEDS else id
	var icon: TextureRect = leaf.get_node("Icon")
	var title: String
	var description: String
	if id in ["basic_gather", "seasonal_gather"]:
		var items: Array[Resource] = inventory.forage_unlocks(level)
		title = tr("기본 채집 %d종") % items.size() if id == "basic_gather" else tr("제철 채집")
		icon.texture = items[0].icon
		var entries := PackedStringArray()
		for item: Resource in items:
			var text: String = tr(item.display_name)
			if not item.season.is_empty():
				text = preload("res://config/season_catalog.gd").label_for(item.season) + " · " + text
			entries.append(text)
		description = tr("맨손으로 주울 수 있는 재료입니다.") if id == "basic_gather" else tr("계절에 따라 숲에서 채집할 수 있습니다.")
		description += "\n" + "\n".join(entries)
	elif id == inventory.SEASONAL_SEEDS:
		title = tr(inventory.SEASONAL_SEEDS_TITLE)
		var unlocks: Array[String] = inventory.unlock_ids(skill.id, level)
		var lines := PackedStringArray()
		for season: Dictionary in preload("res://config/season_catalog.gd").SEASONS:
			var names := PackedStringArray()
			for seed_id: String in inventory.SHOP.seasonal_seed_order[season.id]:
				if seed_id not in unlocks:
					continue
				var seed: Resource = inventory.catalog[seed_id]
				if icon.texture == null:
					icon.texture = seed.icon
				var crop: Resource = seed.crop
				names.append(tr("%s %d회") % [tr(crop.display_name), crop.harvests_per_plant])
			if not names.is_empty():
				lines.append("%s · %s" % [tr(season.label), ", ".join(names)])
		description = tr("상점에서 살 수 있는 제철 씨앗입니다.\n계절별 작물과 한 포기당 수확 횟수\n") + "\n".join(lines)
	elif id == "logging_power":
		title = tr(inventory.LOGGING_POWER_TITLE)
		icon.texture = preload("res://assets/ui/skill_arm_strength.png")
		description = tr("손도끼로 나무 한 그루를 베는 시간이\n5초에서 4초로 줄어듭니다.")
	elif id == "log_pile_reward":
		var pile: Resource = inventory.catalog["log_pile"]
		title = tr("통나무 더미 · 목재 100개")
		description = tr("가방의 목재 100개를 묶고, 풀 때 모두 돌려받습니다.")
		icon.texture = pile.icon
	elif id.begins_with("bag_row_") or id == "base_inventory":
		title = tr("소지품 +%d칸") % inventory.bag_reward_slots(skill.id, level)
		description = tr("소지품 한 행 확장")
		if id == "base_inventory":
			title = tr("인벤토리 %d칸") % (inventory.BAG_COLUMNS * inventory.INITIAL_BAG_ROWS)
			description = tr("기본 소지품 공간")
		icon.texture = preload("res://assets/ui/storage_expand.png")
	else:
		var item: Resource = inventory.catalog[id]
		title = tr(item.display_name)
		description = tr(item.description)
		if item is Fertilizer:
			description = tr("물 준 작물의 남은 성장 시간 %s 단축\n희귀 수확물 확률 %d%%") % [item.reduction_text(), item.rare_percent]
		elif item.crop != null:
			var seasons: String = preload("res://config/season_catalog.gd").planting_label(item.crop.seasons)
			description = tr("심는 계절 · %s\n첫 성장 · %d초 · %d회 수확") % [seasons, item.crop.growth_seconds, item.crop.harvests_per_plant]
			if item.crop.harvests_per_plant > 1:
				description += tr("\n재성장 · %d초") % item.crop.regrowth_seconds
		if item.tilling_tool != null and item.tilling_tool.supported_actions.has("harvest"):
			var tool: Resource = item.tilling_tool
			description += tr("\n경작 %s · 수확 %d등급까지") % [tool.duration_text(), tool.harvest_grade]
		var recipe: Resource = inventory.progression.product_recipes.get(id)
		if recipe and recipe.auto_learn:
			description = tr("제작법 자동 습득 · ") + description
		icon.texture = item.icon
	var unlocked := level <= current_level
	if unlocked:
		icon.material = _unlocked_icon
	elif id == "logging_power":
		var locked_arm := icon.material.duplicate() as ShaderMaterial
		locked_arm.set_shader_parameter("brightness", 0.85)
		icon.material = locked_arm
	leaf.get_node("Lock").visible = not unlocked
	leaf.tooltip_text = tr("%s\n%s\n해금 조건 · %s Lv.%d") % [title, description, tr(skill.title), level]
	leaf.accessibility_name = leaf.tooltip_text
	return leaf

func _draw() -> void:
	var center := roundf(size.x / 2)
	var trunk_y := 0.0
	var face := get_theme_stylebox("wood_face", "MasteryTree")
	for i in ranks.size():
		var rank := ranks[i]
		var ink := ACTIVE if i < current_level else INACTIVE
		_vertical(center, trunk_y, rank.position.y, ink)
		trunk_y = rank.get_rect().end.y
		var fork_y := -1.0
		for leaf: Control in rewards[i]:
			var next_fork := leaf.position.y - 8
			if next_fork != fork_y:
				_vertical(center, trunk_y, next_fork, ink)
				fork_y = next_fork
				trunk_y = fork_y
			var x := roundf(leaf.get_rect().get_center().x)
			draw_rect(Rect2(minf(x, center) - 1, fork_y - 1, absf(x - center) + 3, 3), ink)
			_vertical(x, fork_y, leaf.position.y, ink)
			if x == center:
				trunk_y = leaf.get_rect().end.y
		if i + 1 == current_level:
			draw_style_box(get_theme_stylebox("glow", "MasteryTree"), rank.get_rect())
		draw_style_box(face, rank.get_rect())

func _vertical(x: float, from_y: float, to_y: float, color: Color) -> void:
	if to_y > from_y:
		draw_rect(Rect2(x - 1, from_y, 3, to_y - from_y), color)
