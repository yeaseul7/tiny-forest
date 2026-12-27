extends Node2D

signal finished
signal answered(answer: String)

const Greeting := preload("res://features/greeting/first_greeting.gd")
const INTRO := [
	"저기… 새로 이사 오신 분?",
	"아, 난 우디라고 해. 근처에서 목공 일을 하고 있어.",
	"이장님한테 들었어. 아직 잘 데가 없다며.",
]
const OFFER := "당장 집을 짓기는 어려우니까… 텐트라도 하나 가져왔어."
const ANSWERS := {
	"kind": ["어? 아니, 뭐… 그냥 내가 할 수 있는 일이니까.", "별거 아니야."],
	"sleep": ["응. 혼자 지내기엔 충분할 거야."],
	"small": ["아… 크기가 좀 그런가?", "그래도 당분간 지내기엔 괜찮을 텐데."],
}
const PLAN := ["그럼 내가 쳐 줄게.", "저쪽에 평평한 자리 있더라. 거기면 될 것 같아."]
const BUILT := [
	"됐다. 줄은 단단히 묶어 놨어. 바람 좀 불어도 괜찮아.",
	"안은 비워 뒀어. 네가 편한 대로 쓰면 돼.",
	"아, 내 작업장은 숲 입구에 있어.",
	"뭐 필요한 거 있으면 찾아와.",
	"…딱히 필요한 게 없어도 괜찮고.",
]
enum Step { INACTIVE, ARRIVE, INTRODUCE, UNPACK, OFFER_TENT, ASK, REPLY, PLAN_SITE, WALK, BUILD, READY, PAUSE, GOODBYE, EXIT }

var step := Step.INACTIVE
var page := 0
var answer := ""
var _dialogue: Greeting
var _player: Node2D
var _tent: Sprite2D
var _route := PackedVector2Array()
var _trail := Curve2D.new()
var _distance := 0.0
var _start: Vector2
var _gap: float
const WALK_SPEED := 3.7
const STROKE := 0.72
const STROKES := 3
# 128×116 작업 프레임의 발선 (64, 112) 기준 손잡이와 망치 방향.
const GRIPS := [Vector2(-14, -25), Vector2(-17, -42), Vector2(-12, -59),
	Vector2(-17, -42), Vector2(-18, -19), Vector2(-14, -25)]
const ANGLES := [2.73, 3.12, -1.13, 3.15, 0.0, 2.73]
const PEG_TOP := Vector2(-34, -18)
const DRIVE := 3.0
const HIT := 0.5
const PITCH := [
	preload("res://assets/structures/starter_tent/spread.png"),
	preload("res://assets/structures/starter_tent/pole.png"),
	preload("res://assets/structures/starter_tent/canopy.png"),
]
const PICKUP := 0.42
const SHOULDER := Vector2(0.24, -0.63)
const FLOOR := Vector2(-0.38, -0.10)
var _meeting: Vector2
var _entry: Vector2
var _site: Vector2
var _time := 0.0
var _stride := 0.0
var _tile: float
var _finished_canvas: Texture2D
var focus: Vector2

func camera_weight() -> float:
	if step == Step.EXIT:
		return 1.0 - smoothstep(0.15, 1.3, _time)
	return smoothstep(0.0, 0.55, _time) if step == Step.ARRIVE else 1.0

func _ready() -> void:
	set_process(false)
	$Woody.set_process(false)

func active() -> bool:
	return step != Step.INACTIVE

static func valid_snapshot(data: Variant) -> bool:
	return data is Dictionary and data.get("step") is int and data.step >= Step.ARRIVE and data.step <= Step.EXIT \
		and data.get("page") is int and data.page >= 0 and data.page < BUILT.size() \
		and (not data.has("start") or (data.start is Vector2 and data.start.is_finite()))

func snapshot() -> Dictionary:
	var state := {"step": step, "page": page}
	if step == Step.WALK:
		state["start"] = _start
	return state

