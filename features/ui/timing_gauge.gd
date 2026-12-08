extends Control

enum Feedback { NORMAL, ENTERED, SUCCESS, FAILED }

@export var track_color := Color("#523922")
@export var outline_color := Color("#392a1c")
@export var zone_color := Color("#9bb773")
@export var entered_color := Color("#afc987")
@export var success_color := Color("#72955b")
@export var fail_color := Color("#a56152")
@export var cursor_color := Color("#fff4d6")
@export var bar_height := 8
@export var cursor_width := 2
@export var cursor_overhang := 3
@export var success_zone := Vector2(0.55, 0.75):
	set(value):
		success_zone = value
		queue_redraw()
var cursor := 0.0
var feedback := Feedback.NORMAL

func present(position_ratio: float, state: Feedback) -> void:
	var next_cursor := clampf(position_ratio, 0.0, 1.0)
	if cursor == next_cursor and feedback == state:
		return
	cursor = next_cursor
	feedback = state
	queue_redraw()

func _draw() -> void:
	var w := floori(size.x)
	var h := bar_height
	var top := floori((size.y - h) / 2.0)
	var track := track_color
	match feedback:
		Feedback.SUCCESS: track = success_color
		Feedback.FAILED: track = fail_color
	# 네 귀퉁이 한 픽셀을 비워 얇은 계단형 외곽선을 만든다.
	draw_rect(Rect2(1, top, w - 2, h), outline_color)
	draw_rect(Rect2(0, top + 1, w, h - 2), outline_color)
	draw_rect(Rect2(1, top + 1, w - 2, h - 2), track)
	var left := 1 + roundi((w - 2) * clampf(success_zone.x, 0, 1))
	var right := 1 + roundi((w - 2) * clampf(success_zone.y, 0, 1))
	var zone := entered_color if feedback in [Feedback.ENTERED, Feedback.SUCCESS] else zone_color
	draw_rect(Rect2(left, top + 1, maxi(0, right - left), h - 2), zone)
	var x := roundi(cursor * (w - cursor_width))
	draw_rect(Rect2(x, top - cursor_overhang, cursor_width, h + cursor_overhang * 2), cursor_color)
