extends RefCounted

# 받침대 전수는 제작법으로, 모닥불 방문은 호감도 답변으로 완료 여부를 확인한다.
const Calendar = preload("res://game/game_calendar.gd")
const BLOCK := "recipe_chopping_block"
const FIRE := "recipe_campfire"
const FIRE_VISIT_HOUR := 16
const FIRE_VISIT_GAP := 30.0
const BLOCK_LINES := [
	"어, 벌써 나무도 벤 거야?",
	"그 정도면 장작도 만들어 볼 수 있겠네.",
	"장작 팰 땐 받침대가 있어야 편해. 만드는 법 알려 줄게.",
	"장작 받침대 제작법을 배웠습니다.",
	"나중에 시간 나면 한번 만들어 봐.",
]
const FIRE_LINES := [
	"오, 장작도 만들어 놨네.",
	"밤엔 좀 춥지? 텐트 앞에 모닥불 하나 피워 봐.",
	"불 피우게 되면 나도 한번 불러 줘.",
	"…그냥, 장작불 보는 걸 좋아하거든.",
]
enum Step { IDLE, ARRIVE, TALK, LEAVE }
var step := Step.IDLE
var remaining := 0.0
var pending_reply := ""
var actor: Sprite2D
var _player: Node2D
var inventory: RefCounted:
	get: return _player.inventory
var _affinity: RefCounted
var _dialogue: CanvasLayer
var _start: Vector2
var _end: Vector2
var _lines: Array
var _time := 0.0
var _retry := 0.0
signal started
signal finished

func setup(player: Node2D, dialogue: CanvasLayer, body: Sprite2D, affinity: RefCounted, saved: Dictionary) -> void:
	_player = player
	_dialogue = dialogue
	_affinity = affinity
	actor = body
	actor.set_process(false)
	actor.hide()
	remaining = saved.get("remaining", 0.0)
	pending_reply = saved.get("pending_reply", "")
	# 이전 저장의 반나절 대기만 줄이고 텐트 설치 후 첫 방문 대기는 보존한다.
	if inventory.progression.learned.has(BLOCK) and not _affinity.answered("fire_reply"):
		remaining = minf(remaining, FIRE_VISIT_GAP)

func snapshot() -> Dictionary:
	return {"remaining": remaining, "pending_reply": pending_reply}

func reply_prompt() -> String:
	return BLOCK_LINES[-1] if pending_reply == "block_reply" else FIRE_LINES[-1]

static func valid(data: Variant) -> bool:
	return data is Dictionary and data.get("remaining") is float \
		and data.get("pending_reply", "") in ["", "block_reply", "fire_reply"] \
		and is_finite(data.remaining) and data.remaining >= 0.0 and data.remaining <= Calendar.DAY_SECONDS

func after_tent() -> void:
	remaining = Calendar.DAY_SECONDS

func teach_block() -> bool:
	if not inventory.progression.learn_recipe(BLOCK):
		return false
	pending_reply = "block_reply"
	# 전수 직후 자동 저장에도 간격을 남기고, 퇴장 후부터 차감한다.
	remaining = FIRE_VISIT_GAP
	return true

func block_ready(inv: RefCounted) -> bool:
	return not inv.progression.learned.has(BLOCK) and inv.progression.history.count("chop") > 0

func active() -> bool:
	return step != Step.IDLE

func tick(delta: float, available: bool, fire_visit_time: bool) -> void:
	if active():
		_advance(delta)
		return
	if remaining > 0.0 and pending_reply.is_empty():
		if _dialogue.talking_to_woody and inventory.progression.learned.has(BLOCK):
			return
		remaining = maxf(0.0, remaining - delta)
		if remaining > 0.0:
			return
	_retry -= delta
	if _retry > 0.0 or not available:
		return
	var grid = _player.grid
	var here: Vector2i = _player.occupied_cell()
	if not grid.home.has_point(here) or grid.is_farmland(here):
		return
	var inv = _player.inventory
	var history = inv.progression.history
	if not pending_reply.is_empty():
		# 전수 직후 저장했다면 제작법은 다시 주지 않고 답변만 이어 간다.
		_lines = [reply_prompt()]
	elif block_ready(inv):
		_lines = BLOCK_LINES
	elif fire_visit_time and inv.progression.learned.has(BLOCK) and not _affinity.answered("fire_reply") and history.count("split", "wood") > 0:
		_lines = FIRE_LINES
	else:
		return
	if not _find_space(grid, here):
		_retry = 0.5
		return
	step = Step.ARRIVE
	_time = 0.0
	_player.greeting_open = true
	_player.face_guide(_end)
	actor.position = _start
	actor.modulate.a = 0.0
	actor.show()
	started.emit()

func _find_space(grid: RefCounted, here: Vector2i) -> bool:
	var directions := [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]
	for side: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var spot := here + side
		_end = grid.cell_center(spot)
		if grid.is_farmland(spot) or grid.has_storage_at(spot) or not grid.can_move(here, spot) or _end.distance_to(_player.position) < grid.tile_size * 0.75:
			continue
		for approach: Vector2i in directions:
			var last := spot
			for i in 3:
				var next := last + approach
				if next == here or not grid.can_move(last, next) or grid.is_farmland(next):
					break
				last = next
			if last != spot:
				_start = grid.cell_center(last)
				return true
	return false

func _advance(delta: float) -> void:
	_time += delta
	match step:
		Step.ARRIVE, Step.LEAVE:
			var target := _end if step == Step.ARRIVE else _start
			actor.walk(_time * 10.0, target - actor.position)
			actor.position = actor.position.move_toward(target, _player.grid.tile_size * 2.7 * delta)
			actor.modulate.a = minf(1.0, actor.position.distance_to(_start) / (_player.grid.tile_size * 0.6))
			if actor.position == target:
				if step == Step.LEAVE:
					actor.hide()
					step = Step.IDLE
					finished.emit()
				else:
					_say()

func _say() -> void:
	step = Step.TALK
	if _lines == FIRE_LINES:
		pending_reply = "fire_reply"
	actor.start_talking(_player)
	_player.face_guide(actor.position)
	_dialogue.guest_dialogue("우디", _dialogue.woody_portrait(_dialogue.WoodyMood.HAPPY), PackedStringArray(_lines), _leave)

func _leave() -> void:
	actor.stop_talking()
	step = Step.LEAVE
	_time = 0.0
