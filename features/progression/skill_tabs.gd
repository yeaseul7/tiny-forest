extends HBoxContainer

signal chosen(id: String)

func present(progress: RefCounted, selected: String, compact: bool) -> void:
	for skill: Resource in progress.skills.values():
		var tab := get_node_or_null(NodePath(skill.id)) as Button
		if tab == null:
			tab = Button.new()
			tab.name = skill.id
			tab.theme_type_variation = &"CategoryTab"
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.toggle_mode = true
			tab.custom_minimum_size = Vector2(0, 20)
			tab.add_theme_constant_override("icon_max_width", 14)
			tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			tab.pressed.connect(chosen.emit.bind(skill.id))
			add_child(tab)
		tab.icon = skill.icon
		tab.accessibility_name = "%s  Lv.%d" % [tr(skill.title), progress.level(skill.id)]
		tab.text = tr(skill.title) if compact else tab.accessibility_name
		tab.set_pressed_no_signal(skill.id == selected)
