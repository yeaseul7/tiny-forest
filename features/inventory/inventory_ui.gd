extends Control

const Categories := preload("res://config/item_categories.gd")
const UiScale = preload("res://features/ui/ui_scale.gd")
const ItemTooltip = preload("res://features/inventory/item_tooltip.gd")
const Inventory = preload("res://features/inventory/inventory.gd")
const Slot = preload("res://features/inventory/inventory_slot.gd")
const SLOT_SCENE := preload("res://features/inventory/inventory_slot.tscn")
const FRAME := preload("res://assets/ui/bag_frame.png")

@export var png_skin: Theme = preload("res://assets/ui/farm_theme.tres"):
	set(value):
		png_skin = value
		if is_node_ready():
			_apply_skin()

var inventory: RefCounted
var player: Node2D
@onready var panel: NinePatchRect = $InventoryPanel
@onready var skills_panel: NinePatchRect = $SkillsPanel
@onready var quick_bar: GridContainer = %QuickSlots
var quick_slots: Array[Slot] = []
var bag_slots: Array[Slot] = []
var _assigning := false
var _bag_cursor := -1
var _preview_quick := -1
var _gift_ids := PackedStringArray()
var _gift_done := Callable()
var _gift_quick := -1
var _last_equipped := -1
var _window_size := Vector2i.ZERO

func _ready() -> void:
	resized.connect(_fit_layout)
	$RecipePopup.confirmed.connect(_finish_level_recipe)
	%FieldShortcuts.minimum_size_changed.connect(_fit_field_shortcuts, CONNECT_DEFERRED)
	%PlacementPanel.visibility_changed.connect(_fit_field_shortcuts, CONNECT_DEFERRED)
	%PlacementPanel.get_node("Plaque").item_rect_changed.connect(_fit_field_shortcuts, CONNECT_DEFERRED)
	for button: Button in [%EditButton, %SkillsButton]:
		var hint: Label = button.get_node("Hint")
		button.mouse_entered.connect(hint.show)
		button.mouse_exited.connect(hint.hide)
		button.visibility_changed.connect(hint.hide)
	quick_bar.columns = Inventory.SLOT_COUNT
	for index in quick_bar.columns:
		quick_slots.append(_add_slot(quick_bar, true, index))
	%BagTabs.filter_changed.connect(_filter_bag)
	%Skills.category_changed.connect(_refresh_skills)
	%SkillsButton.pressed.connect(_set_modal.bind(skills_panel))
	%SkillTip.pressed.connect(_set_modal.bind(skills_panel))
	%SkillsClose.pressed.connect(_set_modal.bind(null))
	%BagHeader.get_node("%Title").text = "인벤토리"
	var close: Button = %BagHeader.get_node("%Close")
	close.accessibility_name = "인벤토리 닫기 (Esc)"
	close.tooltip_text = close.accessibility_name
	%Assign.pressed.connect(_toggle_assignment)
	close.pressed.connect(set_inventory_open.bind(false))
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
	skills_panel.texture = panel.texture
	var tint_role := &"inventory_panel_tint"
	panel.self_modulate = png_skin.get_color(tint_role, &"FarmUI") if png_skin != null and png_skin.has_color(tint_role, &"FarmUI") else Color.WHITE
	if inventory != null:
		_refresh()

func _add_slot(parent: Container, quick: bool, index: int) -> Slot:
	var slot: Slot = SLOT_SCENE.instantiate()
	slot.name = "Slot%d" % (index + 1)
	parent.add_child(slot)
	slot.setup(self, quick, index, true)
	if not quick:
		slot.discard_requested.connect(_open_discard_menu.bind(slot))
	return slot

func configure(model: RefCounted, actor: Node2D) -> void:
	$DiscardMenu.hide()
	if inventory != null:
		inventory.changed.disconnect(_refresh)
		inventory.request_rewards_changed.disconnect(_refresh_skills)
		inventory.progression.changed.disconnect(_refresh_skills)
		inventory.progression.level_up.disconnect(_celebrate_skill)
		inventory.progression.level_recipe_learned.disconnect(_show_level_recipe)
		inventory.progression.xp_gained.disconnect(_show_skill_xp)
	inventory = model
	%BagGrid.columns = inventory.BAG_COLUMNS
	%BagTabs.configure(%BagHeader.get_node("Padding/Row"), Categories.BAG)
	player = actor
	inventory.changed.connect(_refresh)
	inventory.request_rewards_changed.connect(_refresh_skills)
	inventory.progression.changed.connect(_refresh_skills)
	inventory.progression.level_up.connect(_celebrate_skill)
	inventory.progression.level_recipe_learned.connect(_show_level_recipe)
	inventory.progression.xp_gained.connect(_show_skill_xp)
	_refresh()
	_refresh_skills()

