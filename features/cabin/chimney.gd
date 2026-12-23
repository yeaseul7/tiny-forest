extends Sprite2D

const Home := preload("res://features/cabin/home_build.gd")
const FRAMES := preload("res://assets/effects/field_motion/frames.tres")
var home: Home
var _puffs: Array[Sprite2D] = []
var _phase := 0.0

func _ready() -> void:
	texture = preload("res://assets/structures/starter_cabin/chimney.png")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scale = Vector2.ONE * 0.75
	for i in 3:
		var puff := Sprite2D.new()
		add_child(puff)
		_puffs.append(puff)
	_process(0)

func _process(delta: float) -> void:
	visible = home.finished and home.kitchen_side != 0
	var smoking := visible and home.is_heating()
	_phase = fmod(_phase + delta * 0.25, 1.0) if smoking else 0.0
	for i in _puffs.size():
		var puff := _puffs[i]
		puff.visible = smoking
		if smoking:
			var p := fmod(_phase + i / 3.0, 1.0)
			puff.texture = FRAMES.get_frame_texture(&"smoke", floori(p * 3))
			puff.position = Vector2(15 * p * p + 2 * sin(p * TAU), -6 - 32 * p).round()
			puff.modulate.a = smoothstep(0, 0.13, p) * (1 - smoothstep(0.5, 0.99, p)) * 0.94
