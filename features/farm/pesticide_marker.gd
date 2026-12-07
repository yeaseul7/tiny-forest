extends Node2D

const Events := preload("res://features/farm/crop_events.gd")

@onready var frame: NinePatchRect = $Frame
@onready var gauge: TextureProgressBar = $Gauge
@onready var time: Label = $Time

func present(left: float, focused := false) -> void:
	gauge.value = left / Events.PESTICIDE_SECONDS
	if focused:
		var seconds := ceili(left)
		time.text = "%d:%02d" % [seconds / 60, seconds % 60]
	if frame.visible == focused:
		return
	frame.visible = focused
	time.visible = focused
	z_index = int(focused)
	if focused:
		gauge.position = frame.position + Vector2(4, 1)
		gauge.scale = Vector2.ONE * (16.0 / 36.0)
	else:
		gauge.position = Vector2(-6, 0)
		gauge.scale = Vector2.ONE / 3.0
