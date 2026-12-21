extends Node2D

# 뽀삐 옆모습(96×96)에서 바닥을 딛는 세 발은 그대로 두고 가까운 뒷다리만 움직인다.
const HIP := Vector2(27, 66)
var _leg: Sprite2D

func _init(dog: Sprite2D) -> void:
	dog.add_child(self)
	hide()
	_part(dog, Rect2(0, 0, 96, 70))
	_part(dog, Rect2(28, 70, 68, 26))
	_leg = _part(dog, Rect2(17, 65, 14, 19), HIP)

func _part(dog: Sprite2D, region: Rect2, pivot := Vector2.ZERO) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = dog.texture
	sprite.region_enabled = true
	sprite.region_rect = Rect2(Vector2(192, 0) + region.position, region.size)
	sprite.centered = false
	sprite.position = dog.offset + pivot
	sprite.offset = region.position - pivot
	add_child(sprite)
	return sprite

func lift(left: bool, amount: float) -> void:
	scale = Vector2(-1.0 if left else 1.0, 1.0)
	_leg.rotation = deg_to_rad(76.0) * amount
	show()
