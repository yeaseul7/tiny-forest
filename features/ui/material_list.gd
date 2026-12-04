extends RefCounted

enum Mode { REQUIRED, DEFICIT, STOCK }

static func populate(list: Container, inventory: RefCounted, amounts: Dictionary, mode: Mode, multiplier := 1) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for id: String in amounts:
		var item: Resource = inventory.catalog[id]
		var needed: int = amounts[id] * multiplier
		var owned: int = inventory.quantity(id)
		var row := HBoxContainer.new()
		row.name = id
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_constant_override("separation", 5)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.custom_minimum_size = Vector2(40, 40) if mode == Mode.DEFICIT else Vector2(26, 26)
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
		elif mode == Mode.DEFICIT:
			row.accessibility_name += TranslationServer.translate(" 부족")
			count.theme_type_variation = &"WoodTitle"
			count.add_theme_font_size_override("font_size", 16)
			count.add_theme_color_override("font_color", Color("#973d26"))
		row.tooltip_text = row.accessibility_name
		row.add_child(count)
		list.add_child(row)
