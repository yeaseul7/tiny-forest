extends "res://features/greeting/walk_in_room.gd"

func set_present(present: bool) -> void:
	if present and not host.visible:
		host.position = Vector2(119, 102)
		if visible and guest.position.distance_to(host.position) < 24:
			host.position = Vector2(165, 102)
	host.visible = present
	_refresh_door_hint()

func _refresh_door_hint() -> void:
	super()
	$TalkHint.visible = is_physics_processing() and host.visible and _near_host()

func stop_walking() -> void:
	super()
	$TalkHint.hide()
