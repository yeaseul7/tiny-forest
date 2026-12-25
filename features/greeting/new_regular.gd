extends "res://features/greeting/resident_visit.gd"

## 새로운 단골손님. 첫 주문과 분리해서 방문 중인 단계만 저장한다.
signal started
signal answered(answer: String)
signal finished

const Shop := preload("res://features/shop/seed_shop.gd")
const DELAY := 10.0
const FIELD_GLANCE := 0.34
const TENT_GLANCE := 0.68
const INTRO := [
	"안녕하세요! 오늘 이사 오셨다는 분이시죠?",
	"마을에 작은 가게 하나 보이죠? 제가 거기 주인이에요!",
	"새로운 이웃이 생겼다는데 가만히 있을 수가 있어야죠!",
]
const TENT := "오, 우디가 벌써 지낼 곳도 마련해 줬나 보네요."
const ANSWERS := {
	"regular": ["하하! 이거 벌써 좋은 단골손님이 생긴 것 같은데요?", "오실 때마다 제가 잘 챙겨 드릴게요!"],
	"goods": ["씨앗부터 제작법까지, 농장 생활에 필요한 물건은 이것저것 갖춰 놓고 있답니다."],
	"craft": ["아이고, 시작부터 경쟁자가 생겼네요! 하하.", "그래도 직접 만들기 어려운 물건이 생기면 찾아오세요."],
}
const MARKET := [
	"참, 이장님께서 시금치 씨앗을 좀 주셨다고 들었어요.",
	"잘 키우셔서 남는 시금치는 저희 가게로 가져오세요.",
	"참, 나뭇가지랑 목재도 제가 사요. 남으면 가져오세요!",
	"아이고, 제가 가게를 너무 오래 비웠네요.",
	"한번 놀러 오세요. 구경하는 건 공짜니까요!",
	"그럼 가게에서 또 봬요, %s님!",
]
enum Step { OFF, WAIT, WAVE, APPROACH, HELLO, LOOK, HOME, ASK, REPLY, SELL, BYE, RETURN }
var step := Step.OFF
var page := 0
var answer := ""
var elapsed := 0.0
var _dialogue: CanvasLayer
var _player: Node2D
var _entry: Vector2

func setup(body: Sprite2D, residents: Node, dialogue: CanvasLayer) -> void:
	if body == null:
		return
	# 걷기 시트의 두 발이 모인 자세로 대화한다.
	body.facing_frames[&"left"] = 1
	body.facing_frames[&"right"] = 1
	body.facing_frames[&"up"] = 1
	_dialogue = dialogue
	_player = residents.player
	var grid = _player.grid
	var road: PackedVector2Array = grid.village_paths.shop.duplicate()
	road.reverse()
	if not road.is_empty():
		road.remove_at(road.size() - 1)
	_entry = grid.cell_center(grid.boundary.gate_cell()) + (Vector2.RIGHT if grid.boundary.east_gate else Vector2.DOWN) * grid.tile_size * 1.6
	road.insert(0, _entry)
	configure(body, residents, grid.shop_door, _entry, road)
	walk_tiles_per_second = 3.2
	stride_tiles = 1.45
	arrived.connect(_arrive)

func schedule() -> void:
	if _actor != null and step == Step.OFF:
		step = Step.WAIT
		elapsed = 0.0

func active() -> bool:
	return step >= Step.WAVE and step <= Step.BYE

func event_state() -> Dictionary:
	var data := {"step": step, "elapsed": elapsed, "page": page}
	if step >= Step.WAVE:
		data["meeting"] = meeting
		data["visit"] = snapshot()
	return data

func restore_event(data: Dictionary, reply: String) -> void:
	if _actor == null:
		return
	if data.is_empty():
		if reply.is_empty():
			schedule()
		return
	var saved: int = data.step
	if saved == Step.WAIT:
		schedule()
		elapsed = data.elapsed
		return
	answer = reply
	meeting = data.meeting
	if saved == Step.RETURN:
		step = Step.RETURN
		restore_place(data.visit.foot, data.visit)
		return
	_lock()
	wait_at_field(data.visit.foot)
	if saved == Step.WAVE:
		# 입구에서 인사 중이던 이전 저장도 곧바로 걸어온다.
		_start_approach(_route_to(meeting))
		return
	if saved == Step.APPROACH:
		approach_from(data.visit.foot)
		restore_journey(data.visit)
	# 이전 저장의 무대사 둘러보기 단계도 텐트 대사 안에서 재생한다.
	_enter(Step.HOME if saved == Step.LOOK else saved, data.page)

static func valid_state(data: Variant, relationships: Variant) -> bool:
	if not data is Dictionary or not data.get("step") is int or data.step < Step.WAIT or data.step > Step.RETURN:
		return false
	if not data.get("elapsed") is float or not is_finite(data.elapsed) or not data.get("page") is int or data.page < 0:
		return false
	if not relationships is Dictionary or not relationships.get("answers") is Dictionary:
		return false
	var replies: Dictionary = relationships.answers
	# 텐트 이벤트 도입 전 저장에도 첫 수확 후 가게 주인이 방문한다.
	if data.elapsed < 0.0:
		return false
	if data.step >= Step.REPLY:
		if not ANSWERS.has(replies.get("new_regular")):
			return false
	elif replies.has("new_regular"):
		return false
	if data.step == Step.WAIT:
		return true
	if not data.get("meeting") is Vector2 or not data.meeting.is_finite() or not data.get("visit") is Dictionary:
		return false
	var place_id := Place.TO_HOME if data.step == Step.RETURN else (Place.TO_FARM if data.step == Step.APPROACH else Place.FARM)
	return data.visit.get("place") == place_id and data.visit.get("foot") is Vector2 and data.visit.foot.is_finite()

