extends RefCounted

static var _material: ShaderMaterial

static func apply(sprite: CanvasItem, bounds: Rect2) -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://config/art/object_light.gdshader")
	# 건물 전용 색 보정 재질도 같은 명암 함수를 쓴다.
	if sprite.material == null:
		sprite.material = _material
	sprite.set_instance_shader_parameter("frame_bounds", Vector4(
		bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
