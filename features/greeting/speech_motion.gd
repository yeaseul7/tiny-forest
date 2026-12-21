extends Node

## 말하는 동안만 원화 위에 붙는다. 이동·충돌 기준과 SpriteFrames 재생 시간은 바꾸지 않는다.
enum Kind { TALK, ELDER, WAVE, SCRATCH, GRANDMA, SEONGHO, EUNJU }
const PERIOD := 4.8
var _body: Node2D
var _kind: Kind
var _original: Material
var _shader := ShaderMaterial.new()
var _seconds := 0.0
var _arm: Sprite2D
var _hand: Sprite2D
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
	# 정면 원화의 소매와 손을 어깨·팔꿈치 기준으로 분리해 움직인다.
	if _kind == Kind.WAVE:
		_arm = _piece(Rect2(24, 38, 14, 8), Vector2(35, 41))
	elif _kind == Kind.SCRATCH:
		_arm = _piece(Rect2(32, 36, 10, 16), Vector2(35, 39))
		_hand = _piece(Rect2(33, 50, 7, 15), Vector2(36, 51))

func _piece(region: Rect2, joint: Vector2) -> Sprite2D:
	var part := Sprite2D.new()
	var source := (_body as Sprite2D).texture as AtlasTexture
	part.texture = source.atlas
	part.region_enabled = true
	part.region_rect = Rect2(source.region.position + region.position, region.size)
	part.region_filter_clip_enabled = true
	part.centered = false
	part.offset = region.position - joint
	part.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	part.self_modulate = _body.self_modulate
	part.hide()
	_body.add_child(part)
	return part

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
	if _arm != null:
		var poses: SpriteFrames = _body.get_parent().pose_frames
		var blink := phase >= 0.21 and phase < 0.24
		_body.texture = poses.get_frame_texture(&"idle", 1 if blink else 0)
		_gesture(_seconds)

func _gesture(t: float) -> void:
	# 인사 동작은 한 번만 한다. 오래 열린 대화창에서는 호흡만 반복한다.
	var lift := smoothstep(0.08, 0.44, t) - smoothstep(1.25, 1.64, t)
	_arm.visible = lift > 0.0
	_shader.set_shader_parameter("raised", _arm.visible)
	if _hand != null:
		_hand.visible = _arm.visible
	if not _arm.visible:
		return
	var beat := sin((t - 0.44) * TAU / 0.41) * smoothstep(0.4, 0.55, t) * (1.0 - smoothstep(1.10, 1.28, t))
	if _kind == Kind.WAVE:
		_arm.position = _origin + Vector2(35, 41) + Vector2(3, -3) * lift
		_arm.rotation = lift * 1.88 + 0.38 * beat
	else:
		_arm.position = _origin + Vector2(35, 39)
		_arm.rotation = -2.58 * lift
		_hand.position = _arm.position + Vector2(1, 12).rotated(_arm.rotation)
		_hand.rotation = -3.70 * lift + beat * 0.18
		_hand.show_behind_parent = lift > 0.85

func finish() -> void:
	set_process(false)
	if _body.material == _shader:
		_body.material = _original
	for part in [_arm, _hand]:
		if part != null:
			part.hide()
			part.queue_free()
	queue_free()
