extends Sprite2D

@export var stride_frames: SpriteFrames
@export var stride_height := 105.0
@export var threshold_travel := 6.0
@export var mirror_second_front_step := false
var _walk := AnimatedSprite2D.new()

func _ready() -> void:
	_walk.sprite_frames = stride_frames
	_walk.centered = false
	_walk.offset = Vector2(-32, -106)
	_walk.scale = Vector2.ONE * stride_height / 103.0
	_walk.hide()
	add_child(_walk)

func walk(step: float, direction := Vector2.DOWN) -> void:
	var facing: StringName
	if absf(direction.x) > absf(direction.y):
		facing = &"left" if direction.x < 0 else &"right"
	else:
		facing = &"up" if direction.y < 0 else &"down"
	_walk.animation = facing
	_walk.frame = posmod(floori(step / TAU * 4), 4)
	# 두 번째 디딤만 반전한다. 발을 모은 프레임까지 뒤집으면 얼굴이 좌우로 깜빡인다.
	_walk.flip_h = mirror_second_front_step and facing == &"down" and _walk.frame == 2
	_walk.self_modulate = Color(self_modulate, 1)
	self_modulate.a = 0
	_walk.show()

func stand() -> void:
	_walk.hide()
	self_modulate.a = 1

func cross_threshold(outside: float, direction: Vector2) -> void:
	if outside >= 1.0:
		_walk.position.y = 0.0
		stand()
	else:
		walk(TAU * outside, direction)
		_walk.position.y = -roundf(threshold_travel * (1.0 - outside))
		_walk.visible = outside > 0.12
