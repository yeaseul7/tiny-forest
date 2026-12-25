extends Node2D

# 독립된 재질 하나를 공유한다. 시각만 바뀔 때는 원화나 그리기 명령을 다시 만들지 않는다.
static var projection: ShaderMaterial

func _ready() -> void:
	if projection == null:
		projection = ShaderMaterial.new()
		projection.shader = preload("res://features/world/sun_shadow.gdshader")
	material = projection
	texture_filter = TEXTURE_FILTER_NEAREST
	show_behind_parent = true
	var body := get_parent()
	if body is AnimatedSprite2D:
		# 같은 프레임에서 방향만 뒤집거나 앉는 높이만 바뀌어도 다시 투영한다.
		body.draw.connect(queue_redraw)
	else:
		body.item_rect_changed.connect(queue_redraw)
		body.texture_changed.connect(queue_redraw)

func _draw() -> void:
	var body := get_parent()
	var texture: Texture2D
	var source: Rect2
	var rect: Rect2
	if body is AnimatedSprite2D:
		if not body.sprite_frames or not body.sprite_frames.has_animation(body.animation):
			return
		texture = body.sprite_frames.get_frame_texture(body.animation, body.frame)
		if not texture:
			return
		source = Rect2(Vector2.ZERO, texture.get_size())
		rect = Rect2(body.offset, source.size)
		if body.centered:
			rect.position -= source.size * 0.5
		# 평상에 앉는 등 본체를 들어 올린 자세도 그림자의 시작점은 지면에 둔다.
		if rect.end.y < 0.0:
			rect.position.y = -rect.size.y
	else:
		texture = body.texture
		if not texture:
			return
		source = body.region_rect if body.region_enabled else Rect2(Vector2.ZERO, texture.get_size())
		rect = body.get_rect()
		# 벌목 준비 중에는 윗부분만 별도 노드로 분리된다.
		var crown := body.get_node_or_null("StandingBody") as Sprite2D
		if crown:
			source = source.merge(crown.region_rect)
			var top := crown.get_rect()
			top.position += crown.position
			rect = rect.merge(top)
		# 그림자 노드는 지면에 있고 원화는 부모 좌표계에 있다.
		rect.position.y -= position.y
	# 발선 아래의 투명 여백을 투영하면 발과 그림자 사이가 벌어진다.
	if rect.end.y > 0.0:
		if rect.position.y >= 0.0:
			return
		source.size.y *= -rect.position.y / rect.size.y
		rect.size.y = -rect.position.y
	# 셰이더가 늘리는 쪽의 화면 가장자리에서도 그림자를 유지한다.
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, rect.grow(rect.size.y))
	# 좌우로 돌아설 때 원화만 뒤집고 햇빛이 비치는 방향은 유지한다.
	if body.flip_h:
		rect.size.x = -rect.size.x
	draw_texture_rect_region(texture, rect, source)
