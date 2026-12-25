extends Node

## 말하는 동안만 원화 위에 붙는다. 이동·충돌 기준과 SpriteFrames 재생 시간은 바꾸지 않는다.
enum Kind { TALK, ELDER, WAVE, SCRATCH, GRANDMA, SEONGHO, EUNJU }
const PERIOD := 4.8
var _body: Node2D
var _kind: Kind
var _original: Material
var _shader := ShaderMaterial.new()
var _seconds := 0.0
var _origin: Vector2

static func begin(body: Node2D, kind := Kind.TALK) -> Node:
	var motion = new()
	motion._body = body
	motion._kind = kind
	body.add_child(motion)
	return motion

func _ready() -> void:
	_original = _body.material
	_shader.shader = preload("res://features/greeting/talk_motion.gdshader")
	_shader.set_shader_parameter("kind", _kind)
	_body.material = _shader
	if _body is Sprite2D:
		_origin = _body.get_rect().position
	elif _body is AnimatedSprite2D:
		var frame: Texture2D = _body.sprite_frames.get_frame_texture(_body.animation, _body.frame)
		_origin = _body.offset - (frame.get_size() * 0.5 if _body.centered else Vector2.ZERO)
	_shader.set_shader_parameter("origin", _origin)
	if _kind in [Kind.SEONGHO, Kind.EUNJU]:
		_shader.set_shader_parameter("blink_sheet", preload("res://assets/npcs/farm_couple_idle.png"))

func _process(delta: float) -> void:
	_seconds += delta
	var phase := fmod(_seconds, PERIOD) / PERIOD
	_shader.set_shader_parameter("phase", phase)
	if _kind in [Kind.SEONGHO, Kind.EUNJU]:
		_shader.set_shader_parameter("looking_ahead", _body.frame == 0)
	elif _kind == Kind.ELDER:
		# 세 번의 짧은 웃음 뒤 기존의 안경과 모자를 유지한 끄덕임.
		var frame := 1 if phase > 0.04 and phase < 0.09 else 0
		var pose := &"idle"
		if phase >= 0.19 and phase < 0.36:
			frame = int((phase - 0.19) * 4.0 / 0.17)
			pose = &"action"
		var frames: SpriteFrames = _body.get_parent().pose_frames
		_body.texture = frames.get_frame_texture(pose, frame)
	elif _kind in [Kind.WAVE, Kind.SCRATCH]:
		var poses: SpriteFrames = _body.get_parent().pose_frames
		# 첫 인사에서만 팔을 들고, 그 뒤에는 대기 중 눈만 깜박인다.
		if _seconds >= 0.08 and _seconds < 1.64:
			var step := int((_seconds - 0.08) / 0.195)
			_body.texture = poses.get_frame_texture(&"gesture", [0, 1, 2, 1, 2, 1, 2, 0][step])
		else:
			var blink := phase >= 0.21 and phase < 0.24
			_body.texture = poses.get_frame_texture(&"idle", 1 if blink else 0)

func finish() -> void:
	set_process(false)
	if _body.material == _shader:
		_body.material = _original
	if _kind in [Kind.WAVE, Kind.SCRATCH]:
		_body.texture = _body.get_parent().pose_frames.get_frame_texture(&"idle", 0)
	queue_free()
