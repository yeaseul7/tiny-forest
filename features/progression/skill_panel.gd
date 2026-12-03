extends VBoxContainer

const ROW := preload("res://features/progression/skill_row.tscn")
const LOCKED_TINT := Color("#665d56")
var expanded := ""
var rows: Dictionary[String, Button] = {}
var details: Dictionary[String, VBoxContainer] = {}

func refresh(inventory: RefCounted) -> void:
	var progress = inventory.progression
	for skill: Resource in progress.skills.values():
		var id: String = skill.id
		if not rows.has(id):
			var row := ROW.instantiate() as Button
			row.pressed.connect(_toggle.bind(id))
			add_child(row)
			rows[id] = row
			var detail := VBoxContainer.new()
			detail.add_theme_constant_override("separation", 4)
			add_child(detail)
			details[id] = detail
		var row := rows[id]
		var level: int = progress.level(id)
		var capped: bool = level >= progress.RULES.level_cap
		row.get_node("Icon").texture = skill.icon
		row.get_node("Title").text = skill.title
		row.get_node("Level").text = "Lv.%d" % level
		row.get_node("XP").text = "MAX" if capped else "%d / %d XP" % [progress.current_xp(id), skill.requirements[level-1]]
		var bar: ProgressBar = row.get_node("Gauge")
		bar.max_value = 1 if capped else skill.requirements[level-1]
		bar.value = 1 if capped else progress.current_xp(id)
		row.accessibility_name = "%s Lv.%d · %s" % [skill.title, level, row.get_node("XP").text]
		_fill_unlocks(details[id], inventory, id, level)
	_sync_expanded()

func collapse() -> void:
	expanded = ""
	_sync_expanded()

func _toggle(id: String) -> void:
	expanded = "" if expanded == id else id
	_sync_expanded()
	var scroll := get_parent() as ScrollContainer
	if scroll:
		scroll.ensure_control_visible.call_deferred(rows[id])

func _sync_expanded() -> void:
	for id in rows:
		var opened := expanded == id
		rows[id].set_pressed_no_signal(opened)
		rows[id].get_node("Chevron").text = "−" if opened else "+"
		details[id].visible = opened

func _fill_unlocks(detail: VBoxContainer, inventory: RefCounted, skill: String, current: int) -> void:
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	for level in range(1, inventory.progression.RULES.level_cap + 1):
		var ids: Array[String] = inventory.unlock_ids(skill, level)
		if ids.is_empty():
			continue
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", 4)
		detail.add_child(strip)
		var rank := Label.new()
		rank.text = "Lv.%d" % level
		rank.custom_minimum_size.x = 30
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_child(rank)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 2)
		strip.add_child(grid)
		for id in ids:
			var recipe: Resource = inventory.progression.recipes.get(id)
			var item: Resource = recipe.product if recipe else inventory.catalog[id]
			var tile := VBoxContainer.new()
			tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tile.custom_minimum_size.x = 52
			tile.mouse_filter = Control.MOUSE_FILTER_PASS
			tile.tooltip_text = (item.display_name + " 제작법" if recipe else item.display_name) + (" · Lv.%d 필요" % level if current < level else "")
			grid.add_child(tile)
			var icon := TextureRect.new()
			icon.texture = item.icon
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size = Vector2(26, 26)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(icon)
			if recipe:
				var scroll := TextureRect.new()
				scroll.texture = recipe.icon
				scroll.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				scroll.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
				icon.add_child(scroll)
				scroll.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
				scroll.offset_left = 0
				scroll.offset_right = 16
				scroll.offset_top = -16
				scroll.offset_bottom = 0
			icon.modulate = LOCKED_TINT if level > current else Color.WHITE
			var label := Label.new()
			label.text = "제작법" if recipe else item.display_name.trim_suffix(" 비료")
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(label)
	if detail.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "해금 품목 없음"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		detail.add_child(empty)
