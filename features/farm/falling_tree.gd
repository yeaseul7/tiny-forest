extends Node2D

signal converted(world_position: Vector2)

const STUMP := preload("res://assets/structures/tree_stump.png")
const CUT := Vector2(0, -8)
var side := 1.0
var landed := false
var body: Sprite2D

# 기존 스프라이트는 충돌 없는 그루터기로 남겨 깊이 정렬을 그대로 따른다.
static func set_stump(sprite: Sprite2D, pixel: float) -> void:
	sprite.texture = STUMP
	sprite.region_enabled = false
	sprite.centered = true
	sprite.offset = Vector2(0, -3)
	sprite.scale = Vector2.ONE * pixel
	sprite.rotation = 0.0

static func standing_body(tree: Sprite2D) -> Sprite2D:
	var crown := tree.get_node_or_null("StandingBody") as Sprite2D
	if crown == null:
		# 밑동과 지면은 그대로 두고 절단면 위의 원화만 흔든다.
		var source := tree.region_rect
		var density := source.size.y / 112.0
		crown = Sprite2D.new()
		crown.name = "StandingBody"
		crown.texture = tree.texture
		crown.centered = false
		crown.region_enabled = true
		crown.region_rect = Rect2(source.position, Vector2(source.size.x, 94 * density))
		crown.position = Vector2(0, -8) * density
		crown.offset = Vector2(-48, -94) * density
		crown.self_modulate = tree.self_modulate
		tree.region_rect = Rect2(source.position + Vector2(0, 94 * density), Vector2(source.size.x, 18 * density))
		tree.offset = Vector2(-48, -8) * density
		tree.add_child(crown)
	return crown

func start(tree: Sprite2D, direction: float, pixel: float) -> void:
	side = signf(direction)
	body = standing_body(tree)
	var density := body.region_rect.size.x / 96.0
	body.reparent($Projection, false)
	body.name = "Body"
	body.position = Vector2.ZERO
	body.scale = Vector2.ONE / density
	body.rotation = 0.0
	$Projection.position = CUT
	tree.add_child(self)
	set_stump(tree, pixel)
	$Leaves.modulate = tree.self_modulate.lightened(0.48)
	# 지형과 같은 깊이에서 그림자 → 본체 → 밑동 순으로 그린다.
	show_behind_parent = true
	_pose(0.0)
	var fall := create_tween()
	fall.tween_method(_pose, 0.0, -0.035, 0.10)
	fall.tween_method(_pose, -0.035, 0.19, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(_shed.bind(0.19))
	fall.tween_method(_pose, 0.19, 1.53, 0.53).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(_impact)
	fall.tween_method(_pose, 1.53, 1.44, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_method(_pose, 1.44, 1.53, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_interval(0.10)
	var landing := Vector2(side * 50, -4)
	fall.tween_property($Projection, "position", landing, 0.20)
	fall.parallel().tween_property($Projection, "scale", Vector2(0.13, 0.10), 0.20)
	fall.parallel().tween_property(body, "modulate:a", 0.0, 0.20)
	fall.parallel().tween_property($GroundShadow, "modulate:a", 0.0, 0.20)
	fall.tween_callback(func(): converted.emit(to_global(landing)))
	fall.tween_interval(0.25)
	fall.tween_callback(queue_free)

func _pose(angle: float) -> void:
	body.rotation = side * angle
	var lean := maxf(0, sin(angle))
	$Projection.scale.y = 1.0 - 0.67 * lean * lean
	$GroundShadow.position = Vector2(round(side * lean * 36), 1)
	$GroundShadow.scale = Vector2(1.6 + 3.2 * lean, 2.1 - 0.6 * lean)

func _shed(angle: float) -> void:
	$Leaves.position = Vector2(side * sin(angle) * 58, -cos(angle) * 54 - 8)
	$Leaves.direction = Vector2(side * 0.8, -0.25)
	$Leaves.restart()
	$Splinters.position = CUT
	$Splinters.direction = Vector2(side, -0.8)
	$Splinters.restart()

func _impact() -> void:
	landed = true
	_shed(1.53)
	$Leaves.position.y = -8
	$Dust.position = Vector2(side * 68, -3)
	$Dust.show()
	$Dust.play(&"puff")
	$Thud.position = $Dust.position
	$Thud.play()
