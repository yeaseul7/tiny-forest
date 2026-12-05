extends Node2D

const THEME := preload("res://assets/ui/farm_theme.tres")
const FocusStyle = preload("res://features/tools/tilling.gd").FocusStyle
const SETTLE_SECONDS := 0.15
const TRAVEL := 2

var _elapsed := 0.0
var _style := FocusStyle.PREVIEW

func _ready() -> void:
	set_process(false)

func show_target(area: Rect2i, style: FocusStyle, grid: RefCounted) -> void:
	_style = style
	visible = area.has_area() and grid.contains(area.position)
	set_process(visible and style != FocusStyle.PREVIEW)
	if not visible:
		return
	var bounds := Rect2(Vector2(area.position) * grid.tile_size, Vector2(area.size) * grid.tile_size)
	position = grid.tree_feet.get(area.position, bounds.get_center())
	scale = bounds.size / 32.0
	_elapsed = 0.0
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed = minf(_elapsed + delta, SETTLE_SECONDS)
	set_process(_elapsed < SETTLE_SECONDS)
	queue_redraw()

func _draw() -> void:
	if _style == FocusStyle.PREVIEW:
		draw_rect(Rect2(-16, -16, 32, 32), THEME.get_color(&"preview", &"WorkTarget"))
		return
	# 32px 칸 가장자리 또는 기둥 밑동까지 정수 좌표로 2px 움직인 뒤 멈춘다.
	var travel := roundi(TRAVEL * (1.0 - _elapsed / SETTLE_SECONDS))
	var around_post := _style == FocusStyle.WORK_POST
	var bounds := Rect2i(-9, -8, 18, 12) if around_post else Rect2i(-14, -14, 28, 28)
	bounds = bounds.grow(travel)
	var arm := 4 if around_post else 6
	var ink := THEME.get_color(&"outline", &"WorkTarget")
	var gold := THEME.get_color(&"gold", &"WorkTarget")
	var light := THEME.get_color(&"light", &"WorkTarget")
	for side_y in [0, 1]:
		for side_x in [0, 1]:
			var tip := bounds.position + Vector2i(side_x * (bounds.size.x - 2), side_y * (bounds.size.y - 2))
			var bar := Rect2i(tip - Vector2i(side_x * (arm - 2), 0), Vector2i(arm, 2))
			var stem := Rect2i(tip - Vector2i(0, side_y * (arm - 2)), Vector2i(2, arm))
			draw_rect(bar.grow(1), ink)
			draw_rect(stem.grow(1), ink)
			draw_rect(bar, gold)
			draw_rect(stem, gold)
			draw_rect(Rect2i(tip, Vector2i(2, 1)), light)
