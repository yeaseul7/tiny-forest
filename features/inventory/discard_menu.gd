extends Control

var inventory: RefCounted
var bag_index := -1
var item_id := ""
var stack_count := 0
var amount := 0

func _ready() -> void:
	%One.pressed.connect(_choose.bind(false))
	%Stack.pressed.connect(_choose.bind(true))
	%Cancel.pressed.connect(hide)
	%Discard.pressed.connect(_commit)

func open(model: RefCounted, slot: Control, bounds: Rect2) -> void:
	inventory = model
	bag_index = slot.index
	item_id = inventory.bag_item(bag_index)
	stack_count = inventory.store.count_at(inventory.SLOT_COUNT + bag_index)
	if item_id.is_empty():
		hide()
		return
	%Stack.visible = stack_count > 1
	$Menu.size.y = 66 if %Stack.visible else 39
	var ui_scale := slot.get_global_transform().x.length()
	$Menu.scale = Vector2.ONE * ui_scale
	$Confirm.scale = Vector2.ONE * ui_scale
	var menu_size: Vector2 = $Menu.size * ui_scale
	$Confirm.global_position = (bounds.get_center() - $Confirm.size * ui_scale / 2).floor()
	var source := slot.get_global_rect()
	var corner := Vector2(source.end.x + 2, source.position.y + 4)
	if corner.x + menu_size.x > bounds.end.x:
		corner.x = source.position.x - menu_size.x - 2
	$Menu.global_position = corner.clamp(bounds.position, (bounds.end - menu_size).max(bounds.position))
	$Shade.hide()
	$Confirm.hide()
	$Menu.show()
	show()
	_focus_choices(%One, %Stack if %Stack.visible else %One)

func matches_stack() -> bool:
	return inventory.bag_item(bag_index) == item_id and inventory.store.count_at(inventory.SLOT_COUNT + bag_index) == stack_count

func _choose(whole_stack: bool) -> void:
	if not matches_stack():
		hide()
		return
	amount = stack_count if whole_stack else 1
	var item: Resource = inventory.catalog[item_id]
	if not whole_stack and item.kind not in [item.Kind.TOOL, item.Kind.WORKBENCH]:
		_commit()
		return
	%Icon.texture = item.icon
	%Item.text = tr("%s %d개") % [tr(item.display_name), amount]
	%Question.text = tr("모두 폐기할까요?") if whole_stack else tr("폐기할까요?")
	%Discard.text = tr("%d개 폐기") % amount
	$Menu.hide()
	$Shade.show()
	$Confirm.show()
	_focus_choices(%Cancel, %Discard)

func _focus_choices(first: Button, second: Button) -> void:
	for button: Button in [first, second]:
		var other := button.get_path_to(second if button == first else first)
		button.focus_next = other
		button.focus_previous = other
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			button.set_focus_neighbor(side, other)
	first.grab_focus()

func _commit() -> void:
	hide()
	if matches_stack():
		inventory.discard_from_bag(bag_index, item_id, amount)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		hide()
