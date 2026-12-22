extends Container

signal filter_changed

const Categories := preload("res://config/item_categories.gd")
# 한 화면에 상품 7개까지 들어간다. 더 긴 목록에서만 세부 분류를 제공한다.
const SUBGROUP_MIN := 8
var category := Categories.ALL
var subgroup := ""
var filter_menu := MenuButton.new()
var _options: Array[String] = []

func configure(holder: Container, groups: Array, icons := {}) -> void:
	if filter_menu.get_parent() == null:
		filter_menu.name = "Subgroup"
		filter_menu.theme_type_variation = &"RecipeTab"
		filter_menu.focus_mode = Control.FOCUS_ALL
		filter_menu.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		filter_menu.custom_minimum_size = Vector2(0, 20)
		filter_menu.flat = false
		holder.add_child(filter_menu)
		holder.move_child(filter_menu, holder.get_node("Close").get_index())
		var popup := filter_menu.get_popup()
		popup.add_theme_stylebox_override("panel", get_theme_stylebox("panel", &"TooltipPanel"))
		popup.add_theme_color_override("font_color", get_theme_color("font_color", &"TooltipLabel"))
		popup.add_theme_constant_override("v_separation", 7)
		popup.add_theme_stylebox_override("hover", get_theme_stylebox("pressed", &"RecipeTab"))
		popup.add_theme_color_override("font_hover_color", get_theme_color("font_pressed_color", &"RecipeTab"))
		popup.index_pressed.connect(func(index: int): set_subgroup("" if index == 0 else _options[index - 1]))
	set_groups(groups, icons)

func set_groups(groups: Array, icons := {}) -> void:
	for old in get_children():
		remove_child(old)
		old.queue_free()
	for group: String in groups:
		var tab := Button.new()
		tab.theme_type_variation = &"RecipeTab" if icons.is_empty() else &"CraftTab"
		tab.custom_minimum_size = Vector2(0, 20 if icons.is_empty() else 26)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.text = group
		tab.icon = icons.get(group)
		tab.toggle_mode = true
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.pressed.connect(select.bind(group))
		add_child(tab)
	select(Categories.ALL, false)

func select(group: String, notify := true) -> void:
	category = group
	subgroup = ""
	for tab: Button in get_children():
		tab.set_pressed_no_signal(tab.text == category)
	update_subgroups([])
	if notify:
		filter_changed.emit()

# 선택한 세부 분류로 좁히기 전, 실제로 표시 가능한 품목만 센다.
func update_subgroups(items: Array) -> void:
	var count := 0
	var present := {}
	if is_filtered():
		for item: Resource in items:
			if item != null and Categories.group(item) == category:
				count += 1
				present[Categories.subgroup(item)] = true
	var options: Array[String] = []
	if count >= SUBGROUP_MIN and present.size() > 1:
		for sub: String in Categories.GROUPS[category]:
			if present.has(sub):
				options.append(sub)
	if subgroup not in options:
		subgroup = ""
	if _options != options:
		_options = options
		var popup := filter_menu.get_popup()
		popup.clear()
		popup.add_item(Categories.ALL)
		for sub in _options:
			popup.add_item(sub)
	filter_menu.visible = not options.is_empty()
	_update_caption()

func set_subgroup(value: String) -> void:
	if not value.is_empty() and value not in _options:
		return
	subgroup = value
	_update_caption()
	filter_changed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_caption()

func _update_caption() -> void:
	filter_menu.text = tr("세부 분류" if subgroup.is_empty() else subgroup) + " ▼"

func is_filtered() -> bool:
	return category != Categories.ALL

func matches(item: Resource) -> bool:
	return item != null and (not is_filtered() or Categories.group(item) == category) \
		and (subgroup.is_empty() or Categories.subgroup(item) == subgroup)

func set_busy(busy: bool) -> void:
	filter_menu.disabled = busy
	for button: Button in get_children():
		button.disabled = busy
