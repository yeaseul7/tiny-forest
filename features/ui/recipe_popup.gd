extends ColorRect

signal confirmed

var _inventory: RefCounted
var _recipe: Resource

func _ready() -> void:
	%RecipeConfirm.pressed.connect(_confirm)

func present(inventory: RefCounted, recipe: Resource) -> void:
	_inventory = inventory
	_recipe = recipe
	show()
	%RecipeReward.present(inventory, recipe)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible:
		%RecipeReward.present(_inventory, _recipe, false)

func handle_input(event: InputEvent) -> void:
	# 확인 버튼만 GUI로 전달하고 뒤쪽 화면의 클릭과 단축키는 막는다.
	if event is InputEventMouse and %RecipeConfirm.get_global_rect().has_point(event.position):
		return
	get_viewport().set_input_as_handled()
	if not event.is_echo() and (event.is_action_pressed("ui_accept") or event.is_action_pressed("use_tool")):
		_confirm()

func _confirm() -> void:
	hide()
	_inventory = null
	_recipe = null
	confirmed.emit()
