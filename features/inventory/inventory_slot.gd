extends Button

signal discard_requested

const ItemTooltip := preload("res://features/inventory/item_tooltip.gd")
const NORMAL := preload("res://assets/ui/slot.png")
const GOLD := preload("res://assets/ui/slot_gold.png")
const QUICK_SIZE_REDUCTION := 12

var controller: Control
var quick := false
var index := -1
var item_id := ""
var _thin_bag := false
var _pulse: Tween

func setup(ui: Control, is_quick: bool, slot_index: int, thin_bag := false) -> void:
	controller = ui
	quick = is_quick
	_thin_bag = thin_bag
	index = slot_index
	$Key.text = str((index + 1) % 10) if quick else ""
	$Key.visible = quick
	if quick:
		custom_minimum_size -= Vector2.ONE * QUICK_SIZE_REDUCTION
	else:
		$Icon.offset_left = 8
		$Icon.offset_right = -8
	pressed.connect(func(): controller.choose(self))
	mouse_entered.connect(_tint_socket.bind(Color(1.10, 1.08, 1.02)))
	mouse_exited.connect(_tint_socket.bind(Color.WHITE))
	gui_input.connect(_on_slot_input)

func refresh(id: String, item: Resource, quantity: int, selected: bool) -> void:
	item_id = id
	$Icon.texture = item.icon if item != null else null
	$Icon.modulate.a = 0.4 if _choosing_gift() and not controller.can_offer(id) else 1.0
	$Count.text = str(quantity) if item != null and (not quick or quantity > 1 or item.consumable or item.kind in [item.Kind.CROP, item.Kind.MATERIAL]) else ""
	var role := &"slot_selected" if selected else &"slot_normal"
	var texture: Texture2D = controller.skin_texture(role, null)
	$Socket.texture = texture if texture != null else (GOLD if selected else NORMAL)
	var field: bool = quick and not controller.panel.visible
	var thin := field or (_thin_bag and texture == null)
	$Socket.visible = not thin
	$ThinSocket.visible = thin
	if field:
		$ThinSocket.theme_type_variation = &"SelectedThinSlot" if selected else &"ThinSlot"
	elif thin:
		$ThinSocket.theme_type_variation = &"SelectedBagSlot" if selected else &"BagSlot"
	if quick:
		if not field and thin:
			$Key.theme_type_variation = &"SelectedBagQuickSlotNumber" if selected else &"BagQuickSlotNumber"
		else:
			$Key.theme_type_variation = &"SelectedQuickSlotNumber" if selected else &"QuickSlotNumber"
	if item == null:
		# 맨손은 필드에서 툴팁을 띄우지 않고, 가방에서는 등록 안내만 보인다.
		tooltip_text = ((tr("%d번 · 맨손") % int($Key.text)) if quick else tr("빈 소지품 칸")) if controller.panel.visible else ""
		return
	tooltip_text = tr(item.display_name)

func flash() -> void:
	if _pulse:
		_pulse.kill()
		$Socket.self_modulate = Color.WHITE
		$ThinSocket.self_modulate = Color.WHITE
	var surface: Control = $ThinSocket if $ThinSocket.visible else $Socket
	surface.self_modulate = Color(1.45, 1.33, 1.05)
	_pulse = create_tween()
	_pulse.tween_property(surface, "self_modulate", Color.WHITE, 0.18)

func _tint_socket(color: Color) -> void:
	$Socket.modulate = color
	$ThinSocket.modulate = color

func _choosing_gift() -> bool:
	return controller.has_method("choosing_gift") and controller.choosing_gift()

func _on_slot_input(event: InputEvent) -> void:
	if _choosing_gift() or not controller.panel.visible or not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if quick:
			controller.unregister(self)
		elif not item_id.is_empty():
			discard_requested.emit()
		accept_event()

func _get_drag_data(_position: Vector2) -> Variant:
	if _choosing_gift() or not controller.panel.visible or item_id.is_empty():
		return null
	var holder := Control.new()
	var preview := TextureRect.new()
	preview.texture = $Icon.texture
	preview.size = $Icon.size
	preview.position = -preview.size * 0.5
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
	if value.is_empty():
		return null
	var tip := ItemTooltip.new(value, controller.inventory.catalog.get(item_id))
	if controller.panel.visible:
		var hint := Label.new()
		hint.theme_type_variation = &"TooltipLabel"
		hint.text = tr("드래그로 등록 · 우클릭으로 해제") if quick else tr("1–9, 0 또는 드래그 · 퀵슬롯 등록\n우클릭 · 폐기 메뉴")
		if controller.has_method("slot_hint"):
			hint.text = controller.slot_hint(self)
		tip.add_child(hint)
	return tip
