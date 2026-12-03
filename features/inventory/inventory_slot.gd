extends Button

const ItemTooltip := preload("res://features/inventory/item_tooltip.gd")
const NORMAL := preload("res://assets/ui/slot.png")
const GOLD := preload("res://assets/ui/slot_gold.png")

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
	$Key.visible = quick
	if quick:
		custom_minimum_size.y = 60
		$Socket.offset_top = 12
		$Icon.position.y += 12
		$Count.position.y += 12
	else:
		$Icon.position.x = 8
	pressed.connect(func(): controller.choose(self))
	mouse_entered.connect(func(): $Socket.modulate = Color(1.10, 1.08, 1.02))
	mouse_exited.connect(func(): $Socket.modulate = Color.WHITE)
	gui_input.connect(_on_slot_input)

func refresh(id: String, item: Resource, quantity: int, selected: bool) -> void:
	item_id = id
	$Icon.texture = item.icon if item != null else null
	$Count.text = str(quantity) if item != null and (not quick or quantity > 1 or item.consumable or item.kind in [item.Kind.CROP, item.Kind.MATERIAL]) else ""
	var role := &"slot_selected" if selected else &"slot_normal"
	$Socket.texture = controller.skin_texture(role, GOLD if selected else NORMAL)
	if quick:
		$Key.theme_type_variation = &"SelectedQuickKey" if selected else &"QuickKey"
	if item == null:
		tooltip_text = ("%d번 · 맨손" % (index + 1)) if quick else ("빈 소지품 칸" if controller.panel.visible else "")
		return
	tooltip_text = item.display_name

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
	if value.is_empty():
		return null
	var hands: Resource = controller.player.bare_hands_tool if quick and item_id.is_empty() else null
	var store: RefCounted = controller.inventory.store
	var stack_index: int = index if quick else index + controller.inventory.SLOT_COUNT
	if has_meta("bag"):
		store = controller.inventory.store if get_meta("bag") else controller.chest.store
		stack_index = index
	var tip := ItemTooltip.new(value, controller.inventory.catalog.get(item_id), hands, controller.inventory, true, store, stack_index)
	if controller.panel.visible:
		var hint := Label.new()
		hint.theme_type_variation = &"TooltipLabel"
		hint.text = "드래그로 등록 · 우클릭으로 해제" if quick else "소지품 선택 후 1–4 또는 드래그로 퀵슬롯 등록"
		if controller.has_method("slot_hint"):
			hint.text = controller.slot_hint(self)
		tip.add_child(hint)
	return tip
