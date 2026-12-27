extends ColorRect

signal confirmed

var _refresh: Callable

func _ready() -> void:
	%RecipeConfirm.pressed.connect(_confirm)

func present(recipe: Resource) -> void:
	_refresh = %RecipeReward.present.bind(recipe, false)
	show()
	%RecipeReward.present(recipe)

func present_gift(item: Resource, count: int, waiting := 0) -> void:
	_refresh = %RecipeReward.present_gift.bind(item, count, false, waiting)
	show()
	%RecipeReward.present_gift(item, count, true, waiting)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and _refresh.is_valid():
		_refresh.call()

func handle_input(event: InputEvent) -> void:
	# 확인 버튼만 GUI로 전달하고 뒤쪽 화면의 클릭과 단축키는 막는다.
	if event is InputEventMouse and %RecipeConfirm.get_global_rect().has_point(event.position):
		return
	get_viewport().set_input_as_handled()
	if not event.is_echo() and (event.is_action_pressed("ui_accept") or event.is_action_pressed("use_tool")):
		_confirm()

func _confirm() -> void:
	hide()
	_refresh = Callable()
	confirmed.emit()
