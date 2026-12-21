extends AnimatedSprite2D

const Speech := preload("res://features/greeting/speech_motion.gd")
var _motion: Node
var _ambient := false
var _look_time := 0.0

func speak(left: bool, ambient: bool) -> void:
	var turned := not ambient and animation in [&"left", &"right", &"up"]
	if not turned and animation not in [&"seated", &"window_tea", &"idle"]:
		return
	if _motion != null:
		_motion.finish()
	_ambient = ambient
	_motion = Speech.begin(self, Speech.Kind.SEONGHO if left else Speech.Kind.EUNJU)
	# 창가의 찻잔은 내려놓고, 평상에서는 말하는 동안 서로 눈을 맞춘다.
	speed_scale = 0.0
	if not turned and (animation != &"seated" or not ambient):
		frame = 0
	if not ambient:
		pause()

func _process(delta: float) -> void:
	if _motion == null or not _ambient or animation != &"seated":
		return
	_look_time += delta
	frame = 3 if _look_time >= 0.36 else (2 if _look_time >= 0.12 else 0)

func finish_speech(ambient: bool) -> void:
	if _motion == null or ambient != _ambient:
		return
	_motion.finish()
	_motion = null
	_look_time = 0.0
	speed_scale = 1.0
	if animation in [&"window_tea", &"seated", &"idle"]:
		frame = 0
