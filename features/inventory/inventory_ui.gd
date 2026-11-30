extends Control

var inventory: RefCounted
var player: Node2D
var panel: PanelContainer
var _rows: VBoxContainer
var _money: Label
var _selected_name: Label
var _buttons: Array[Button] = []
var _icons: Array[TextureRect] = []
var _counts: Array[Label] = []
var _normal: StyleBoxFlat
var _highlight: StyleBoxFlat

func _box(fill: String, border: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(fill)
	style.border_color = Color(border)
	style.set_border_width_all(2)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style

func _label(text_value: String, size: int = 12) -> Label:
	var label := Label.new()
	label.text = text_value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("f7efd4"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_stylebox_override("normal", _normal)
	button.add_theme_stylebox_override("hover", _highlight)
	button.add_theme_stylebox_override("pressed", _highlight)
	button.add_theme_color_override("font_color", Color("f7efd4"))
	return button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_normal = _box("79563d", "bb914f")
	_highlight = _box("a67a50", "f0d797")
	var bar := HBoxContainer.new()
	bar.name = "QuickSlots"
	add_child(bar)
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = -86
	bar.offset_top = -50
	bar.offset_right = 86
	bar.offset_bottom = -10
	bar.add_theme_constant_override("separation", 4)
	for slot in range(4):
		var button := _button("")
		button.name = "Slot%d" % (slot + 1)
		button.custom_minimum_size = Vector2(40, 40)
		button.pressed.connect(_select_slot.bind(slot))
		bar.add_child(button)
		_buttons.append(button)
		var icon := TextureRect.new()
		icon.position = Vector2(4, 4)
		icon.size = Vector2(32, 32)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		_icons.append(icon)
		var number := _label(str(slot + 1), 10)
		number.position = Vector2(4, 0)
		button.add_child(number)
		var count := _label("", 11)
		count.position = Vector2(21, 23)
		count.add_theme_color_override("font_shadow_color", Color("3d4941"))
		count.add_theme_constant_override("shadow_offset_x", 1)
		count.add_theme_constant_override("shadow_offset_y", 1)
		button.add_child(count)
		_counts.append(count)
	_selected_name = _label("맨손")
	add_child(_selected_name)
	_selected_name.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_selected_name.offset_left = -86
	_selected_name.offset_top = -68
	_selected_name.offset_right = 86
	_selected_name.offset_bottom = -52
	_selected_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel = PanelContainer.new()
	panel.name = "InventoryPanel"
	panel.add_theme_stylebox_override("panel", _box("644b3a", "dcba72"))
	add_child(panel)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -360
	panel.offset_right = -16
	panel.offset_top = -108
	panel.offset_bottom = 108
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	var title := _label("가방", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_money = _label("0원")
	header.add_child(_money)
	var close := _button("닫기")
	close.pressed.connect(set_inventory_open.bind(false))
	header.add_child(close)
	content.add_child(_label("1–4 버튼: 등록   ·   해제: 슬롯에서 빼기", 11))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	content.add_child(_rows)
	content.add_child(_label("I / ESC 닫기   ·   등록해도 보유 수량은 유지됩니다.", 10))
	panel.hide()

func configure(model: RefCounted, actor: Node2D) -> void:
	inventory = model
	player = actor
	inventory.changed.connect(_refresh)
	_refresh()

func _select_slot(slot: int) -> void:
	inventory.select_slot(slot)

func _register(id: String, slot: int) -> void:
	inventory.assign_slot(slot, id)

func _unregister(id: String) -> void:
	for slot in range(4):
		if inventory.slot_item(slot) == id:
			inventory.assign_slot(slot, "")
			return

func set_inventory_open(open: bool) -> void:
	panel.visible = open
	player.inventory_open = open
	if open:
		player.get_node("Tilling").cancel()

func _refresh() -> void:
	for slot in range(4):
		var id: String = inventory.slot_item(slot)
		var item: Resource = inventory.catalog.get(id)
		_icons[slot].texture = item.icon if item != null else null
		_counts[slot].text = str(inventory.quantity(id)) if item != null and item.consumable else ""
		_buttons[slot].tooltip_text = item.display_name if item != null else "맨손"
		var style := _highlight if slot == inventory.selected_slot else _normal
		_buttons[slot].add_theme_stylebox_override("normal", style)
		_buttons[slot].add_theme_stylebox_override("hover", style if slot == inventory.selected_slot else _highlight)
	var selected: Resource = inventory.selected_item()
	_selected_name.text = selected.display_name if selected != null else "맨손"
	_money.text = "%d원" % inventory.money
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for id in inventory.catalog:
		if inventory.quantity(id) <= 0:
			continue
		var item: Resource = inventory.catalog[id]
		var row := HBoxContainer.new()
		row.name = "Row_" + id
		_rows.add_child(row)
		var icon := TextureRect.new()
		icon.texture = item.icon
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var name_label := _label("%s ×%d" % [item.display_name, inventory.quantity(id)])
		name_label.custom_minimum_size.x = 92
		row.add_child(name_label)
		for slot in range(4):
			var assign := _button(str(slot + 1))
			assign.name = "Assign%d" % (slot + 1)
			assign.custom_minimum_size.x = 25
			assign.pressed.connect(_register.bind(id, slot))
			row.add_child(assign)
		var remove := _button("해제")
		remove.name = "Unregister"
		remove.pressed.connect(_unregister.bind(id))
		row.add_child(remove)

func _unhandled_input(event: InputEvent) -> void:
	if inventory == null or event.is_echo():
		return
	for slot in range(4):
		if event.is_action_pressed("quick_slot_%d" % (slot + 1)):
			inventory.select_slot(slot)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("inventory_toggle"):
		set_inventory_open(not panel.visible)
		get_viewport().set_input_as_handled()
	elif panel.visible and event.is_action_pressed("cancel_work"):
		set_inventory_open(false)
		get_viewport().set_input_as_handled()
	elif panel.visible and event.is_action_pressed("use_tool"):
		get_viewport().set_input_as_handled()