func choosing_gift() -> bool:
	return _gift_done.is_valid()

func can_offer(id: String) -> bool:
	return not choosing_gift() or id in _gift_ids

func pick_gift(ids: PackedStringArray, done: Callable) -> void:
	_gift_ids = ids
	_gift_done = done
	_gift_quick = -1
	%BagHeader.get_node("%Title").text = "선물 고르기" if not ids.is_empty() else "선물할 물건이 없어요. 빈손으로도 괜찮아요."
	$FieldHUD.hide()
	set_inventory_open(true)
	if not ids.is_empty():
		var quick: int = inventory.quick_index(ids[0])
		choose(quick_slots[quick] if quick >= 0 else bag_slots[inventory.bag_index(ids[0])])
		if _bag_cursor >= 0:
			%BagGrid.get_parent().ensure_control_visible(bag_slots[_bag_cursor])

func _finish_gift(id: String) -> void:
	var done := _gift_done
	_gift_done = Callable()
	_gift_ids.clear()
	_gift_quick = -1
	%BagHeader.get_node("%Title").text = "인벤토리"
	%Assign.disabled = false
	$FieldHUD.show()
	_set_modal(null)
	done.call(id)

func set_inventory_open(open: bool) -> void:
	if not open and choosing_gift():
		_finish_gift("")
		return
	_set_modal(panel if open else null)

func _set_modal(target: Control) -> void:
	$DiscardMenu.hide()
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	var unread: Array = inventory.progression.unread_levels.keys()
	player.inventory_open = target != null
	# 가방과 숙련도 사이를 오갈 때는 다음 창을 먼저 열어 필드 HUD가 중간에 복귀하지 않게 한다.
	if target != null:
		$FieldHUD/FarmingXP.dismiss()
		target.show()
	for window: Control in [panel, skills_panel]:
		if window != target:
			window.hide()
	$Dimmer.visible = target != null
	%QuickSlotFrame.visible = target == null
	player.get_node("Tilling").update_target()
	_bag_cursor = -1
	_preview_quick = -1
	_assigning = false
	if target != null:
		player.get_node("Tilling").cancel()
	%BagTabs.select(Categories.ALL, false)
	%BagTabs.visible = not choosing_gift()
	var mount: Control = %EquipMount if panel.visible else %FieldMount
	if quick_bar.get_parent() != mount:
		quick_bar.reparent(mount, false)
		quick_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quick_bar.visible = not skills_panel.visible
	_fit_layout()
	if skills_panel.visible:
		%Skills.open_to("" if unread.is_empty() else unread.back())
	_refresh_skills()
	_refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and inventory != null and is_node_ready():
		_refresh()
		if skills_panel.visible:
			%Skills.refresh(inventory)

func _filter_bag() -> void:
	_bag_cursor = -1
	_preview_quick = -1
	if not %BagTabs.is_filtered():
		%BagGrid.get_parent().scroll_vertical = 0
		_refresh()
		return
	for slot in bag_slots:
		if slot.visible and %BagTabs.matches(inventory.catalog.get(slot.item_id)):
			_bag_cursor = slot.index
			%BagGrid.get_parent().ensure_control_visible(slot)
			break
	# 퀵슬롯에만 있는 물건을 살펴봐도 실제 장비를 바꾸지 않는다.
	if _bag_cursor < 0:
		for slot in quick_slots:
			if %BagTabs.matches(inventory.catalog.get(slot.item_id)):
				_preview_quick = slot.index
				break
	_refresh()

func _refresh() -> void:
	while bag_slots.size() < inventory.bag_size():
		bag_slots.append(_add_slot(%BagGrid, false, bag_slots.size()))
	if panel.visible:
		_fit_layout()
	if $DiscardMenu.visible and not $DiscardMenu.matches_stack():
		$DiscardMenu.hide()
	%BagFullNotice.hide()
	for slot in bag_slots:
		slot.visible = slot.index < inventory.bag_size()
		var id: String = inventory.bag_item(slot.index)
		slot.refresh(id, inventory.catalog.get(id), inventory.store.count_at(inventory.SLOT_COUNT + slot.index), slot.index == _bag_cursor)
	for slot in quick_slots:
		var id: String = inventory.slot_item(slot.index)
		slot.refresh(id, inventory.catalog.get(id), inventory.store.count_at(slot.index), slot.index == _quick_index())
	if panel.visible:
		if %BagTabs.is_filtered():
			var items := {}
			for slot in bag_slots + quick_slots:
				if slot.visible and not slot.item_id.is_empty():
					items[slot.item_id] = inventory.catalog[slot.item_id]
			%BagTabs.update_subgroups(items.values())
		_refresh_detail()
	_refresh_conversion()
	_refresh_filter()
	if _last_equipped >= 0 and _last_equipped != inventory.selected_slot:
		quick_slots[inventory.selected_slot].flash()
	_last_equipped = inventory.selected_slot

