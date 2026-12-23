extends Control

const ABSORB_SECONDS := 0.6
const DURATION := 1.36
const BAR_WIDTH := 58.0

@onready var _key: Button = get_parent().get_node("%SkillsButton")
@onready var _level_tip: Button = get_parent().get_node("%SkillTip")
@onready var _slots: Control = get_parent().get_node("%QuickSlotFrame")
@onready var _bar: ProgressBar = %Progress
@onready var _gauge: PanelContainer = $Gauge

var _player: Node2D
var _origin: Vector2
var _side := 1.0
var _elapsed := 0.0
var _start := 0.0
var _end := 0.0

func _ready() -> void:
	set_process(false)
	_key.visibility_changed.connect(func():
		if not _key.is_visible_in_tree():
			dismiss()
	)

func present(player: Node2D, progress: RefCounted, id: String, gain: int, source: Vector2) -> void:
	if not _key.is_visible_in_tree():
		return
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
	%Icon.texture = skill.icon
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
	if _elapsed >= DURATION or not is_visible_in_tree() or not is_instance_valid(_player):
		dismiss()
		return
	$Orb.visible = _elapsed < ABSORB_SECONDS
	if $Orb.visible:
		_move_light(_elapsed / ABSORB_SECONDS)
	_update_gauge()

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

func _update_gauge() -> void:
	var alpha := smoothstep(0.23, 0.36, _elapsed) * (1.0 - smoothstep(DURATION - 0.2, DURATION, _elapsed))
	var fill := smoothstep(ABSORB_SECONDS, ABSORB_SECONDS + 0.26, _elapsed)
	_bar.ratio = lerpf(_start, _end, fill)
	_gauge.visible = alpha > 0 and not _key.get_node("Hint").visible
	if not _gauge.visible:
		return
	_gauge.modulate.a = alpha
	var local := get_global_transform().affine_inverse()
	var key := local * _key.get_global_rect()
	var right := key.position.x - 8
	var y := key.get_center().y - _gauge.size.y * 0.5
	# 작은 창에서는 폭을 먼저 줄이고, 그래도 좁으면 퀵슬롯 바로 위로 옮긴다.
	var width := BAR_WIDTH
	if key.end.y > _slots.position.y:
		var available := right - _slots.get_rect().end.x - 3
		var padding := _gauge.get_combined_minimum_size().x - _bar.custom_minimum_size.x
		if available < padding + 30:
			y = _slots.position.y - _gauge.size.y - 3
			if _level_tip.is_visible_in_tree():
				y = minf(y, (local * _level_tip.get_global_rect()).position.y - _gauge.size.y - 3)
		else:
			width = minf(width, floorf(available - padding))
	if width != _bar.custom_minimum_size.x:
		_bar.custom_minimum_size.x = width
		_gauge.reset_size()
	_gauge.position = Vector2(right - _gauge.size.x + (1.0 - alpha) * 3, y).round()
	var pulse := sin(PI * fill)
	%Icon.pivot_offset = %Icon.size * 0.5
	%Icon.scale = Vector2.ONE * (1.0 + 0.05 * pulse)
	$Gauge/Gleam.position = _bar.get_parent().position + _bar.position + Vector2(_bar.size.x * _bar.ratio, _bar.size.y * 0.5).round()
	$Gauge/Gleam.modulate.a = pulse