func begin(dialogue: Greeting, player: Node2D, tent: Sprite2D, saved: Dictionary, reply: String) -> void:
	_dialogue = dialogue
	_player = player
	_tent = tent
	_finished_canvas = tent.texture
	_player.greeting_open = true
	var grid = player.grid
	_tile = grid.tile_size
	_start = saved.get("start", player.position)
	if _start.distance_to(player.position) > 16 * _tile:
		_start = player.position
	_meeting = _start + Vector2(1.16, 0.1) * _tile
	_entry = _meeting + Vector2(0.15, 2.5) * _tile
	_site = grid.cabin_door + Vector2(1.39, 0.09) * _tile
	_gap = _start.distance_to(_meeting)
	$Woody.scale *= _tile / 32.0
	$Build.scale = $Woody.scale
	$Dust.scale = Vector2.ONE * 0.85 * _tile / 32.0
	$Kit.scale = Vector2.ONE * _tile * 0.75 / $Kit.texture.get_width()
	answer = reply
	var initial: int = saved.get("step", Step.ARRIVE)
	if initial <= Step.ASK and ANSWERS.has(answer):
		initial = Step.REPLY
	elif initial >= Step.REPLY and not ANSWERS.has(answer):
		initial = Step.ASK
	$Woody.position = _entry if initial == Step.ARRIVE else _site if initial >= Step.BUILD else _meeting
	if initial >= Step.BUILD:
		_player.position = _site + Vector2.RIGHT * _gap
	focus = _player.position.lerp($Woody.position, 0.5)
	_tent.visible = initial >= Step.READY
	show()
	set_process(true)
	_enter(initial, saved.get("page", 0))

func _enter(next: int, line := 0) -> void:
	step = next
	page = line
	_time = 0
	$Woody.stop_talking()
	$Woody.stand()
	_stride = 0.0
	$Woody.face_farmer(_player)
	$Kit.visible = step <= Step.BUILD
	$Kit.position = _meeting + FLOOR * _tile
	$Kit.offset = Vector2.ZERO
	$Kit.rotation = 0.0
	if step in [Step.ARRIVE, Step.INTRODUCE]:
		_carry(false)
	match step:
		Step.ARRIVE:
			$Woody.face_direction(Vector2.LEFT)
			_route = PackedVector2Array([_meeting])
		Step.INTRODUCE: _say(INTRO, Step.UNPACK)
		Step.UNPACK:
			_lower_roll(_meeting + FLOOR * _tile, 0.0)
		Step.OFFER_TENT: _say([OFFER], Step.ASK)
		Step.ASK:
			_dialogue.ask_tent(_choose)
		Step.REPLY:
			var mood := Greeting.WoodyMood.NEUTRAL
			if answer == "kind":
				mood = Greeting.WoodyMood.SHY
			elif answer == "small":
				mood = Greeting.WoodyMood.WORRIED
			_say(ANSWERS[answer], Step.PLAN_SITE, mood)
		Step.PLAN_SITE: _say(PLAN, Step.WALK)
		Step.WALK:
			# 같은 길을 따라 한 걸음 간격을 유지하고 모퉁이에서도 앞사람을 추월하지 않는다.
			_player.set_physics_process(false)
			_trail.clear_points()
			_trail.add_point(_start)
			_trail.add_point(_meeting)
			_trail.add_point(Vector2(_meeting.x, _site.y))
			_trail.add_point(_site)
			_distance = _trail.get_closest_offset(_player.position)
			$Woody.position = _trail.sample_baked(_distance + _gap)
			if _distance > 0.01:
				_time = PICKUP
				_carry(false)
		Step.EXIT:
			# 지켜보는 농부 뒤로 돌아서 북쪽 길을 따라 나간다.
			var lane := _site + Vector2.UP * _tile * 0.78
			var corner := Vector2(_player.grid.bed_rect.end.x * _tile + _tile * 0.8, lane.y)
			_route = PackedVector2Array([lane, corner, corner + Vector2.UP * _tile * 3.0])
		Step.BUILD:
			_player.set_physics_process(true)
			$Woody.hide()
			$Build.position = _site
			$Build.frame = 0
			$Build.show()
			_build_tent()
		Step.READY:
			$Build.hide()
			$Dust.hide()
			$Woody.show()
			_tent.texture = _finished_canvas
			_tent.show()
			var mood := Greeting.WoodyMood.NEUTRAL
			if page == 0:
				mood = Greeting.WoodyMood.HAPPY
			elif page == BUILT.size() - 1:
				mood = Greeting.WoodyMood.SHY
			_say(BUILT, Step.PAUSE, mood)
		Step.GOODBYE:
			$Woody.face_direction(Vector2.RIGHT)
			_say(["그럼, 갈게."], Step.EXIT)
	_player.face_guide($Woody.position)

