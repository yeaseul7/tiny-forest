extends ColorRect

@export_range(1.0, 300.0) var cooldown_seconds := 60.0
@export var beetle_texture: Texture2D

const ResultRules = preload("res://config/pests/result_rules.gd")
@export var rules: ResultRules = preload("res://config/pests/default_result_rules.tres")

const NO_CELL := Vector2i(-1, -1)
const ROUND_SECONDS := 10.0
enum Cue { NONE, READY, START, TIME_UP }
const CUE_SECONDS := {Cue.READY: 1.0, Cue.START: 0.5, Cue.TIME_UP: 0.65}
const CUE_WORDS := {Cue.READY: "READY!", Cue.START: "START!", Cue.TIME_UP: "TIME UP!"}
const CLOCK_GOLD := Color("#ffcf73")
const CLOCK_URGENT := Color("#ff987e")
const Site = preload("res://features/pests/pest_site.gd")
const SITE_SCENE := preload("res://features/pests/pest_site.tscn")
const HIT_SCENE := preload("res://features/pests/pest_hit.tscn")
const SITES := [Vector2(85, 45), Vector2(225, 45), Vector2(365, 45),
		Vector2(85, 131), Vector2(225, 131), Vector2(365, 131)]

var grid: RefCounted
var inventory: RefCounted
var player: Node2D
var pending_cell: Vector2i:
	get: return grid.events.pest_cell if grid != null and active_cell == NO_CELL else NO_CELL
	set(value): grid.events.pest_cell = value
var active_cell := NO_CELL
var cooldown := 0.0
var remaining := 0.0
var caught := 0
var missed := 0
var combo := 0
var max_combo := 0
var next_warning := 0.0
var showing_result := false
var rng := RandomNumberGenerator.new()
var sites: Array[Site] = []
var cue := Cue.NONE
var cue_left := 0.0
var seen_intro := false
var last_second := 10
var count_bounce := 0.0

func configure(farm_grid: RefCounted, actor: Node2D, bag: RefCounted) -> void:
	inventory = bag
	grid = farm_grid
	player = actor
	grid.events.pest_selected.connect(_reserve_encounter)
	grid.tile_updated.connect(_check_pending)
	%Dismiss.pressed.connect(_ask_quit)
	%Continue.pressed.connect(_resume_round)
	%Quit.pressed.connect(_close)
	%Result.return_requested.connect(_close)
	%Field.gui_input.connect(_on_field_input)
	for center: Vector2 in SITES:
		var site: Site = SITE_SCENE.instantiate()
		site.position = center - site.size / 2
		%Field.add_child(site)
		site.bug.texture_normal = beetle_texture
		site.bug.pressed.connect(_catch.bind(site))
		sites.append(site)

func _reserve_encounter(cell: Vector2i) -> void:
	if beetle_texture == null or visible or pending_cell != NO_CELL or cooldown > 0:
		return
	pending_cell = cell

func _check_pending(cell: Vector2i) -> void:
	if cell == grid.events.pest_cell and grid.planted_crop(cell) == null:
		pending_cell = NO_CELL

func _process(delta: float) -> void:
	if not visible:
		cooldown = maxf(0.0, cooldown - delta)
		return
	if showing_result or %Confirm.visible:
		return
	while cue != Cue.NONE:
		var step := minf(cue_left, delta)
		cue_left -= step
		delta -= step
		var age: float = CUE_SECONDS[cue] - cue_left
		var lift := roundi(6 * sin(PI * clampf(age / 0.22, 0, 1)))
		%CueText.offset_top = -30 - lift
		%CueText.offset_bottom = 30 - lift
		if cue_left > 0.000001:
			return
		match cue:
			Cue.READY: _set_cue(Cue.START)
			Cue.START: _set_cue(Cue.NONE)
			Cue.TIME_UP:
				_finish()
				return
	count_bounce = maxf(0, count_bounce - delta)
	%Count.position.y = 248 - roundi(4 * sin(PI * count_bounce / 0.18))
	remaining = maxf(remaining - delta, 0)
	var elapsed := ROUND_SECONDS - remaining
	while next_warning <= elapsed:
		_advance_sites(next_warning)
		_schedule_bug(next_warning)
		var pace := next_warning / ROUND_SECONDS
		next_warning += lerpf(0.92, 0.46, pace) * rng.randf_range(0.85, 1.15)
	_advance_sites(elapsed)
	%Gauge.value = remaining
	var second := ceili(remaining)
	if second != last_second:
		last_second = second
		%Clock.text = str(second)
		if second <= 3:
			%Clock.add_theme_color_override("font_color", CLOCK_URGENT)
			%Gauge.self_modulate = Color("#ff9678")
			if second > 0:
				%CueSound.trigger(&"tick", 1.0 + (3 - second) * 0.07, -3.0)
	if remaining <= 0:
		_set_cue(Cue.TIME_UP)

