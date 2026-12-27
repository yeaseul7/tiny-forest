extends Control

const ABSORB_SECONDS := 0.6

var _player: Node2D
var _origin: Vector2
var _side := 1.0
var _elapsed := 0.0

func _ready() -> void:
	set_process(false)

func present(player: Node2D, source: Vector2) -> void:
	_player = player
	_origin = source + Vector2.UP * 4.0
	_side = -1.0 if player.position.x < source.x else 1.0
	_elapsed = 0.0
	show()
	set_process(true)
	_process(0.0)

func dismiss() -> void:
	hide()
	set_process(false)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= ABSORB_SECONDS or not is_visible_in_tree() or not is_instance_valid(_player):
		dismiss()
		return
	_move_light(_elapsed / ABSORB_SECONDS)

func _move_light(fraction: float) -> void:
	# 시작점은 작업한 자리에 고정하고 도착점만 몸통을 따라간다.
	var target := _player.position + Vector2(0, -17)
	var from := _origin + Vector2(-5 * _side, -23)
	var to := target + Vector2(-15 * _side, -12)
	var point := _origin.bezier_interpolate(from, to, target, fraction * (0.48 + 0.52 * fraction))
	var world_to_hud: Transform2D = get_global_transform_with_canvas().affine_inverse() * _player.get_parent().get_global_transform_with_canvas()
	$Orb.position = world_to_hud * point
	$Orb.scale = world_to_hud.get_scale() * (1.0 - 0.72 * smoothstep(0.8, 1.0, fraction))
	$Orb.modulate.a = smoothstep(0.0, 0.17, fraction) * (1.0 - smoothstep(0.925, 1.0, fraction))
