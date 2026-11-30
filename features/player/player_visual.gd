extends AnimatedSprite2D

func update_state(direction: Vector2i, moving: bool, tiles_per_second: float, working: bool = false, work_prefix: StringName = &"hoe") -> void:
	var facing := "down"
	match direction:
		Vector2i.UP: facing = "up"
		Vector2i.LEFT: facing = "left"
		Vector2i.RIGHT: facing = "right"
	var prefix := (String(work_prefix) + "_") if working else ("walk_" if moving else "idle_")
	var next_animation := StringName(prefix + facing)
	speed_scale = tiles_per_second / 5.0 if moving and not working else 1.0
	if animation != next_animation or not is_playing():
		play(next_animation)
