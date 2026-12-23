extends Node2D

const FRAMES := preload("res://assets/effects/field_motion/frames.tres")
var _parts: Array[Sprite2D] = []
var _time := 0.0
var _flower := Vector2.ZERO
var _tap := false

func setup(tap: bool, cell: Vector2i) -> void:
	name = "SiteMotion"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tap = tap
	_time = posmod(hash(cell), 80) / 20.0
	for i in 2:
		var part := Sprite2D.new()
		add_child(part)
		_parts.append(part)
	if tap:
		# 원화의 꼭지와 수액 한 방울을 분리한다. 통의 바닥은 설치 지점에 고정한다.
		_parts[0].region_rect = Rect2(0, 0, 20, 9)
		_parts[0].position = Vector2(0, -30.5)
		_parts[1].region_rect = Rect2(6, 9, 4, 3)
		for part in _parts:
			part.region_enabled = true
	else:
		z_index = 1

func refresh(site: Sprite2D, flower: Vector2) -> void:
	if _tap:
		site.region_enabled = true
		site.region_rect = Rect2(0, 13, 20, 17)
		site.offset.y = -8.5
		for part in _parts:
			part.texture = site.texture
	else:
		_flower = flower
		visible = not flower.is_zero_approx()
		set_process(visible)
	_process(0)

func _process(delta: float) -> void:
	_time = fmod(_time + delta, 4.0)
	if _tap:
		var u := fmod(_time, 2.0) * 0.5
		var drop := _parts[1]
		var fall := clampf((u - 0.52) / 0.27, 0, 1)
		drop.visible = u > 0.03 and u < 0.78
		drop.scale = Vector2.ONE * (0.35 + 0.65 * smoothstep(0.02, 0.56, u))
		drop.position = Vector2(-2, roundf(-26 + drop.scale.y * 1.5 + 10 * fall * fall))
		return
	for i in 2:
		var bee := _parts[i]
		var angle := TAU * (_time / 4.0 + 0.23 + 0.46 * i)
		var wing := (floori(_time * FRAMES.get_animation_speed(&"bee")) + i) % 2
		bee.texture = FRAMES.get_frame_texture(&"bee", wing)
		bee.flip_h = sin(angle) * (_flower.x if _flower.x != 0 else 1.0) < 0
		var flight := Vector2(0, -28).lerp(_flower + Vector2(0, -21), 0.5 - 0.5 * cos(angle))
		# 위아래 방향으로 설치해도 두 마리가 같은 길을 지나지 않는다.
		flight += Vector2(4 * sin(3 * angle), -10 - 10 * sin(angle) + 2 * sin(6 * angle) + 2 * wing)
		bee.position = flight.round()
