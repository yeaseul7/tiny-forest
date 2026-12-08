extends ColorRect

const Rhythm := preload("res://features/weeds/pull_rhythm.gd")
const Gauge := preload("res://features/ui/timing_gauge.gd")
const ROOTED := preload("res://assets/field_events/weed_pull_rooted.png")
const PULLED := preload("res://assets/field_events/weed_pull_pulled.png")

var rhythm := Rhythm.new()
var clock_usec: Callable = Time.get_ticks_usec
var _grid: RefCounted
var _player: Node2D
var _cell := Vector2i(-1, -1)
var _space_down := false
var _close_at := -1.0
var _key_up: StyleBoxFlat
var _key_down: StyleBoxFlat

func _ready() -> void:
	_key_up = %Keycap.get_theme_stylebox("normal", "QuickKey").duplicate()
	_key_up.border_width_bottom = 3
	_key_up.bg_color = Color("#f1dbb4")
	_key_down = _key_up.duplicate()
	_key_down.border_width_bottom = 1
	_key_down.bg_color = Color("#e0c092")
	get_window().focus_exited.connect(_on_focus_exited)
	set_process(false)
	set_process_input(false)

func configure(grid: RefCounted, player: Node2D) -> void:
	_grid = grid
	_player = player

func open(cell: Vector2i) -> void:
	if visible or _player.interaction_blocked or not _grid.events.has_weed(cell):
		return
	_cell = cell
	_player.weed_game_open = true
	_close_at = -1.0
	rhythm.start()
	%Gauge.success_zone = rhythm.zone
	%Art.texture = ROOTED
	_set_key(true)
	%Gauge.present(0.0, Gauge.Feedback.NORMAL)
	show()
	set_process(true)
	set_process_input(true)

func close() -> void:
	_player.weed_game_open = false
	set_process(false)
	set_process_input(false)
	hide()

func _on_focus_exited() -> void:
	if visible and not rhythm.complete:
		rhythm.reset_input()
		_set_key(false)

func _input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		return
	if not event is InputEventKey or (event.keycode != KEY_SPACE and event.physical_keycode != KEY_SPACE):
		return
	if _space_down == event.pressed:
		return
	_set_key(event.pressed)
	if event.pressed and not rhythm.complete:
		var now := _now()
		rhythm.tap(now)
		_update_result(now)

func _process(_delta: float) -> void:
	var now := _now()
	if rhythm.complete:
		if now >= _close_at:
			close()
		return
	if not _grid.events.has_weed(_cell):
		close()
		return
	rhythm.advance(now)
	_update_result(now)

func _update_result(now: float) -> void:
	if rhythm.complete:
		if not _grid.events.pull_weed(_cell):
			close()
			return
		_grid.tile_updated.emit(_cell)
		%Art.texture = PULLED
		%Gauge.present(rhythm.speed, Gauge.Feedback.SUCCESS)
		_close_at = now + 0.48
		return
	var state := Gauge.Feedback.NORMAL
	if now < rhythm.missed_until:
		state = Gauge.Feedback.FAILED
	elif rhythm.holding_since >= 0.0:
		state = Gauge.Feedback.ENTERED
	%Gauge.present(rhythm.speed, state)

func _now() -> float:
	return float(clock_usec.call()) / 1000000.0

func _set_key(pressed: bool) -> void:
	_space_down = pressed
	%Keycap.add_theme_stylebox_override("normal", _key_down if pressed else _key_up)
	%Keycap.offset_top = 2 if pressed else 0
