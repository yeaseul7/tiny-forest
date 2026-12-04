extends Control

const REWARD := preload("res://features/progression/skill_reward.tscn")
const RANK_SIZE := Vector2(72, 28)
const REWARD_HEIGHT := 59
const TOP_MARGIN := 6
const REWARD_TOP := 38
const ITEMS_PER_ROW := 3
const ROW_STEP := 60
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
		rank.accessibility_name = "%s %s" % [skill.title, rank.text]
		if level == current:
			rank.accessibility_name += " · 현재 레벨"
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
			leaf.anchor_left = float(slot) / remaining
			leaf.anchor_right = float(slot + 1) / remaining
			leaf.offset_left = 1
			leaf.offset_right = -1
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
	leaf.name = id
	var icon: TextureRect = leaf.get_node("Icon")
	var title: String
	var description: String
	if id in ["basic_gather", "seasonal_gather"]:
		var items: Array[Resource] = inventory.forage_unlocks(level)
		title = "기본 채집 %d종" % items.size() if id == "basic_gather" else "제철 채집"
		icon.texture = items[0].icon
		var entries := PackedStringArray()
		for item: Resource in items:
			var text: String = item.display_name
			if not item.season.is_empty():
				text = preload("res://config/season_catalog.gd").label_for(item.season) + " · " + text
			entries.append(text)
		description = "\n".join(entries)
	elif id == "repeat_harvest":
		title = "제철 작물 8종 · 반복 수확"
		icon.texture = inventory.catalog["pea_seed"].icon
		var lines := PackedStringArray()
		for season: Dictionary in preload("res://config/season_catalog.gd").SEASONS:
			var names := PackedStringArray()
			for seed_id: String in inventory.SHOP.seasonal_seed_order[season.id]:
				var crop: Resource = inventory.catalog[seed_id].crop
				if crop.harvests_per_plant > 1:
					names.append("%s %d회" % [crop.display_name, crop.harvests_per_plant])
			lines.append("%s · %s" % [season.label, ", ".join(names)])
		description = "\n".join(lines)
	elif id == "logging_power":
		title = "손도끼 벌목 4초"
		icon.texture = inventory.catalog["axe"].icon
		description = "벌목 Lv.2부터 기본 손도끼 작업 시간이 5초에서 4초로 줄어듭니다."
	elif id == "log_pile_reward":
		var pile: Resource = inventory.catalog["log_pile"]
		title = "통나무 더미 · 목재 100개"
		description = "가방의 목재 100개를 묶고, 풀 때 모두 돌려받습니다."
		icon.texture = pile.icon
	elif id == "twig_bundle_reward":
		var bundle: Resource = inventory.catalog["twig_bundle_5"]
		title = "나뭇가지 묶기 · 5개"
		description = "가방에서 나뭇가지 5개를 묶거나, 숲에서 풀 수 있습니다."
		icon.texture = bundle.icon
	elif id.begins_with("bag_row_") or id == "base_inventory":
		title = "소지품 +%d칸" % inventory.bag_reward_slots(skill.id, level)
		description = "소지품 한 행 확장"
		if id == "base_inventory":
			title = "인벤토리 %d칸" % (inventory.BAG_COLUMNS * inventory.INITIAL_BAG_ROWS)
			description = "기본 소지품 공간"
		icon.texture = preload("res://assets/ui/storage_expand.png")
	else:
		var item: Resource = inventory.catalog[id]
		title = item.display_name
		description = item.description
		if item.crop != null:
			var seasons: String = preload("res://config/season_catalog.gd").planting_label(item.crop.seasons)
			description = "심는 계절 · %s\n첫 성장 · %d초 · %d회 수확" % [seasons, item.crop.growth_seconds, item.crop.harvests_per_plant]
			if item.crop.harvests_per_plant > 1:
				description += "\n재성장 · %d초" % item.crop.regrowth_seconds
		var recipe: Resource = inventory.progression.product_recipes.get(id)
		if recipe and recipe.auto_learn:
			description = "제작법 자동 습득 · " + description
		icon.texture = item.icon
	var unlocked := level <= current_level
	if unlocked:
		icon.material = _unlocked_icon
	leaf.get_node("Lock").visible = not unlocked
	leaf.resized.connect(_fit_caption.bind(leaf, title))
	_fit_caption(leaf, title)
	leaf.tooltip_text = "%s\n%s\n해금 조건 · %s Lv.%d" % [title, description, skill.title, level]
	leaf.accessibility_name = leaf.tooltip_text
	return leaf

func _fit_caption(leaf: Control, title: String) -> void:
	# 좁은 열에서도 품목 이름을 어절 단위로 표시한다.
	var caption: Label = leaf.get_node("Caption")
	var font := caption.get_theme_font("font")
	var font_size := caption.get_theme_font_size("font_size")
	var lines := PackedStringArray()
	var line := ""
	for word in title.split(" "):
		var candidate := word if line.is_empty() else line + " " + word
		if not line.is_empty() and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > leaf.size.x:
			lines.append(line)
			line = word
		else:
			line = candidate
	lines.append(line)
	caption.text = "\n".join(lines)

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
				var caption: Label = leaf.get_node("Caption")
				trunk_y = leaf.position.y + caption.position.y + caption.get_line_count() * caption.get_line_height() + 2
		if i + 1 == current_level:
			draw_style_box(get_theme_stylebox("glow", "MasteryTree"), rank.get_rect())
		draw_style_box(face, rank.get_rect())

func _vertical(x: float, from_y: float, to_y: float, color: Color) -> void:
	if to_y > from_y:
		draw_rect(Rect2(x - 1, from_y, 3, to_y - from_y), color)