func _lock() -> void:
	_player.greeting_open = true
	_actor.set_process(false)
	started.emit()

func _try_visit() -> void:
	# 길이 막힌 배치에서는 플레이어를 잠그기 전에 만날 자리를 다시 찾는다.
	wait_at_field(_entry)
	var toward := (_actor.position - _player.position).normalized()
	for direction: Vector2 in [toward, Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var spot: Vector2 = _player.position + direction * _grid.tile_size * 1.15
		if not _grid.walk_to(_player.position, spot).is_equal_approx(spot):
			continue
		var route := _route_to(spot)
		if not route.is_empty():
			meeting = spot
			_lock()
			_start_approach(route)
			return
	wait_at_home()
	elapsed = DELAY - 1.0

func _start_approach(route: PackedVector2Array) -> void:
	approach_from(_actor.position)
	_detour = route
	_enter(Step.APPROACH)

func tick(delta: float, available: bool, can_start := true) -> void:
	if step == Step.OFF or step == Step.RETURN:
		return
	if step == Step.WAIT:
		# 수확 안내를 본 것만으로는 판매할 작물이 생기지 않는다.
		if _player.inventory.progression.history.count("harvest") == 0:
			elapsed = 0.0
			return
		if available:
			elapsed = minf(DELAY, elapsed + delta)
			if can_start and elapsed >= DELAY and _player.position.distance_to(_entry) <= 8 * _grid.tile_size:
				_try_visit()
		return
	var previous := elapsed
	elapsed += delta
	match step:
		Step.BYE:
			_actor.advance_idle(delta, false)
			if elapsed >= 0.95:
				_actor.stand()
				_actor.set_process(true)
				step = Step.RETURN
				mission_given(Report.AT_HOME)
				finished.emit()
		Step.APPROACH:
			if elapsed > 6.0 and _retry > 0.0:
				# 다가오던 길이 막히면 그 자리에서 인사를 건넨다.
				wait_at_field(_actor.position)
				_enter(Step.HELLO)
		Step.HOME:
			var turn_back := FIELD_GLANCE + TENT_GLANCE
			if elapsed >= turn_back and previous < turn_back:
				_actor.start_talking(_player)
			elif elapsed >= FIELD_GLANCE and previous < FIELD_GLANCE:
				_actor.face_direction(_grid.cabin_door - _actor.position)

func _field_glance() -> Vector2:
	var field: Vector2 = _grid.cell_center(_grid.bed_rect.get_center()) - _actor.position
	var tent: Vector2 = _grid.cabin_door - _actor.position
	# 밭과 텐트가 같은 축이면 옆을 먼저 보고 텐트 쪽으로 돈다.
	if (absf(field.x) > absf(field.y)) == (absf(tent.x) > absf(tent.y)):
		if absf(tent.x) > absf(tent.y):
			return Vector2.UP if field.y < 0 else Vector2.DOWN
		return Vector2.LEFT if field.x < 0 else Vector2.RIGHT
	return field

func _arrive(where: int) -> void:
	if where == Place.FARM:
		_enter(Step.HELLO)
	elif where == Place.HOME:
		step = Step.OFF

func focus() -> Vector2:
	return _player.position.lerp(_actor.position, 0.5)

func _enter(next: int, line := 0) -> void:
	step = next
	page = line
	elapsed = 0.0
	_actor.stop_talking()
	_player.face_guide(_actor.position)
	match step:
		Step.BYE:
			_actor.stand()
			_actor.play_action()
		Step.HELLO: _say(INTRO, Step.HOME, Shop.Mood.HAPPY)
		Step.HOME: _say([TENT], Step.ASK, Shop.Mood.SURPRISED)
		Step.ASK:
			_actor.start_talking(_player)
			_dialogue.ask_shop_visit(Shop.portrait_for(Shop.Mood.HAPPY), _choose)
		Step.REPLY:
			var mood := Shop.Mood.NEUTRAL
			if answer == "regular":
				mood = Shop.Mood.HAPPY
			elif answer == "craft" and page == 0:
				mood = Shop.Mood.SURPRISED
			_say(ANSWERS[answer], Step.SELL, mood)
		Step.SELL:
			var mood := Shop.Mood.NEUTRAL
			if page == 3:
				mood = Shop.Mood.SURPRISED
			elif page > 3:
				mood = Shop.Mood.HAPPY
			_say(MARKET, Step.BYE, mood)

func _say(lines: Array, after: Step, mood: int) -> void:
	page = clampi(page, 0, lines.size() - 1)
	var done := _enter.bind(step, page + 1) if page + 1 < lines.size() else _enter.bind(after)
	_dialogue.guest_dialogue("상점 아저씨", Shop.portrait_for(mood), PackedStringArray([lines[page]]), done)
	if after != Step.BYE or page < lines.size() - 1:
		_dialogue.get_node("%Next").text = tr("다음")
	if step == Step.HOME:
		_actor.face_direction(_field_glance())
	else:
		_actor.start_talking(_player)

func _choose(id: String) -> void:
	answer = id
	_enter(Step.REPLY)
	answered.emit(id)
