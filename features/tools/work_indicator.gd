extends Node2D

const FINISH_SECONDS := 0.2

var _was_working := false
var _remaining := 0.0

func _ready() -> void:
	hide()
	set_process(false)

func sync_progress(working: bool, completed: bool, progress: float) -> void:
	if working:
		%Meter.theme_type_variation = &"WorkGauge"
		%Meter.value = progress
		set_process(false)
		show()
	elif completed:
		if _was_working:
			%Meter.theme_type_variation = &"WorkGaugeComplete"
			%Meter.value = 1.0
			_remaining = FINISH_SECONDS
			set_process(true)
			show()
	else:
		%Meter.value = 0.0
		set_process(false)
		hide()
	_was_working = working

func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		set_process(false)
		hide()
