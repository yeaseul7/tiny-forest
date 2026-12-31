extends VBoxContainer

signal inspected(card: Control)

const Categories := preload("res://config/item_categories.gd")
const Fertilizer := preload("res://config/fertilizer_definition.gd")
var route := ""

func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		accept_event()
		inspected.emit(self)

func present(inventory: RefCounted, skill: Resource, level: int, id: String) -> void:
	name = "%s_lv%d" % [id, level] if id == inventory.SEASONAL_SEEDS else id
	var icon: TextureRect = $Icon
	var title: String
	var description: String
	if id == "material_bundles":
		title = tr("재료 묶음")
		icon.texture = inventory.Bundles.PACK
		description = tr("가방에서 같은 가을 재료 %d개를 묶거나 풀 수 있어요.") % inventory.Bundles.UNITS
		var names := PackedStringArray()
		for material: String in inventory.Bundles.MATERIALS:
			names.append(tr(inventory.catalog[material].display_name))
		description += "\n" + " · ".join(names)
	elif id == "forest_guide":
		title = tr("숲의 도감")
		icon.texture = preload("res://assets/items/life/forest_guide.png")
		description = tr("채집")
	elif id == "night_guide":
		const Night := preload("res://features/progression/night_forage.gd")
		title = tr("야간 도감")
		icon.texture = Night.JAR
		var entries := PackedStringArray()
		for insect in Night.INSECTS:
			var seen: bool = inventory.progression.history.count("observe", insect) > 0
			var hint := tr("여름밤 풀숲") if insect == "firefly" else tr("저녁부터 밀랍초를 켠 정원등 근처")
			entries.append(tr(Night.INSECTS[insect]) + " · " + (tr("관찰 완료") if seen else tr("미관찰")) + "\n" + hint)
		route = "\n".join(entries)
		description = route
	elif id == "berry_dishes":
		var dishes: Array[Resource] = inventory.cooking_unlocks(level)
		title = tr("요리")
		icon.texture = dishes[0].icon
		route = tr("모닥불") + " / " + tr("주방")
		for food in dishes:
			var names := PackedStringArray()
			for ingredient: String in food.materials():
				names.append(tr(inventory.catalog[ingredient].display_name))
			route += "\n" + " + ".join(names) + " → " + tr(food.display_name)
			if food.farming_level > 1:
				route += " (" + tr("농사") + " Lv.%d)" % food.farming_level
		description = route
	elif id in ["basic_gather", "seasonal_gather"]:
		var items: Array[Resource] = inventory.forage_unlocks(level, id == "seasonal_gather")
		title = tr("기본 채집 %d종") % items.size() if id == "basic_gather" else tr("제철 채집")
		icon.texture = items[0].icon
		var entries := PackedStringArray()
		if id == "seasonal_gather":
			var by_season := {}
			var current := PackedStringArray()
			var highest := 0
			for item: Resource in items:
				if not by_season.has(item.season):
					by_season[item.season] = PackedStringArray()
				by_season[item.season].append(tr(item.display_name))
				var count: int = item.count_for_term(inventory.term_index)
				if count > 0:
					current.append(tr(item.display_name))
				if count > highest:
					highest = count
					icon.texture = item.world_texture
			const Calendar := preload("res://game/game_calendar.gd")
			for season: String in by_season:
				entries.append(Calendar.SeasonCatalog.label_for(season) + " · " + " / ".join(by_season[season]))
			description = tr("숲에서 금빛이 보이면 가까이서 클릭 또는 Space")
			route = description + "\n" + tr(Calendar.TERMS[inventory.term_index]) + " · " + " / ".join(current)
		else:
			for item: Resource in items:
				entries.append(tr(item.display_name))
			description = tr("맨손으로 주울 수 있는 재료입니다.")
			route = tr("채집") + " · " + tr("재료") + "\n" + " / ".join(entries)
		description += "\n" + "\n".join(entries)
	elif id == inventory.SEASONAL_SEEDS:
		title = tr(inventory.SEASONAL_SEEDS_TITLE)
		var unlocks: Array[String] = inventory.unlock_ids(skill.id, level)
		var total := 0
		var lines := PackedStringArray()
		for season: Dictionary in preload("res://config/season_catalog.gd").SEASONS:
			var names := PackedStringArray()
			for seed_id: String in inventory.SHOP.seasonal_seed_order[season.id]:
				if seed_id not in unlocks:
					continue
				var seed: Resource = inventory.catalog[seed_id]
				if icon.texture == null or season.id == inventory.season_id:
					icon.texture = seed.icon
				total += 1
				var crop: Resource = seed.crop
				names.append(tr("%s %d회") % [tr(crop.display_name), crop.harvests_per_plant])
			if not names.is_empty():
				lines.append("%s · %s" % [tr(season.label), ", ".join(names)])
		title = tr("제철 씨앗 %d종") % total
		description = tr("상점에서 살 수 있는 제철 씨앗입니다.\n계절별 작물과 한 포기당 수확 횟수\n") + "\n".join(lines)
		route = tr("상점 · %s") % tr("재배") + "\n" + " / ".join(lines)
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
		var group := tr(Categories.group(item))
		var paths := PackedStringArray()
		if item.crop != null and not item.crop.parent_crop.is_empty():
			paths.append(tr("품종 연구대 · %s") % tr(inventory.catalog[item.crop.parent_crop].display_name))
			if item.crop.winter_growth_multiplier > 1.0:
				description += "\n" + tr("겨울에는 25% 더 빨리 자라요.")
			elif item.crop.parent_crop == "sweet_potato":
				description += "\n" + tr("구우면 일반 군고구마보다 기력을 15 더 회복해요.")
		if inventory.SHOP.offers(item):
			paths.append(tr("상점 · %s") % group + "   " + tr("%d원") % item.buy_price)
		if inventory.progression.Life.WOODY_BUILDINGS.has(id):
			paths.append(tr("우디의 목공소") + " · " + tr("건축 의뢰"))
			paths.append(tr("공임") + " " + tr("%d원") % inventory.purchase_price(id))
		elif recipe != null:
			var source := ""
			if recipe.initial:
				source = tr("기본 제작법")
			elif recipe.learn_on_level:
				if not inventory.progression.Life.ITEMS.has(id):
					title = tr("%s 제작법") % title
				source = tr("레벨 달성 시 제작법 습득")
			elif recipe.listed_in_shop and recipe.available:
				source = tr("제작법 구매 · %d원") % recipe.price if recipe.price else tr("무료 제작법")
				paths.append(tr("상점 · %s") % group + "   " + source)
				source = ""
			elif not recipe.learning_hint.is_empty():
				source = tr(recipe.learning_hint)
			paths.append(tr("제작대 · %s") % group)
			if not source.is_empty():
				paths.append(source)
		if paths.is_empty():
			route = group + "\n" + description
		else:
			route = "\n".join(paths)
			description += "\n" + route
		icon.texture = item.icon
	if route.is_empty():
		route = description
	tooltip_text = tr("%s\n%s\n해금 조건 · %s Lv.%d") % [title, description, tr(skill.title), level]
	accessibility_name = tooltip_text
	$Caption.text = tr("뿌리삽") if id == "root_spade" else title
	if id in inventory.cultivar_seeds.values():
		$Caption.text = tr(inventory.catalog[id].crop.display_name)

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