func _refresh_filter() -> void:
	var active: bool = panel.visible and not choosing_gift() and %BagTabs.is_filtered()
	var found := false
	for slot in bag_slots + quick_slots:
		var match_slot: bool = not active or %BagTabs.matches(inventory.catalog.get(slot.item_id))
		slot.modulate.a = 1.0 if match_slot or slot.item_id.is_empty() else 0.38
		found = found or match_slot
	%NoMatch.visible = active and not found
	%Detail.visible = not %NoMatch.visible

func _quick_index() -> int:
	if choosing_gift():
		return _gift_quick
	return _preview_quick if _preview_quick >= 0 else inventory.selected_slot

func _detail_id() -> String:
	if _bag_cursor >= 0:
		return inventory.bag_item(_bag_cursor)
	var index := _quick_index()
	return inventory.slot_item(index) if index >= 0 else ""

func _refresh_detail() -> void:
	_assigning = false
	var quick := _bag_cursor < 0
	var id := _detail_id()
	var item: Resource = inventory.catalog.get(id)
	%ItemTitle.text = tr(item.display_name) if item else ""
	%ItemIcon.texture = item.icon if item else null
	%ItemIcon.get_parent().visible = item != null
	%Detail.get_node("Divider").visible = item != null
	%Owned.text = tr("보유 %d개") % inventory.quantity(id) if item else ""
	%Owned.visible = item != null
	%Assign.visible = item != null
	%Assign.text = tr("퀵슬롯 해제") if quick else tr("퀵슬롯 등록")
	if choosing_gift():
		%Assign.visible = true
		%Assign.disabled = not can_offer(id)
		%Assign.text = tr("1개 선물하기")
		if item == null:
			%ItemTitle.text = tr("선물 고르기")
	%ItemTitle.tooltip_text = %ItemTitle.text
	for child in %Stats.get_children():
		child.free()
	%Stats.scroll_vertical = 0
	if item == null:
		return
	var stats := ItemTooltip.new("", item, null, ItemTooltip.Context.BAG)
	var unlock: String = inventory.unlock_label(id)
	if not unlock.is_empty():
		stats.add_theme_constant_override("separation", 1)
		var row := stats.add_stat(null, tr("해금 조건"), unlock)
		stats.move_child(row, 0)
	%Stats.add_child(stats)

func _toggle_assignment() -> void:
	if choosing_gift():
		var id := _detail_id()
		if id in _gift_ids:
			_finish_gift(id)
		return
	if _bag_cursor < 0:
		unregister(quick_slots[_quick_index()])
		return
	_assigning = not _assigning
	%Assign.text = tr("등록할 칸 선택") if _assigning else tr("퀵슬롯 등록")

func _refresh_conversion() -> void:
	var item: Resource = inventory.catalog.get(_detail_id())
	if choosing_gift() or (item != null and item.stamina_gain > 0):
		%ConvertItem.show()
		%ConvertItem.disabled = not choosing_gift() and player.stamina.current >= player.stamina.MAXIMUM
		%ConvertItem.text = tr("돌아가기") if choosing_gift() else tr("먹기")
		%ConvertItem.tooltip_text = tr("체력이 가득 찼어요.") if %ConvertItem.disabled else %ConvertItem.text
		return
	var conversion: Dictionary = inventory.bag_conversion(_bag_cursor)
	%ConvertItem.visible = not conversion.is_empty()
	if not %ConvertItem.visible:
		return
	%ConvertItem.text = conversion.title
	%ConvertItem.disabled = not conversion.enabled
	if conversion.count < conversion.required_count:
		%ConvertItem.tooltip_text = tr("필요 수량 · %d / %d") % [conversion.count, conversion.required_count]
	elif not conversion.enabled:
		%ConvertItem.tooltip_text = tr("가방에 전부 담을 공간이 필요해요.")
	else:
		%ConvertItem.tooltip_text = conversion.title

