extends RefCounted

# 기존 발밑 그림자 PNG에서 투명 여백을 제외한다. 크기와 중심은 부모 원화 좌표 기준이다.
const TEXTURE := preload("res://assets/player/shadow.png")
const REGION := Rect2(6, 42, 21, 5)

static func fit(body: Node2D, size: Vector2, center := Vector2.ZERO, directional := false) -> void:
	if directional:
		cast_sun(body)
		# 출입구·줄기의 정렬 기준과 실제 받침돌·뿌리의 높이는 다를 수 있다.
		var sun := body.get_node("SunShadow") as Node2D
		if sun.position.y != center.y:
			sun.position.y = center.y
			sun.queue_redraw()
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
	# 밭 위에 놓는 스프링클러 등은 밭의 그리기 층을 유지한다.
	shadow.z_index = -1 if directional else 0
	shadow.position = center
	shadow.scale = size / REGION.size

static func tree(body: Sprite2D) -> void:
	var density := body.region_rect.size.x / 96.0
	# 두 원화 열의 뿌리 폭은 각각 25px, 22px이다. 수관 대신 뿌리 밑에만 접지 그림자를 둔다.
	var size := Vector2(32, 8) if body.region_rect.position.x == 0 else Vector2(29, 8)
	fit(body, size * density, Vector2(0, 1) * density, true)

static func cast_sun(body: Node2D, actor := false) -> void:
	if body.has_node("SunShadow"):
		return
	var shadow := preload("res://features/world/sun_shadow.gd").new()
	shadow.name = "SunShadow"
	shadow.z_index = 0 if actor else -1
	body.add_child(shadow)
