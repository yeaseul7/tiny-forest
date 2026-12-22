extends VBoxContainer

const DURATION := 1.35
var _anchor: Node2D
var _elapsed := 0.0
var _start := 0.0
var _end := 0.0

func _ready() -> void:
	set_process(false)

func present(player: Node2D, progress: RefCounted, id: String, gain: int) -> void:
	var skill: Resource = progress.skills[id]
	var thresholds: PackedInt32Array = skill.xp_thresholds
	var rank: int = progress.level(id)
	var base := thresholds[rank - 1]
	var previous: int = progress.xp[id] - gain
	# 승급한 순간에는 방금 채운 구간을 끝까지 보여 준다.
	if previous < base:
		_start = maxf(0.0, inverse_lerp(thresholds[rank - 2], base, previous))
		_end = 1.0
	elif rank < skill.level_cap:
		_start = inverse_lerp(base, thresholds[rank], previous)
		_end = inverse_lerp(base, thresholds[rank], progress.xp[id])
	else:
		return
	$Row/Icon.texture = skill.icon
	$Row/Amount.text = tr("+%d XP") % gain
	_anchor = player.get_node("WorkIndicator")
	_elapsed = 0.0
	reset_size()
	show()
	set_process(true)
	_process(0.0)

func dismiss() -> void:
	hide()
	set_process(false)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION or not is_visible_in_tree() or not is_instance_valid(_anchor):
		dismiss()
		return
	var rise := ease(minf(_elapsed / 0.42, 1.0), 0.35)
	var point: Vector2 = get_parent().get_global_transform_with_canvas().affine_inverse() * _anchor.get_global_transform_with_canvas().origin
	var top_left := point - Vector2(size.x * 0.5, size.y + 9.0 + 12.0 * rise)
	position = top_left.clamp(Vector2(3, 3), (get_parent().size - size - Vector2(3, 3)).max(Vector2(3, 3))).round()
	$Progress.ratio = lerpf(_start, _end, rise)
	modulate.a = 1.0 - smoothstep(DURATION - 0.32, DURATION, _elapsed)