func _convert_selected() -> void:
	if choosing_gift():
		_finish_gift("")
		return
	if inventory.eat(_detail_id(), player.stamina):
		_refresh()
		return
	if _bag_cursor < 0:
		return
	var conversion: Dictionary = inventory.bag_conversion(_bag_cursor)
	if conversion.is_empty() or not conversion.enabled:
		return
	inventory.apply_bag_conversion(_bag_cursor, conversion.action)

func choose(slot: Slot) -> void:
	_preview_quick = -1
	if _assigning and slot.quick and panel.visible:
		_shortcut(slot.index)
		return
	if panel.visible and not slot.item_id.is_empty():
		$SelectionSound.play()
	if choosing_gift():
		_gift_quick = slot.index if slot.quick else -1
		_bag_cursor = -1 if slot.quick else slot.index
	elif slot.quick:
		_bag_cursor = -1
		inventory.select_slot(slot.index)
	else:
		_bag_cursor = slot.index
	_refresh()
	slot.flash()

func _open_discard_menu(slot: Slot) -> void:
	if choosing_gift():
		return
	choose(slot)
	$DiscardMenu.open(inventory, slot, $FieldHUD.get_global_rect())

func unregister(slot: Slot) -> void:
	if choosing_gift():
		return
	if not slot.item_id.is_empty():
		_preview_quick = -1
		if inventory.assign_slot(slot.index, ""):
			slot.flash()
		else:
			%BagFullNotice.show()

func move_item(source: Slot, target: Slot) -> void:
	if not panel.visible or source.item_id.is_empty():
		return
	_preview_quick = -1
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
	if choosing_gift():
		choose(quick_slots[slot_index])
		return
	_preview_quick = -1
	var hovered := get_viewport().gui_get_hovered_control() as Slot
	var id := ""
	if panel.visible:
		if _bag_cursor >= 0:
			id = inventory.bag_item(_bag_cursor)
		elif hovered != null and not hovered.quick:
			id = hovered.item_id
	if id.is_empty():
		inventory.select_slot(slot_index)
		if panel.visible and not inventory.slot_item(slot_index).is_empty():
			$SelectionSound.play()
	else:
		var source := _bag_cursor if _bag_cursor >= 0 else hovered.index
		var select_target := _assigning
		if inventory.assign_slot(slot_index, id, source):
			_bag_cursor = -1
			if select_target:
				inventory.select_slot(slot_index)
			_refresh()
			quick_slots[slot_index].flash()
		else:
			%BagFullNotice.show()

func _input(event: InputEvent) -> void:
	if $RecipePopup.is_visible_in_tree():
		$RecipePopup.handle_input(event)
		return
	if inventory == null or not is_visible_in_tree() or player.placement.editing or player.storage_open or player.shop_open or player.crafting_open or event.is_echo():
		return
	if $DiscardMenu.visible:
		if event.is_action_pressed("cancel_work"):
			$DiscardMenu.hide()
			get_viewport().set_input_as_handled()
		return
	if choosing_gift() and event.is_action_pressed("skills_toggle"):
		get_viewport().set_input_as_handled()
		return
	if panel.visible and (event.is_action_pressed("ui_accept") or event.is_action_pressed("use_tool")):
		var focus := get_viewport().gui_get_focus_owner()
		if %NoMatch.visible or (focus != null and (%BagTabs.is_ancestor_of(focus) or focus == %BagTabs.filter_menu)):
			return
		if choosing_gift():
			_toggle_assignment()
			get_viewport().set_input_as_handled()
			return
		var item: Resource = inventory.catalog.get(_detail_id())
		if item != null and item.stamina_gain > 0:
			_convert_selected()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("inventory_toggle"):
		set_inventory_open(not panel.visible)
	elif event.is_action_pressed("skills_toggle"):
		_set_modal(null if skills_panel.visible else skills_panel)
	elif (panel.visible or skills_panel.visible) and event.is_action_pressed("cancel_work"):
		if not skills_panel.visible or not %Skills.close_detail():
			set_inventory_open(false)
	elif skills_panel.visible:
		if event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
			%Skills.turn_page(-1 if event.is_action_pressed("move_left") else 1)
		elif event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
			%Skills.change_category(-1 if event.is_action_pressed("move_up") else 1)
		else:
			return
	elif get_viewport().gui_is_dragging():
		return
	else:
		for index in quick_slots.size():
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

func _process(_delta: float) -> void:
	# 같은 종횡비로 창을 줄이면 논리 뷰포트의 resized 신호가 생략될 수 있다.
	if get_window().size != _window_size:
		_fit_layout()

var _ui_scale := 1.0

func set_ui_scale(value: float) -> void:
	_ui_scale = value
	_fit_layout()