func _set_cue(next: Cue) -> void:
	cue = next
	%CueLayer.visible = cue != Cue.NONE
	%FirstHint.visible = cue == Cue.READY and not seen_intro
	%Dismiss.disabled = cue == Cue.TIME_UP
	if cue == Cue.NONE:
		return
	cue_left = CUE_SECONDS[cue]
	%CueText.text = CUE_WORDS[cue]
	%CueText.offset_top = -30
	%CueText.offset_bottom = 30
	%CueText.add_theme_color_override("font_color", CLOCK_GOLD if cue == Cue.READY else Color("#fff4ca"))
	%CueSound.trigger(&"tick", 1.24 if cue == Cue.START else (0.82 if cue == Cue.TIME_UP else 1.0))

func _schedule_bug(at: float) -> void:
	var free_sites := sites.filter(func(site: Site) -> bool: return site.escape_at == INF)
	if free_sites.is_empty():
		return
	var exposure := rng.randf_range(1.15, 1.55) * lerpf(1.0, 0.78, at / ROUND_SECONDS)
	if at + Site.WARNING_SECONDS + exposure > ROUND_SECONDS:
		return
	var site: Site = free_sites[rng.randi_range(0, free_sites.size() - 1)]
	site.warn(at, exposure, rng.randf() < 0.5)

func _advance_sites(at: float) -> void:
	for site in sites:
		var was_visible := site.bug.visible
		if site.advance(at):
			missed += 1
			combo = 0
			_update_score()
			%Leaves.trigger(&"escape")
		elif not was_visible and site.bug.visible:
			%Leaves.trigger(&"appear")

func start_pending(cell: Vector2i) -> void:
	if not visible and not player.interaction_blocked and not player.is_moving and grid.events.can_target_pest(grid, player.position, cell):
		_open(cell)

func _open(cell: Vector2i) -> void:
	var crop: Resource = grid.planted_crop(cell)
	grid.events.pest_cell = cell
	active_cell = cell
	player.pest_game_open = true
	player.refresh_visual()
	caught = 0
	missed = 0
	combo = 0
	max_combo = 0
	remaining = ROUND_SECONDS
	next_warning = rng.randf_range(0.3, 0.55)
	showing_result = false
	%Title.text = tr("%s 해충 잡기") % tr(crop.display_name)
	%Hint.text = tr("통과 기준 %d%%") % rules.good_percent
	last_second = ceili(ROUND_SECONDS)
	%Clock.text = str(last_second)
	%Clock.add_theme_color_override("font_color", CLOCK_GOLD)
	%Gauge.self_modulate = Color.WHITE
	%Gauge.value = ROUND_SECONDS
	$Panel.show()
	%Result.hide()
	_update_score()
	count_bounce = 0
	%Count.position.y = 248
	var foliage := AtlasTexture.new()
	foliage.atlas = crop.stages
	var side := foliage.atlas.get_height()
	foliage.region = Rect2(crop.Stage.GROWING * side, 0, side, side)
	for site in sites:
		site.texture = foliage
		site.reset()
	show()
	_set_cue(Cue.READY)
	seen_intro = true

func _accepts_swing() -> bool:
	return visible and not showing_result and cue == Cue.NONE and not %Confirm.visible

func _on_field_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _accepts_swing():
		if %Swing.trigger(&"swing"):
			%Leaves.trigger(&"escape", 1.0, -2.0)

