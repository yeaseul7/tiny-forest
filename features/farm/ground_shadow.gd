extends RefCounted

# 기존 발밑 그림자 PNG에서 투명 여백을 제외한다. 크기와 중심은 부모 원화 좌표 기준이다.
const TEXTURE := preload("res://assets/player/shadow.png")
const REGION := Rect2(6, 42, 21, 5)

static func fit(body: Node2D, size: Vector2, center := Vector2.ZERO, directional := false) -> void:
	if directional:
		cast_sun(body)
	var shadow := body.get_node_or_null("GroundShadow") as Sprite2D
	if shadow == null:
		shadow = Sprite2D.new()
		shadow.name = "GroundShadow"
		shadow.texture = TEXTURE
		shadow.region_enabled = true
		shadow.region_rect = REGION
		shadow.show_behind_parent = true
		shadow.self_modulate = Color(0.35, 0.36, 0.30, 0.82)
		body.add_child(shadow)
	shadow.position = center
	shadow.scale = size / REGION.size

static func tree(body: Sprite2D) -> void:
	var density := body.region_rect.size.x / 96.0
	fit(body, Vector2(56, 14) * density, Vector2(2, 1) * density, true)

static func cast_sun(body: Node2D, actor := false) -> void:
	if body.has_node("SunShadow"):
		return
	var shadow := preload("res://features/world/sun_shadow.gd").new()
	shadow.name = "SunShadow"
	shadow.z_index = 0 if actor else -1
	body.add_child(shadow)
