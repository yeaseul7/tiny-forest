extends HBoxContainer

signal chosen(id: String)

func present(progress: RefCounted, selected: String) -> void:
	for skill: Resource in progress.skills.values():
		var tab := get_node_or_null(NodePath(skill.id)) as Button
		if tab == null:
			tab = Button.new()
			tab.name = skill.id
			tab.theme_type_variation = &"CategoryTab"
			tab.toggle_mode = true
			tab.custom_minimum_size = Vector2(96, 30)
			tab.add_theme_constant_override("icon_max_width", 18)
			tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			tab.pressed.connect(chosen.emit.bind(skill.id))
			add_child(tab)
		tab.icon = skill.icon
		tab.text = "%s  Lv.%d" % [tr(skill.title), progress.level(skill.id)]
		tab.set_pressed_no_signal(skill.id == selected)
