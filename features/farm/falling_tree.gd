extends Node2D

const GroundShadow := preload("res://features/farm/ground_shadow.gd")

signal converted(world_position: Vector2)

const STUMP := preload("res://assets/structures/tree_stump.png")
const LAND_ANGLE := 1.43
const CUT := Vector2(0, -8)
var side := 1.0
var landed := false
var body: Sprite2D
var pickup_rows := 0

# 기존 스프라이트는 낙하 중의 임시 그루터기로 사용해 깊이 정렬을 그대로 따른다.
static func set_stump(sprite: Sprite2D, pixel: float) -> void:
	sprite.texture = STUMP
	sprite.region_enabled = false
	sprite.centered = true
	sprite.offset = Vector2(0, -3)
	sprite.scale = Vector2.ONE * pixel
	sprite.rotation = 0.0
	GroundShadow.fit(sprite, Vector2(31, 9), Vector2(1, 1))
	if sprite.has_node("SunShadow"):
		sprite.get_node("SunShadow").free()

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

func start(tree: Sprite2D, direction: float, pixel: float, keep_stump := false) -> void:
	side = signf(direction)
	body = standing_body(tree)
	var density := body.region_rect.size.x / 96.0
	scale = Vector2.ONE * (tree.scale.x * density / pixel)
	body.reparent($Projection, false)
	body.name = "Body"
	body.position = Vector2.ZERO
	body.scale = Vector2.ONE / density
	body.rotation = 0.0
	$Projection.position = CUT
	tree.add_child(self)
	set_stump(tree, pixel)
	var canopy: ShaderMaterial = $Projection.material
	var region := body.region_rect
	canopy.set_shader_parameter("source_pixels", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
	body.material = canopy
	show_behind_parent = true
	_pose(0.0)
	var fall := create_tween()
	fall.tween_method(_pose, 0.0, LAND_ANGLE, 0.80).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_callback(_impact)
	# 착지한 줄기는 절단면에 남고 잎만 한 번 더 흔들린다.
	fall.tween_method(_settle_canopy, 0.0, 1.0, 0.14)
	fall.tween_interval(0.07)
	fall.tween_property($Projection, "modulate:a", 0.0, 0.17)
	fall.parallel().tween_property($GroundShadow, "modulate:a", 0.0, 0.17)
	fall.tween_callback(func(): converted.emit(to_global(Vector2(side * 50, -4))))
	# 손도끼로 벤 나무는 연출만 정리하고 그루터기 스프라이트를 남긴다.
	fall.tween_callback(queue_free if keep_stump else tree.queue_free)

func _pose(angle: float) -> void:
	body.rotation = side * angle
	var lean := maxf(0, sin(angle))
	$Projection.scale.y = 1.0 - 0.55 * lean * lean
	$GroundShadow.position = Vector2(round(side * lean * 36), 1)
	$GroundShadow.scale = Vector2(1.6 + 3.2 * lean, 2.1 - 0.6 * lean)

	var progress := angle / LAND_ANGLE
	var canopy := body.material as ShaderMaterial
	canopy.set_shader_parameter("phase", progress * 7.0)
	canopy.set_shader_parameter("sway", side * 3.0 * sin(progress * PI * 0.6))

func _settle_canopy(progress: float) -> void:
	var canopy := body.material as ShaderMaterial
	canopy.set_shader_parameter("phase", 7.0 + progress * PI)
	canopy.set_shader_parameter("sway", side * 3.0 * sin(PI * 0.6) * (1.0 - progress))

func _impact() -> void:
	landed = true
	$Leaves.position = Vector2(side * 66, -10)
	$Leaves.direction = Vector2(side * 0.5, -1).normalized()
	$Leaves.restart()
	$Splinters.position = CUT
	$Splinters.direction = Vector2(side, -0.8).normalized()
	$Splinters.restart()
	$Dust.position = Vector2(side * 68, -3)
	$Dust.show()
	$Dust.play(&"puff")
	$Thud.position = $Dust.position
	$Thud.play()
