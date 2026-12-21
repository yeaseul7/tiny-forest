extends RefCounted

enum Mode { REQUIRED, STOCK, COMPACT }

static func populate(list: Container, inventory: RefCounted, amounts: Dictionary, mode: Mode, multiplier := 1) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var compact_icons := mode == Mode.COMPACT or (mode == Mode.STOCK and amounts.size() >= 3)
	for id: String in amounts:
		var item: Resource = inventory.catalog[id]
		var needed: int = amounts[id] * multiplier
		var owned: int = inventory.quantity(id)
		var row := HBoxContainer.new()
		row.name = id
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_constant_override("separation", 3 if mode == Mode.COMPACT else 5)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2.ONE * (20 if compact_icons else 26)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var count := Label.new()
		count.name = "Count"
		count.text = "×%d" % needed
		row.accessibility_name = TranslationServer.translate("%s %d개") % [TranslationServer.translate(item.display_name), needed]
		if mode == Mode.STOCK:
			var title := Label.new()
			title.text = TranslationServer.translate(item.display_name)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.add_child(title)
			count.text = "%d / %d" % [owned, needed]
			row.accessibility_name = TranslationServer.translate("%s · 보유 %d / 필요 %d") % [TranslationServer.translate(item.display_name), owned, needed]
			count.add_theme_color_override("font_color", Color("#486338") if owned >= needed else Color("#973d26"))
		row.tooltip_text = row.accessibility_name
		row.add_child(count)
		list.add_child(row)
