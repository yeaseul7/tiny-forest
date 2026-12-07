extends Control

const Fertilizer := preload("res://config/fertilizer_definition.gd")

func _ready() -> void:
	$Caption.minimum_size_changed.connect(update_minimum_size)

func _get_minimum_size() -> Vector2:
	var caption := get_node_or_null("Caption") as Label
	if caption == null:
		return Vector2.ZERO
	return Vector2(0, caption.offset_top + caption.get_combined_minimum_size().y + 1)

func present(inventory: RefCounted, skill: Resource, level: int, id: String, current_level: int, unlocked_material: ShaderMaterial) -> void:
	name = "%s_lv%d" % [id, level] if id == inventory.SEASONAL_SEEDS else id
	var icon: TextureRect = $Icon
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
		elif item.tilling_tool != null and item.tilling_tool.supported_actions.has("till"):
			var tool: Resource = item.tilling_tool
			description += tr("\n경작 %s · 한 번에 %d칸") % [tool.duration_text(), tool.till_length]
		var recipe: Resource = inventory.progression.product_recipes.get(id)
		if recipe and recipe.learn_on_level:
			title = tr("%s 제작법") % title
		elif recipe and recipe.available and not recipe.initial:
			description += "\n" + tr("제작법 구매 · %d원") % recipe.price
		icon.texture = item.icon
	var unlocked := level <= current_level
	if unlocked:
		icon.material = unlocked_material
	elif id == "logging_power":
		var locked_arm := icon.material.duplicate() as ShaderMaterial
		locked_arm.set_shader_parameter("brightness", 0.85)
		icon.material = locked_arm
	$Lock.visible = not unlocked
	tooltip_text = tr("%s\n%s\n해금 조건 · %s Lv.%d") % [title, description, tr(skill.title), level]
	accessibility_name = tooltip_text
	var caption: Label = $Caption
	caption.text = tr(inventory.catalog.log_pile.display_name) if id == "log_pile_reward" else title
	var font := caption.get_theme_font("font")
	var font_size := caption.get_theme_font_size("font_size")
	custom_minimum_size.x = clampf(ceilf(font.get_string_size(caption.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 4, 62, 92)

func _make_custom_tooltip(text: String) -> Object:
	var tip := RichTextLabel.new()
	tip.bbcode_enabled = true
	tip.fit_content = true
	tip.scroll_active = false
	tip.autowrap_mode = TextServer.AUTOWRAP_OFF
	var font := get_theme_font("font", &"TooltipLabel")
	var font_size := get_theme_font_size("font_size", &"TooltipLabel")
	tip.add_theme_font_override("normal_font", font)
	tip.add_theme_font_size_override("normal_font_size", font_size)
	var window_area := get_viewport().get_final_transform().affine_inverse() * Rect2(Vector2.ZERO, get_window().size)
	var max_width := minf(360, window_area.size.x - 32)
	if font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 16 > max_width:
		tip.custom_minimum_size.x = max_width
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("default_color", get_theme_color("font_color", &"TooltipLabel"))
	var lines := text.split("\n", true, 1)
	tip.text = lines[0]
	if lines.size() > 1:
		tip.text += "\n" + preload("res://features/ui/season_icons.gd").inline_text(lines[1])
	return tip