func _say(lines: Array, after: Step, mood := Greeting.WoodyMood.NEUTRAL) -> void:
	page = clampi(page, 0, lines.size() - 1)
	var done := _enter.bind(step, page + 1) if page + 1 < lines.size() else _enter.bind(after)
	_dialogue.guest_dialogue("우디", Greeting.woody_portrait(mood), PackedStringArray([lines[page]]), done)
	if step != Step.GOODBYE:
		_dialogue.get_node("%Next").text = tr("다음")
		$Woody.start_talking(_player)

func _choose(id: String) -> void:
	answer = id
	_enter(Step.REPLY)
	answered.emit(id)

func _process(delta: float) -> void:
	_time += delta
	match step:
		Step.WALK:
			if _time < PICKUP:
				_lower_roll(_meeting + FLOOR * _tile, 1.0 - _time / PICKUP)
			else:
				_follow_trail(minf(delta, _time - PICKUP))
		Step.ARRIVE, Step.EXIT:
			if step == Step.ARRIVE and _time < 0.65:
				if _time > 0.32:
					$Woody.face_direction(Vector2.UP)
			else:
				_walk(delta)
		Step.UNPACK:
			var t := smoothstep(0, 0.38, _time)
			_lower_roll(_meeting + FLOOR * _tile, t)
			$Woody.position.y = _meeting.y + sin(t * PI) * 4
			if _time >= 0.5:
				_enter(Step.OFFER_TENT)
		Step.BUILD:
			_build_tent()
		Step.PAUSE:
			if _time > 0.28:
				$Woody.face_direction(Vector2.DOWN)
			if _time > 0.68:
				_enter(Step.GOODBYE)
	if step == Step.ARRIVE:
		_carry(_time > 0.32)
	var target: Vector2 = _player.position.lerp($Woody.position, 0.5)
	if step >= Step.BUILD and step < Step.EXIT:
		target = _site + Vector2(-0.22, -0.28) * _tile
	elif step == Step.EXIT:
		target = _player.position
	focus = focus.lerp(target, 1.0 - exp(-delta * 6.0))

# 꾸러미는 우디의 발 근처에서 앞뒤를 정하고, 그림만 어깨까지 올린다.
# 별도 Z층을 쓰면 집이나 나무 뒤에서 꾸러미만 앞으로 튀어나온다.
func _position_roll(center: Vector2, in_front: bool) -> void:
	var kit: Sprite2D = $Kit
	kit.position = $Woody.position + (Vector2.DOWN if in_front else Vector2.UP)
	kit.offset = kit.transform.affine_inverse() * center

func _carry(back: bool) -> void:
	var offset := Vector2(0, -0.68) if back else SHOULDER
	$Kit.rotation = 0.0 if back else 1.36
	var bob := 0.025 * absf(sin(_stride)) if step in [Step.WALK, Step.ARRIVE] else 0.0
	_position_roll($Woody.position + (offset + Vector2.UP * bob) * _tile, back)

func _lower_roll(ground: Vector2, t: float) -> void:
	var weight := smoothstep(0.0, 1.0, t)
	$Kit.rotation = 1.36 * (1.0 - weight)
	var center: Vector2 = ($Woody.position + SHOULDER * _tile).lerp(ground, weight)
	_position_roll(center + Vector2.UP * sin(weight * PI) * 0.10 * _tile, weight >= 0.36)