func _catch(site: Site) -> void:
	if not _accepts_swing() or not site.bug.visible:
		return
	%Swing.trigger(&"swing")
	site.reset()
	caught += 1
	combo += 1
	max_combo = maxi(max_combo, combo)
	_update_score()
	count_bounce = 0.18
	%CatchSound.trigger(&"catch")
	var hit := HIT_SCENE.instantiate() as Node2D
	%Effects.add_child(hit)
	hit.position = site.home + site.size / 2
	var beetle: Sprite2D = hit.get_node("Beetle")
	beetle.texture = beetle_texture
	beetle.flip_h = site.bug.flip_h
	beetle.scale = Vector2(1.2, 0.68)
	var point: Label = hit.get_node("Point")
	var flecks: CPUParticles2D = hit.get_node("Flecks")
	if combo >= 2:
		point.text = "COMBO %d!" % combo
		point.add_theme_font_size_override("font_size", 16 if combo < 5 else 24)
		point.add_theme_color_override("font_color", CLOCK_GOLD if combo < 5 else Color("#ffac72"))
		flecks.amount += mini(combo, 10)
		if combo >= 5:
			hit.get_node("Glint").show()
			hit.get_node("Glint").play("twinkle")
	flecks.emitting = true
	var tween := hit.create_tween().set_parallel()
	tween.tween_property(beetle, "scale", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(point, "position:y", -43.0, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(point, "modulate:a", 0.0, 0.18).set_delay(0.22)
	tween.chain().tween_callback(hit.queue_free)

func _update_score() -> void:
	%Count.text = str(caught)

func _finish() -> void:
	if not visible or showing_result or active_cell == NO_CELL:
		return
	showing_result = true
	_stop_round_audio()
	_set_cue(Cue.NONE)
	var total := caught + missed
	var grade := rules.grade(caught, total)
	var waiting := 0
	grid.events.pest_cell = NO_CELL
	if grade == "FAIL":
		grid.remove_crop(active_cell)
	else:
		grid.tile_updated.emit(active_cell)
		if grade == "PERFECT":
			waiting = inventory.grant_reward(rules.reward_item.id, rules.reward_quantity)
	$Panel.hide()
	%Result.present(grade, caught, total, max_combo, rules, waiting)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if %Confirm.visible:
		if event.is_action_pressed("cancel_work"):
			get_viewport().set_input_as_handled()
			_resume_round()
		return
	if showing_result:
		var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		if (click or event.is_action_pressed("use_tool")) and %Result.skip_intro():
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("cancel_work"):
			if showing_result:
				_close()
			else:
				_ask_quit()

func _ask_quit() -> void:
	if showing_result or cue == Cue.TIME_UP or %Confirm.visible:
		return
	_stop_round_audio()
	%Effects.process_mode = Node.PROCESS_MODE_DISABLED
	%Dismiss.disabled = true
	%Confirm.show()
	%Continue.grab_focus()

func _resume_round() -> void:
	%Confirm.hide()
	%Effects.process_mode = Node.PROCESS_MODE_INHERIT
	%Dismiss.disabled = false
	%Dismiss.release_focus()

func _stop_round_audio() -> void:
	for sound: AudioStreamPlayer in [%Leaves, %Swing, %CatchSound, %CueSound]:
		sound.stop()

func _close() -> void:
	if not visible:
		return
	_resume_round()
	_set_cue(Cue.NONE)
	_stop_round_audio()
	if not showing_result:
		grid.remove_crop(active_cell)
	for site in sites:
		site.reset()
	for hit in %Effects.get_children():
		hit.hide()
		hit.queue_free()
	%Result.hide()
	hide()
	active_cell = NO_CELL
	showing_result = false
	cooldown = cooldown_seconds
	player.pest_game_open = false
	player.refresh_visual()

func snapshot() -> Dictionary:
	var pending := pending_cell
	if active_cell != NO_CELL and not showing_result:
		pending = active_cell
	elif showing_result:
		pending = NO_CELL
	return {
		"pending_cell": [pending.x, pending.y],
		"cooldown": cooldown,
		"seen_intro": seen_intro,
		"rng": str(rng.state),
	}

func validate_snapshot(data: Dictionary, model: RefCounted = null) -> bool:
	if model == null:
		model = grid
	var cell: Variant = data.get("pending_cell")
	if not cell is Array or cell.size() != 2 or typeof(cell[0]) != TYPE_INT or typeof(cell[1]) != TYPE_INT:
		return false
	var pending := Vector2i(cell[0], cell[1])
	if pending != NO_CELL and (not model.contains(pending) or model.planted_crop(pending) == null or model.pesticide_seconds(pending) > 0):
		return false
	if pending != NO_CELL and model.events.states.get(pending, model.events.State.DONE) > model.events.State.DONE:
		return false
	var wait: Variant = data.get("cooldown")
	return typeof(wait) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(wait)) and float(wait) >= 0.0 and typeof(data.get("seen_intro")) == TYPE_BOOL and typeof(data.get("rng")) == TYPE_STRING and String(data.rng).is_valid_int()

func restore_snapshot(data: Dictionary) -> bool:
	if not validate_snapshot(data):
		return false
	_stop_round_audio()
	var saved_cell := Vector2i(data.pending_cell[0], data.pending_cell[1])
	active_cell = NO_CELL
	pending_cell = saved_cell
	if pending_cell != NO_CELL:
		grid.events.finish(grid, pending_cell)
		grid.tile_updated.emit(pending_cell)
	cooldown = float(data.cooldown)
	seen_intro = data.seen_intro
	rng.state = int(data.rng)
	remaining = 0.0
	caught = 0
	missed = 0
	combo = 0
	max_combo = 0
	next_warning = 0.0
	showing_result = false
	cue = Cue.NONE
	cue_left = 0.0
	if visible:
		hide()
	player.pest_game_open = false
	player.refresh_visual()
	return true
