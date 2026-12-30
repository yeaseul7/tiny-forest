extends Control

# 월드의 점유 범위를 HUD로 변환한다. 글자와 모서리는 카메라 확대와 무관하게 같은 두께다.
const GLINT := preload("res://assets/effects/ripe_glint_frames.tres")
const DIRECTIONS := [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]
const CORNERS := ["┏", "┓", "┗", "┛"]
const ARROWS := ["▼", "◀", "▲", "▶"]
var corners: Array[Label] = []
var arrow: Label
var hand := Sprite2D.new()
var hint := Label.new()
var _landing: Tween

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for symbol: String in CORNERS:
		var corner := _symbol(20, 2)
		corner.text = symbol
		corners.append(corner)
	arrow = _symbol(12, 3)
	hand.texture = preload("res://assets/ui/harvest_hand.png")
	hand.flip_h = true
	hand.scale = Vector2.ONE * 1.25
	add_child(hand)
	hint.theme_type_variation = &"MoveHint"
	hint.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(hint)
	hide()

func _symbol(pixels: int, outline: int) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"WoodTitle"
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_outline_color", Color("#42291b"))
	label.add_theme_color_override("font_color", Color("#ffeda0"))
	add_child(label)
	return label

func mark(rect: Rect2, allowed: bool, facing: int, pointer: Vector2) -> void:
	show()
	for i in 4:
		var corner := corners[i]
		corner.reset_size()
		var at := Vector2(rect.position.x if i % 2 == 0 else rect.end.x, rect.position.y if i < 2 else rect.end.y)
		corner.position = (at - corner.size * 0.5).round()
		corner.modulate = Color.WHITE if allowed else Color("#ff795e")
	arrow.visible = facing >= 0 and allowed
	if arrow.visible:
		arrow.text = ARROWS[facing]
		arrow.reset_size()
		arrow.position = (rect.get_center() + DIRECTIONS[facing] * (rect.size * 0.5 + Vector2.ONE * 4) - arrow.size * 0.5).round()
	hand.visible = pointer.is_finite()
	if hand.visible:
		hand.position = pointer.round()

func caption(label: Label, line: String, rect: Rect2, bottom: float) -> void:
	label.visible = not line.is_empty()
	if not label.visible:
		return
	if label.text != line or label.size.x > size.x - 8:
		label.text = line
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.reset_size()
		if label.size.x > size.x - 8:
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.size = Vector2(size.x - 8, 0)
	var at := Vector2(rect.get_center().x - label.size.x * 0.5, rect.position.y - label.size.y - 12)
	if at.y < 4:
		at.y = rect.end.y + 10
	label.position = at.clamp(Vector2(4, 4), (Vector2(size.x - 4, bottom - 6) - label.size).max(Vector2(4, 4))).round()

static func sparkle(parent: Node2D, area: Rect2) -> void:
	for offset: Vector2 in [Vector2(-0.45, 0.05), Vector2(0.44, -0.14), Vector2(-0.3, -0.4)]:
		var star := AnimatedSprite2D.new()
		star.sprite_frames = GLINT
		star.position = area.get_center() + offset * area.size
		star.z_index = 32
		parent.add_child(star)
		star.play(&"twinkle", 15.0 / GLINT.get_animation_speed(&"twinkle"))
		var rise := star.create_tween()
		rise.tween_property(star, "position:y", star.position.y - 7, 0.4)
		rise.tween_callback(star.queue_free)

# 표시 오프셋만 바꿔 충돌과 바닥 그림자, 상호작용 위치는 그대로 둔다.
func finish_landing() -> void:
	if _landing and _landing.is_valid():
		_landing.custom_step(1.0)
	_landing = null

func land(sprite: Node2D, shift: Vector2) -> void:
	if not (sprite is Sprite2D or sprite is AnimatedSprite2D):
		return
	var resting: Vector2 = sprite.offset
	var height := 8.0 if shift.is_zero_approx() else 15.0
	var duration := 0.18 if shift.is_zero_approx() else 0.36
	_landing = sprite.create_tween()
	_landing.tween_method(func(t: float):
		var rise := (1.0 - t) if shift.is_zero_approx() else sin(PI * t)
		var delta := shift * (1.0 - smoothstep(0.0, 1.0, t)) + Vector2.UP * height * rise
		sprite.offset = resting + delta.round() / sprite.scale
	, 0.0, 1.0, duration)
