extends Control

const UiScale := preload("res://features/ui/ui_scale.gd")
const Save := preload("res://game/game_save.gd")
var save_path := Save.DEFAULT_PATH
var legacy_calendar_path := Save.LEGACY_PATH
var _return_focus: Button
var _bounce: Tween
var _game_size := Vector2i.ZERO
@onready var _sprout := %Sprout as Sprite2D

func _ready() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		$Music.play()
	%Actions/Quit.visible = not OS.has_feature("web")
	if not OS.has_feature("web") and Save.has_progress(save_path, legacy_calendar_path):
		%Actions/Play.text = "이어하기"
	for button: Button in %Actions.get_children():
		button.gui_input.connect(_on_button_input.bind(button))
		button.mouse_exited.connect(_leave_button.bind(button))
		button.focus_exited.connect(_hide_sprout)
	%Actions/Play.pressed.connect(_start)
	%Actions/Settings.pressed.connect(_open.bind(true))
	%Actions/Help.pressed.connect(_open.bind(false))
	%Actions/Quit.pressed.connect($AudioShutdown.request_quit)
	$Controls/Popup.visibility_changed.connect(_popup_changed)
	$Controls.scale_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout, CONNECT_DEFERRED)
	%Actions.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	if OS.has_feature("web"):
		_game_size = get_window().content_scale_size
	_layout()
	if OS.has_feature("web"):
		var browser := JavaScriptBridge.get_interface("window")
		var loading: JavaScriptObject = browser.tinyForestLoading
		if loading != null:
			_reveal_web_title(loading)
			return
	%Actions/Play.grab_focus(true)

func _reveal_web_title(loading: JavaScriptObject) -> void:
	var state: JavaScriptObject = loading.state
	%Farm.resume_loading(state.time, int(state.previous), int(state.sky), state.weatherTime, state.duration)
	%Actions.modulate.a = 0.0
	%Actions.hide()
	# 타이틀이 실제로 그려진 후 로더를 걷어낸다.
	await RenderingServer.frame_post_draw
	loading.finish()
	%Actions.show()
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade.tween_property(%Actions, "modulate:a", 1.0, 0.3)
	await fade.finished
	if %Actions.is_visible_in_tree():
		%Actions/Play.grab_focus(true)

func _exit_tree() -> void:
	if _game_size != Vector2i.ZERO:
		get_window().content_scale_size = _game_size

func _layout() -> void:
	if not is_inside_tree():
		return
	# 임의 크기의 브라우저에서도 로더와 같은 정수 배율로 창 전체를 채운다.
	if _game_size != Vector2i.ZERO:
		var window := get_window()
		var ratio := Vector2(window.size) / Vector2(_game_size)
		var zoom_factor := maxi(1, floori(minf(ratio.x, ratio.y)))
		var logical := window.size / zoom_factor
		if window.content_scale_size != logical:
			window.content_scale_size = logical
	var area := UiScale.safe_area(get_viewport(), get_window())
	if not area.has_area():
		return
	# 움직이는 발과 참새까지 논리 해상도로 합성한 다음 한 번만 정수 확대한다.
	$Illustration.position = area.position
	$Illustration.size = area.size.ceil()
	%Farm.fit(Rect2(Vector2.ZERO, $Illustration.size))
	# 360px 높이에서도 버튼 40px과 하단 여백, 벤치와의 간격을 확보한다.
	var grass := roundf(area.size.y * 0.165)
	var actions := %Actions as HBoxContainer
	actions.size = actions.get_combined_minimum_size()
	var margin := roundf(area.size.y * 0.045)
	var zoom: float = minf($Controls.ui_zoom(area), (area.size.x - 16) / actions.size.x)
	zoom = minf(zoom, (grass - margin - 3) / actions.size.y)
	actions.scale = Vector2.ONE * zoom
	actions.position = Vector2(area.get_center().x - actions.size.x * zoom / 2,
			area.end.y - margin - actions.size.y * zoom).round()

func _on_button_input(event: InputEvent, button: Button) -> void:
	if not event is InputEventMouseMotion or _sprout.visible:
		return
	# 마우스와 키보드 모두 실제 포커스 하나로 강조를 표시한다.
	button.grab_focus()
	# 시작 판자에는 새싹이 원화에 포함되어 있다.
	if button == %Actions/Play:
		return
	if _sprout.get_parent() != button:
		_sprout.reparent(button, false)
	_sprout.position = Vector2(11, 0)
	_sprout.show()
	_bounce = create_tween().set_trans(Tween.TRANS_QUAD)
	_bounce.tween_method(_lift, -2.0, 5.0, 0.13).set_ease(Tween.EASE_OUT)
	_bounce.tween_method(_lift, 5.0, 0.0, 0.12).set_ease(Tween.EASE_IN)
	_bounce.tween_method(_lift, 0.0, 2.0, 0.08).set_ease(Tween.EASE_OUT)
	_bounce.tween_method(_lift, 2.0, 0.0, 0.09).set_ease(Tween.EASE_IN)

func _lift(height: float) -> void:
	_sprout.offset.y = -roundf(height)

func _leave_button(button: Button) -> void:
	if button.has_focus() and (_sprout.visible or button == %Actions/Play):
		# 포인터가 떠난 뒤 Enter가 보이지 않는 종료 선택을 실행하지 않도록 한다.
		%Actions/Play.grab_focus(true)
	_hide_sprout()

func _hide_sprout() -> void:
	if _bounce:
		_bounce.kill()
		_bounce = null
	_sprout.hide()
	_sprout.offset.y = 0

func _open(settings: bool) -> void:
	_return_focus = %Actions/Settings if settings else %Actions/Help
	$Controls.open_help(settings)

func _popup_changed() -> void:
	var opened: bool = $Controls/Popup.visible
	_hide_sprout()
	%Actions.visible = not opened
	%Farm.set_menu_open(opened)
	if not opened and _return_focus:
		_return_focus.grab_focus(true)

func _start() -> void:
	# 기존 농장 씬이 저장 복구와 첫날 여부를 한 곳에서 판정한다.
	var farm = load("res://game/main.tscn").instantiate()
	farm.save_path = save_path
	farm.legacy_calendar_path = legacy_calendar_path
	farm.get_node("HUD/Controls").settings_path = $Controls.settings_path
	get_tree().change_scene_to_node(farm)