func _fit_layout() -> void:
	if not is_node_ready() or inventory == null:
		return
	# 정수 배율에서 창이 기본 해상도보다 작으면 논리 뷰포트 일부가 잘린다.
	if _window_size != get_window().size:
		$DiscardMenu.hide()
	_window_size = get_window().size
	var window_rect := Rect2(Vector2.ZERO, _window_size)
	var visible_area := get_global_rect().intersection(get_viewport().get_final_transform().affine_inverse() * window_rect)
	$FieldHUD.global_position = visible_area.position
	$FieldHUD.scale = Vector2.ONE * _ui_scale
	$FieldHUD.size = (visible_area.size / _ui_scale).floor()
	UiScale.center($RecipePopup/Frame, visible_area, _ui_scale)
	# 작은 화면은 밭과 퀵슬롯 사이에 두 줄 안내가 들어갈 공간이 부족하다.
	%QuickSlotFrame.get_node("FirstFarmHint").fit_panel($FieldHUD.size.y < 408)
	$FieldHUD/RequestCorner.offset_right = minf(230, floorf($FieldHUD.size.x * 0.48))
	_fit_field_shortcuts()
	if not (panel.visible or skills_panel.visible):
		return
	var center := visible_area.get_center()
	if skills_panel.visible:
		var zoom := minf(_ui_scale, minf(visible_area.size.x * 0.89 / 392, visible_area.size.y * 0.85 / 280))
		var width := minf(488, floorf(visible_area.size.x / zoom * 0.445) * 2)
		skills_panel.size = Vector2(width, 280)
		skills_panel.scale = Vector2.ONE * zoom
		skills_panel.global_position = (center - skills_panel.size * zoom * 0.5).floor()
	else:
		var expanded: bool = inventory.bag_size() > inventory.BAG_COLUMNS * inventory.INITIAL_BAG_ROWS
		var zoom := UiScale.fit_panel(visible_area, Vector2(panel.size.x, 336), _ui_scale)
		panel.size.y = 396 if expanded and 396 * zoom <= visible_area.size.y - 12 else 336
		panel.scale = Vector2.ONE * zoom
		panel.global_position = (center - panel.size * zoom * 0.5).floor()

func _fit_field_shortcuts() -> void:
	if not is_node_ready():
		return
	var dock: PanelContainer = %FieldShortcuts
	var dock_size := dock.get_combined_minimum_size().ceil()
	var corner: Vector2 = $FieldHUD.size - Vector2(7, 6)
	var left: float = corner.x - dock_size.x
	var frame: Control = %QuickSlotFrame
	if left < frame.get_rect().end.x + 6:
		corner.y = frame.position.y - 6
		if %PlacementPanel.is_visible_in_tree():
			var guide := %PlacementPanel.get_node("Plaque") as Control
			var guide_rect := guide.get_global_rect()
			if $FieldHUD.global_position.x + left < guide_rect.end.x + 6:
				corner.y = minf(corner.y, guide_rect.position.y - $FieldHUD.global_position.y - 6)
	dock.size = dock_size
	dock.position = (corner - dock_size).floor()

func _refresh_skills() -> void:
	var progress = inventory.progression
	if skills_panel.visible:
		%Skills.refresh(inventory)
		var selected: String = %Skills.selected_id
		progress.unread_levels.erase(selected)
	var has_unread_level: bool = not progress.unread_levels.is_empty()
	%SkillsButton.get_node("Unread").visible = has_unread_level
	if not has_unread_level:
		%SkillTip.hide()

func _show_skill_xp(skill: String, gain: int) -> void:
	if is_visible_in_tree() and not player.inventory_open and not player.interaction_blocked:
		var source: Vector2 = player.get_node("Tilling").completing_target
		if not source.is_finite() and player.placement != null:
			source = player.placement.placing_target
		if not source.is_finite():
			# 생활 시설은 작업 게이지 없이 바라보는 칸에서 즉시 처리한다.
			source = player.grid.cell_center(player.occupied_cell() + player.facing)
		$FieldHUD/FarmingXP.present(player, inventory.progression, skill, gain, source)

func _celebrate_skill(id: String, level: int) -> void:
	if inventory.progression.unread_levels.has(id):
		%SkillTip.celebrate(inventory.progression.skills[id], level)

func _show_level_recipe(recipe: Resource) -> void:
	# 승급은 작업 완료 도중 발생하므로 작업을 취소하지 않고 입력만 잠근다.
	player.inventory_open = true
	$RecipePopup.present(inventory, recipe)

func _finish_level_recipe() -> void:
	player.inventory_open = panel.visible or skills_panel.visible