func _follow_trail(delta: float) -> void:
	var end := _trail.get_baked_length() - _gap
	_distance = minf(end, _distance + WALK_SPEED * _tile * delta)
	var lead := _trail.sample_baked(_distance + _gap)
	var direction: Vector2 = lead - $Woody.position
	_stride = $Woody.walk_by(direction, _tile)
	$Woody.position = lead
	_carry(direction.y < -absf(direction.x))
	_player.walk_with_guide(_trail.sample_baked(_distance))
	if _distance >= end:
		_enter(Step.BUILD)

func position_hammer(hammer: Sprite2D, peg: Sprite2D, pose: int, depth := 0.0) -> void:
	var top := PEG_TOP + Vector2.DOWN * depth
	peg.position = top - Vector2(7, 0)
	peg.region_rect.size.y = 22 - depth
	hammer.position = GRIPS[pose]
	hammer.scale = Vector2(1.65, -1.65)
	hammer.rotation = ANGLES[pose]
	if pose == 4:
		# 망치의 평평한 면을 말뚝 윗면에 맞추고 박히는 깊이만큼 따라간다.
		var face := Vector2(14, 5)
		var to_peg := top - hammer.position
		hammer.rotation = to_peg.angle() - face.angle()
		hammer.scale = Vector2(1, -1) * to_peg.length() / face.length()

func _build_tent() -> void:
	var stroke := floori(_time / STROKE)
	if stroke >= STROKES:
		_enter(Step.READY)
		return
	var phase := fmod(_time, STROKE) / STROKE
	# 준비, 들어 올리기, 정점, 내리치기, 접촉, 회수.
	var pose := 0
	for threshold in [0.12, 0.24, 0.41, HIT, 0.72]:
		if phase >= threshold:
			pose += 1
	$Build.frame = pose
	# 숙이는 프레임의 앞발을 준비 자세와 같은 곳에 고정한다.
	$Build.offset.x = -6 if pose == 4 else 0
	var elapsed := (phase - HIT) * STROKE
	var depth := DRIVE * (stroke + smoothstep(0.0, 0.07, elapsed))
	position_hammer($Build/Hammer, $Build/Peg, pose, depth)
	var frame := floori(elapsed * $Dust.sprite_frames.get_animation_speed(&"puff"))
	$Dust.visible = frame >= 0 and frame < $Dust.sprite_frames.get_frame_count(&"puff")
	if $Dust.visible:
		$Dust.frame = frame
		$Dust.flip_h = stroke % 2 == 1
		$Dust.position = $Build.position + Vector2(PEG_TOP.x, 4) * $Build.scale
	# 꾸러미를 내려놓고 나서 첫 타격 전에 말뚝이 보이게 한다.
	$Kit.visible = _time < 0.17
	$Build/Peg.visible = not $Kit.visible
	_tent.visible = not $Kit.visible
	if $Kit.visible:
		_lower_roll(_site + Vector2(-0.71, -0.20) * _tile, _time / 0.17)
	else:
		_tent.texture = PITCH[maxi(0, stroke if phase >= HIT else stroke - 1)]

func _walk(delta: float) -> void:
	var previous: Vector2 = $Woody.position
	var speed := _tile * WALK_SPEED
	$Woody.position = $Woody.position.move_toward(_route[0], speed * delta)
	_stride = $Woody.walk_by($Woody.position - previous, _tile)
	if step == Step.EXIT:
		$Woody.modulate.a = 1.0 - smoothstep(0.95, 1.42, _time)
	if $Woody.position == _route[0]:
		_route.remove_at(0)
		if _route.is_empty():
			if step == Step.EXIT:
				hide()
				set_process(false)
				step = Step.INACTIVE
				finished.emit()
			else:
				_enter(Step.INTRODUCE)
