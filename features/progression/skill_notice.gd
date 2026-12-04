extends Button

var _rise_tween: Tween

func _ready() -> void:
	visibility_changed.connect(_on_visibility_changed)

func celebrate(skill: Resource, level: int, details: String) -> void:
	if not get_parent().is_visible_in_tree():
		return
	if _rise_tween:
		_rise_tween.kill()
	text = tr("%s Lv.%d 레벨 업!") % [tr(skill.title), level]
	tooltip_text = details
	accessibility_name = text
	size = get_combined_minimum_size()
	offset_left = -size.x
	offset_right = 0
	position.y = -28
	modulate.a = 0.0
	show()
	_rise_tween = create_tween()
	_rise_tween.tween_property(self, "position:y", -36.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_rise_tween.parallel().tween_property(self, "modulate:a", 1.0, 0.12)
	_rise_tween.tween_interval(3.58)
	_rise_tween.tween_property(self, "modulate:a", 0.0, 0.20)
	_rise_tween.tween_callback(hide)

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		if _rise_tween:
			_rise_tween.kill()
			_rise_tween = null
		if visible:
			hide()
