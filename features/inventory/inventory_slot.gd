extends Button

const NORMAL := preload("res://assets/ui/slot.png")
const GOLD := preload("res://assets/ui/slot_gold.png")
const PLAQUE := preload("res://assets/ui/nameplate.png")

var controller: Control
var quick := false
var index := -1
var item_id := ""
var _pulse: Tween

func setup(ui: Control, is_quick: bool, slot_index: int) -> void:
	controller = ui
	quick = is_quick
	index = slot_index
	$Key.text = str(index + 1) if quick else ""
	if not quick:
		$Icon.position.x = 8
	pressed.connect(func(): controller.choose(self))
	mouse_entered.connect(func(): $Socket.modulate = Color(1.10, 1.08, 1.02))
	mouse_exited.connect(func(): $Socket.modulate = Color.WHITE)
	gui_input.connect(_on_slot_input)

func refresh(id: String, item: Resource, quantity: int, selected: bool) -> void:
	item_id = id
	$Icon.texture = item.icon if item != null else null
	$Count.text = str(quantity) if item != null and (not quick or item.consumable or item.kind == item.Kind.CROP) else ""
	var role := &"slot_selected" if selected else &"slot_normal"
	$Socket.texture = controller.skin_texture(role, GOLD if selected else NORMAL)
	if quick:
		$Key.add_theme_color_override("font_color", Color("51321d") if selected else Color("ffedbd"))
		$Key.add_theme_color_override("font_shadow_color", Color("ffe6a0") if selected else Color("57321d"))
	if item == null:
		tooltip_text = ("%d번 · 맨손" % (index + 1)) if quick else ""
		return
	var info: PackedStringArray = [item.display_name]
	if not item.description.is_empty():
		info.append(item.description)
	elif item.crop != null:
		info.append("경작한 땅에 심는 %s 씨앗입니다." % item.crop.display_name)
	if item.crop != null:
		info.append("성장 기간  %d초" % item.crop.growth_seconds)
	if controller.panel.visible:
		info.append("우클릭으로 등록 해제" if quick else "1~4 키로 등록")
	tooltip_text = "\n".join(info)

func flash() -> void:
	if _pulse:
		_pulse.kill()
	$Socket.self_modulate = Color(1.45, 1.33, 1.05)
	_pulse = create_tween()
	_pulse.tween_property($Socket, "self_modulate", Color.WHITE, 0.18)

func _on_slot_input(event: InputEvent) -> void:
	if quick and controller.panel.visible and event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			controller.unregister(self)
			accept_event()

func _get_drag_data(_position: Vector2) -> Variant:
	if not controller.panel.visible or item_id.is_empty():
		return null
	var holder := Control.new()
	var preview := TextureRect.new()
	preview.texture = $Icon.texture
	preview.position = Vector2(-16, -16)
	preview.size = Vector2(32, 32)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.add_child(preview)
	set_drag_preview(holder)
	return {"source": self, "id": item_id}

func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	if not controller.panel.visible or not data is Dictionary:
		return false
	var source = data.get("source")
	if not source is Button or not is_instance_valid(source) or source.get_script() != get_script():
		return false
	return source.controller == controller and source != self and not source.item_id.is_empty() and source.item_id == data.get("id")

func _drop_data(position_in_slot: Vector2, data: Variant) -> void:
	if _can_drop_data(position_in_slot, data):
		controller.move_item(data.source, self)

func _make_custom_tooltip(value: String) -> Object:
	var tip := PanelContainer.new()
	var style := StyleBoxTexture.new()
	style.texture = PLAQUE
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_texture_margin(side, 6)
		style.set_content_margin(side, 9)
	tip.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 3)
	tip.add_child(lines)
	for line in value.split("\n"):
		var label := Label.new()
		var title := lines.get_child_count() == 0
		label.text = line
		label.add_theme_font_size_override("font_size", 14 if title else 11)
		label.add_theme_color_override("font_color", Color("ffe09b") if title else Color("fae8c5"))
		lines.add_child(label)
	return tip
