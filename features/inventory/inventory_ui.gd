extends Control

const Slot = preload("res://features/inventory/inventory_slot.gd")
const SLOT_SCENE := preload("res://features/inventory/inventory_slot.tscn")
const FRAME := preload("res://assets/ui/bag_frame.png")
const PLAQUE := preload("res://assets/ui/nameplate.png")

@export var png_skin: Theme = preload("res://assets/ui/farm_theme.tres"):
	set(value):
		png_skin = value
		if is_node_ready():
			_apply_skin()

var inventory: RefCounted
var player: Node2D
@onready var panel: NinePatchRect = $InventoryPanel
@onready var quick_bar: HBoxContainer = $QuickSlots
var quick_slots: Array[Slot] = []
var bag_slots: Array[Slot] = []
var _bag_cursor := -1
var _last_equipped := -1

func _ready() -> void:
	for index in range(4):
		quick_slots.append(_add_slot(quick_bar, true, index))
	%SkillsTab.toggled.connect(_show_skills)
	%Close.pressed.connect(set_inventory_open.bind(false))
	_apply_skin()

func skin_texture(role: StringName, fallback: Texture2D) -> Texture2D:
	if png_skin != null and png_skin.has_stylebox(role, &"FarmUI"):
		var style := png_skin.get_stylebox(role, &"FarmUI") as StyleBoxTexture
		if style != null and style.texture != null:
			return style.texture
	return fallback

func _apply_skin() -> void:
	panel.texture = skin_texture(&"inventory_panel", FRAME)
	$QuickSlotFrame.texture = skin_texture(&"quickslot_frame", PLAQUE)
	if inventory != null:
		_refresh()

func _add_slot(parent: Container, quick: bool, index: int) -> Slot:
	var slot: Slot = SLOT_SCENE.instantiate()
	slot.name = "Slot%d" % (index + 1)
	parent.add_child(slot)
	slot.setup(self, quick, index)
	return slot

func configure(model: RefCounted, actor: Node2D) -> void:
	if inventory != null:
		inventory.changed.disconnect(_refresh)
		inventory.progression.changed.disconnect(_refresh_skills)
	inventory = model
	player = actor
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh_skills)
	_refresh()

func set_inventory_open(open: bool) -> void:
	if panel.visible == open:
		return
	if not open and get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	panel.visible = open
	$Dimmer.visible = open
	$QuickSlotFrame.visible = not open
	player.inventory_open = open
	player.get_node("Tilling").update_target()
	_bag_cursor = -1
	if open:
		%SkillsTab.set_pressed_no_signal(false)
		_show_skills(false)
		player.get_node("Tilling").cancel()
		quick_bar.reparent(%EquipMount, false)
		quick_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		quick_bar.reparent(self, false)
		quick_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		quick_bar.offset_left = -102
		quick_bar.offset_right = 102
		quick_bar.offset_top = -60
		quick_bar.offset_bottom = -12
	quick_bar.add_theme_constant_override("separation", 6 if open else 4)
	_refresh()

func _refresh() -> void:
	while bag_slots.size() < inventory.bag_size():
		bag_slots.append(_add_slot(%BagGrid, false, bag_slots.size()))
	for slot in bag_slots:
		slot.visible = slot.index < inventory.bag_size()
		var id: String = inventory.bag_item(slot.index)
		slot.refresh(id, inventory.catalog.get(id), inventory.quantity(id), slot.index == _bag_cursor)
	for slot in quick_slots:
		var id: String = inventory.slot_item(slot.index)
		slot.refresh(id, inventory.catalog.get(id), inventory.quantity(id), slot.index == inventory.selected_slot)
	if _last_equipped >= 0 and _last_equipped != inventory.selected_slot:
		quick_slots[inventory.selected_slot].flash()
	_last_equipped = inventory.selected_slot

func choose(slot: Slot) -> void:
	if slot.quick:
		_bag_cursor = -1
		inventory.select_slot(slot.index)
	else:
		_bag_cursor = slot.index
	_refresh()
	slot.flash()

func unregister(slot: Slot) -> void:
	if not slot.item_id.is_empty():
		inventory.assign_slot(slot.index, "")
		slot.flash()

func move_item(source: Slot, target: Slot) -> void:
	if not panel.visible or source.item_id.is_empty():
		return
	if target.quick:
		if source.quick:
			inventory.swap_quick_slots(source.index, target.index)
		else:
			_bag_cursor = -1
			inventory.assign_slot(target.index, source.item_id)
	else:
		_bag_cursor = target.index
		inventory.move_to_bag(source.item_id, target.index, source.index if source.quick else -1)
	target.flash()

func _shortcut(slot_index: int) -> void:
	var hovered := get_viewport().gui_get_hovered_control() as Slot
	var id := ""
	if panel.visible:
		if _bag_cursor >= 0:
			id = inventory.bag_item(_bag_cursor)
		elif hovered != null and not hovered.quick:
			id = hovered.item_id
	if id.is_empty():
		inventory.select_slot(slot_index)
	else:
		_bag_cursor = -1
		inventory.assign_slot(slot_index, id)
		quick_slots[slot_index].flash()

func _input(event: InputEvent) -> void:
	if inventory == null or player.shop_open or player.pest_game_open or player.crafting_open or event.is_echo():
		return
	if event.is_action_pressed("inventory_toggle"):
		set_inventory_open(not panel.visible)
	elif panel.visible and event.is_action_pressed("cancel_work"):
		set_inventory_open(false)
	elif panel.visible and %SkillsScroll.visible:
		return
	elif get_viewport().gui_is_dragging():
		return
	else:
		for index in range(4):
			if event.is_action_pressed("quick_slot_%d" % (index + 1)):
				_shortcut(index)
				get_viewport().set_input_as_handled()
				return
		if not panel.visible:
			return
		var step := 0
		if event.is_action_pressed("move_left"):
			step = -1
		elif event.is_action_pressed("move_right"):
			step = 1
		elif event.is_action_pressed("move_up"):
			step = -4
		elif event.is_action_pressed("move_down"):
			step = 4
		if step != 0:
			var index := 0 if _bag_cursor < 0 else clampi(_bag_cursor + step, 0, bag_slots.size() - 1)
			choose(bag_slots[index])
			%BagGrid.get_parent().ensure_control_visible(bag_slots[index])
		elif not event.is_action_pressed("use_tool"):
			return
	get_viewport().set_input_as_handled()

func _show_skills(on: bool) -> void:
	for section in [%EquipMount, %BagGrid.get_parent(), $InventoryPanel/EquipmentTitle, $InventoryPanel/BagTitle]:
		section.visible = not on
	%SkillsScroll.visible = on
	%SkillsTab.text = "가방" if on else "숙련도"
	$InventoryPanel/Header/Title.text = "숙련도" if on else "가방"
	if on:
		%Skills.collapse()
		%SkillsScroll.scroll_vertical = 0
		%Skills.refresh(inventory)

func _refresh_skills() -> void:
	if panel.visible and %SkillsScroll.visible:
		%Skills.refresh(inventory)
