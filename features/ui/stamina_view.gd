extends Control

const Stamina := preload("res://features/player/stamina.gd")
@export var tired: Texture2D
@export var exhausted: Texture2D
@onready var _normal: Texture2D = %Face.texture
var _model: Stamina
var _fill: Tween
var _shake: Tween

func bind(model: Stamina) -> void:
	%Level.mouse_entered.connect($Hint.show)
	%Level.mouse_exited.connect($Hint.hide)
	_model = model
	model.changed.connect(_present)
	model.insufficient.connect(_warn)
	%Level.max_value = Stamina.MAXIMUM
	%Level.value = model.current
	_present(model.current)

func _present(value: float) -> void:
	var shown := floori(value)
	%Amount.text = tr("%d / %d") % [shown, Stamina.MAXIMUM]
	accessibility_name = tr("기력 %d / %d") % [shown, Stamina.MAXIMUM]
	%Face.texture = exhausted if shown <= 10 else tired if shown <= 30 else _normal
	if _fill:
		_fill.kill()
	_fill = create_tween()
	_fill.tween_property(%Level, "value", float(value), 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _warn() -> void:
	if not is_visible_in_tree():
		return
	if _shake:
		_shake.kill()
	_shake = create_tween()
	for x in [-1, 1, 0]:
		_shake.tween_property($Frame, "position:x", float(x), 0.04)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _model != null:
		_present(_model.current)
