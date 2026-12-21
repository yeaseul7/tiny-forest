extends RefCounted

const LIGHT := preload("res://config/art/object_light.gdshader")
static var _materials: Dictionary[Rect2, ShaderMaterial] = {}

static func apply(sprite: CanvasItem, bounds: Rect2) -> void:
	# WebGL의 인스턴스 변수 한도를 피하고 같은 규격의 나무와 채집물은 재질을 공유한다.
	var material := sprite.material as ShaderMaterial
	if material == null or material.shader == LIGHT:
		if _materials.has(bounds):
			sprite.material = _materials[bounds]
			return
		material = ShaderMaterial.new()
		material.shader = LIGHT
		_materials[bounds] = material
	else:
		# 건물별 프레임이 달라도 원래의 공통 색 보정 재질은 바꾸지 않는다.
		material = material.duplicate()
	material.set_shader_parameter("frame_bounds", Vector4(
		bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
	sprite.material = material
