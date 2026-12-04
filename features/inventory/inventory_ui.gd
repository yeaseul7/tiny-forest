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
@onready var quick_bar: GridContainer = $QuickSlots
var quick_slots: Array[Slot] = []
var bag_slots: Array[Slot] = []
var _bag_cursor := -1
var _last_equipped := -1
var _window_size := Vector2i.ZERO

func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	for index in range(4):
		quick_slots.append(_add_slot(quick_bar, true, index))
	%InventoryTab.pressed.connect(_show_skills.bind(false))
	%SkillsTab.pressed.connect(_show_skills.bind(true))
	%Close.pressed.connect(set_inventory_open.bind(false))
	%ConvertItem.pressed.connect(_convert_selected)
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
	%BagGrid.columns = inventory.BAG_COLUMNS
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
	set_process(open)
	$Dimmer.visible = open
	$QuickSlotFrame.visible = not open
	player.inventory_open = open
	player.get_node("Tilling").update_target()
	_bag_cursor = -1
	if open:
		%SkillsTab.set_pressed_no_signal(false)
		%InventoryTab.set_pressed_no_signal(true)
		_show_skills(false)
		player.get_node("Tilling").cancel()
		quick_bar.reparent(%EquipMount, false)
		quick_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		quick_bar.reparent(self, false)
		quick_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		quick_bar.offset_left = -102
		quick_bar.offset_right = 102
		quick_bar.offset_top = -72
		quick_bar.offset_bottom = -12
	_refresh()

func _refresh() -> void:
	while bag_slots.size() < inventory.bag_size():
		bag_slots.append(_add_slot(%BagGrid, false, bag_slots.size()))
	if panel.visible:
		_fit_panel()
	var occupied := 0
	for slot in bag_slots:
		slot.visible = slot.index < inventory.bag_size()
		var id: String = inventory.bag_item(slot.index)
		if not id.is_empty():
			occupied += 1
		slot.refresh(id, inventory.catalog.get(id), inventory.store.count_at(inventory.SLOT_COUNT + slot.index), slot.index == _bag_cursor)
	%Capacity.text = "%d / %d칸" % [occupied, inventory.bag_size()]
	_refresh_conversion()
	for slot in quick_slots:
		var id: String = inventory.slot_item(slot.index)
		slot.refresh(id, inventory.catalog.get(id), inventory.store.count_at(slot.index), slot.index == inventory.selected_slot)
	if _last_equipped >= 0 and _last_equipped != inventory.selected_slot:
		quick_slots[inventory.selected_slot].flash()
	_last_equipped = inventory.selected_slot

func _refresh_conversion() -> void:
	var conversion: Dictionary = inventory.bag_conversion(_bag_cursor)
	%ConvertItem.visible = not conversion.is_empty() and inventory.progression.level(conversion.skill) >= conversion.required_level
	if not %ConvertItem.visible:
		return
	%ConvertItem.text = conversion.title
	%ConvertItem.disabled = not conversion.enabled
	if conversion.count < conversion.required_count:
		%ConvertItem.tooltip_text = "필요 수량 · %d / %d" % [conversion.count, conversion.required_count]
	elif not conversion.enabled:
		%ConvertItem.tooltip_text = "가방에 전부 담을 공간이 필요해요."
	else:
		%ConvertItem.tooltip_text = conversion.title

func _convert_selected() -> void:
	if _bag_cursor < 0:
		return
	var conversion: Dictionary = inventory.bag_conversion(_bag_cursor)
	if conversion.is_empty() or not conversion.enabled:
		return
	inventory.apply_bag_conversion(_bag_cursor, conversion.action)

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
		if inventory.assign_slot(slot.index, ""):
			slot.flash()
		else:
			%Capacity.text = "인벤토리 공간 부족"

func move_item(source: Slot, target: Slot) -> void:
	if not panel.visible or source.item_id.is_empty():
		return
	if target.quick:
		if source.quick:
			inventory.swap_quick_slots(source.index, target.index)
		else:
			_bag_cursor = -1
			inventory.assign_slot(target.index, source.item_id, source.index)
	else:
		_bag_cursor = target.index
		inventory.move_to_bag(source.item_id, target.index, source.index if source.quick else -1, source.index)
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
		var source := _bag_cursor if _bag_cursor >= 0 else hovered.index
		_bag_cursor = -1
		inventory.assign_slot(slot_index, id, source)
		quick_slots[slot_index].flash()

func _input(event: InputEvent) -> void:
	if inventory == null or player.storage_open or player.shop_open or player.pest_game_open or player.crafting_open or event.is_echo():
		return
	if event.is_action_pressed("inventory_toggle"):
		set_inventory_open(not panel.visible)
	elif panel.visible and event.is_action_pressed("cancel_work"):
		set_inventory_open(false)
	elif panel.visible and %Skills.visible:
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
			step = -%BagGrid.columns
		elif event.is_action_pressed("move_down"):
			step = %BagGrid.columns
		if step != 0:
			var index := 0 if _bag_cursor < 0 else clampi(_bag_cursor + step, 0, bag_slots.size() - 1)
			choose(bag_slots[index])
			%BagGrid.get_parent().ensure_control_visible(bag_slots[index])
		elif not event.is_action_pressed("use_tool"):
			return
	get_viewport().set_input_as_handled()

func _show_skills(on: bool) -> void:
	$InventoryPanel/BagPage.visible = not on
	%Skills.visible = on
	_fit_panel()
	if on:
		%Skills.refresh(inventory)
		%Skills.scroll_to_current.call_deferred()

func _process(_delta: float) -> void:
	# 같은 종횡비로 창을 줄이면 논리 뷰포트의 resized 신호가 생략될 수 있다.
	if get_window().size != _window_size:
		_fit_panel()

func _fit_panel() -> void:
	if not is_node_ready() or not panel.visible or inventory == null:
		return
	# 정수 배율에서 창이 기본 해상도보다 작으면 논리 뷰포트 일부가 잘린다.
	_window_size = get_window().size
	var window_rect := Rect2(Vector2.ZERO, _window_size)
	var visible_area := get_global_rect().intersection(get_viewport().get_final_transform().affine_inverse() * window_rect)
	var tab_height: float = -%SkillsTab.offset_top
	var center := visible_area.get_center()
	if %Skills.visible:
		var width := minf(752, floorf(visible_area.size.x * 0.44) * 2)
		var height := minf(500, floorf(visible_area.size.y * 0.425) * 2)
		panel.size = Vector2(width, height - tab_height)
		center.y += tab_height * 0.5
	else:
		var expanded: bool = inventory.bag_size() > inventory.BAG_COLUMNS * inventory.INITIAL_BAG_ROWS
		var has_conversion: bool = inventory.progression.level("logging") >= 2 or inventory.progression.level("foraging") >= 2
		var base_height := 196 if expanded else 169
		var footer := 36 if has_conversion else 0
		%BagGrid.get_parent().offset_bottom = -16 - footer
		var half_height := minf(base_height + footer * 0.5, floorf(visible_area.size.y * 0.5) - tab_height - 6)
		panel.size = Vector2(380, half_height * 2)
	panel.global_position = (center - panel.size * 0.5).floor()

func _refresh_skills() -> void:
	if panel.visible and %Skills.visible:
		%Skills.refresh(inventory)
