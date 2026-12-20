extends Container

signal category_chosen(kind: Variant)

func configure(categories: Dictionary, style: StringName = &"CategoryTab") -> void:
	for kind in categories:
		var tab := Button.new()
		tab.theme_type_variation = style
		tab.custom_minimum_size = Vector2(0, 20)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.text = categories[kind]
		tab.toggle_mode = true
		tab.set_meta("kind", kind)
		tab.pressed.connect(category_chosen.emit.bind(kind))
		add_child(tab)

func select(kind: Variant) -> void:
	for tab: Button in get_children():
		tab.set_pressed_no_signal(tab.get_meta("kind") == kind)
