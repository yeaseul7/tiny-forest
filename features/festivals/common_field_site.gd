extends Node2D

const Field := preload("res://features/festivals/common_field.gd")
const Shadow := preload("res://features/farm/ground_shadow.gd")
const Transitions := preload("res://assets/terrain/transition_layout.gd")
const POST := preload("res://assets/structures/wooden_fence.png")
const HOOK := preload("res://assets/items/life/rake.png")
const PEOPLE := [
	preload("res://assets/npcs/village_headman.png"),
	preload("res://assets/npcs/field_plaid.png"),
	preload("res://assets/npcs/field_hat.png"),
]
const GREETINGS := [
	"저 두 양반이 먼 데서 왔다네. 자네도 한 줄 거들어 보겠나?",
	"요 흙은 딱딱하지? 갈고리로 살살 당겨 봐.",
	"아이고, 손이 하나 더 생겼네. 저기 상자에 갈고리 하나 남았어.",
]
const NONE := Vector2i(-1, -1)
var game: Node
var field: Field
var player: Node2D
var view: Node2D
var crew: Array[Sprite2D] = []
var tools: Array[Sprite2D] = []
var truck: Sprite2D
var chest: Sprite2D
var hook: Sprite2D
var patches := {}
var hint := Label.new()
var bubble := preload("res://features/greeting/couple_ambient_bubble.tscn").instantiate()
var speaker: Sprite2D
var speech_left := 0.0
var greeted := {}
var elapsed := 0.0
var departing := -1.0
var built := false
var announce_arrival := false

func setup(scene: Node) -> void:
	game = scene
	field = game.grid.common_field
	player = game.get_node("Farm/Player")
	view = game.get_node("Farm/FarmView")
	position = Field.ORIGIN
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	game.get_node("HUD").add_child(bubble)
	game.get_node("HUD").add_child(hint)
	hint.theme_type_variation = &"FieldShortcutHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	field.raked.connect(_on_raked)
	advance(0.0)

func _art(parent: Node, texture: Texture2D, foot: Vector2, zoom := 1.0, clip := Rect2(), lift := 0.0, shade := 0) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	if clip.has_area():
		sprite.region_enabled = true
		sprite.region_rect = clip
	var height := clip.size.y if clip.has_area() else float(texture.get_height())
	sprite.position = foot
	sprite.scale = Vector2.ONE * zoom
	sprite.offset = Vector2(0, -height / 2.0 + lift)
	parent.add_child(sprite)
	if shade:
		Shadow.fit(sprite, Vector2(shade, clampf(shade / 4.0, 4, 10)) / zoom, Vector2.ZERO, true)
	return sprite

func _build() -> void:
	built = true
	var ground := Node2D.new()
	add_child(ground)
	for y in Field.BED.size.y:
		for x in Field.BED.size.x:
			var cell := Field.BED.position + Vector2i(x, y)
			var mask := 0
			for k in 8:
				if Field.BED.has_point(cell + view.NEIGHBORS[k]):
					mask |= 1 << k
			var variant: int = view.texture_variant(cell)
			var foot := Vector2(16 + 32 * x, 32 + 32 * y)
			var rect := Rect2(variant * 32, Transitions.INDEX_BY_MASK[mask] * 32, 32, 32)
			_art(ground, view.TILLED, foot, 1, rect).self_modulate = view.art.background_tint
			if cell in field.pending:
				var patch := _art(ground, view.UNTILLED, foot, 1, Rect2((variant % 4) * 32, 0, 32, 32))
				patch.self_modulate = view.art.background_tint * Color(1.12, 1.11, 1.04)
				_art(patch, preload("res://assets/field_events/field_weed.png"), Vector2(-1, -4), 1.35)
				patches[cell] = patch
	var rim := NinePatchRect.new()
	rim.texture = view.art.bed_rim
	rim.size = Vector2(Field.BED.size) * 32
	for side in 4:
		rim.set_patch_margin(side, 20)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.add_child(rim)
	for rail: Rect2 in Field.RAILS:
		for x in range(0, int(rail.size.x), 32):
			_art(self, POST, rail.position + Vector2(x + 16, 0), 1, Rect2(0, 0, 32, 20), 2)
		for x in range(0, int(rail.size.x) + 1, 32):
			_art(self, POST, rail.position + Vector2(x, 0), 1, Rect2(16, 20, 16, 24), 2)
	if field.complete:
		_mark_sites()
		return
	truck = _art(self, preload("res://assets/structures/field_truck.png"), Field.TRUCK)
	# 104×60 원화의 앞바퀴와 뒷바퀴는 바닥에 닿는 높이가 4px 다르다.
	Shadow.fit(truck, Vector2(100, 16), Vector2(-1, -7), true)
	for contact in [Vector2(-13, 0), Vector2(32, -4)]:
		var wheel := Node2D.new()
		wheel.position = contact
		wheel.show_behind_parent = true
		truck.add_child(wheel)
		Shadow.fit(wheel, Vector2(21, 5))
	chest = _art(self, preload("res://assets/structures/chest_closed.png"), Field.CHEST, 1, Rect2(), 7, 25)
	hook = _art(self, HOOK, Field.CHEST - Vector2(9, 0), 1.35)
	for i in PEOPLE.size():
		crew.append(_art(self, PEOPLE[i], Field.FEET[i], 0.4 if i == 0 else 0.5, Rect2(), 0, 18))

	# 손과 도구는 독립해서 움직인다. 인물의 발 위치는 고정한다.
	for i in [1, 2]:
		var tool := _art(crew[i], HOOK if i == 1 else preload("res://assets/items/life/root_spade.png"), Vector2(-14, -24), 1.35)
		tool.offset = Vector2.ZERO
		tools.append(tool)

func _mark_sites() -> void:
	for point in Field.POSTS:
		_art(self, POST, point, 0.8, Rect2(16, 20, 16, 24), 2, 10)

func _say(who: int, line: String) -> void:
	speaker = crew[who]
	speech_left = game._show_ambient_line(bubble, line)
	_position_line()

func _position_line() -> void:
	bubble.visible = speech_left > 0 and speaker != null and speaker.visible and game._world_feedback_visible()
	if bubble.visible:
		var top := speaker.get_global_transform_with_canvas().origin - Vector2(0, 46 * get_canvas_transform().get_scale().y)
		bubble.visible = get_viewport_rect().has_point(top)
		if bubble.visible:
			game._position_ambient(bubble, top)

func _on_raked(cell: Vector2i, milestone: String) -> void:
	patches[cell].queue_free()
	patches.erase(cell)
	hint.hide()
	if milestone != "":
		var changes: Dictionary = game.affinity.complete_delivery(milestone)
		for i in Field.VISITORS.size():
			var id: String = Field.VISITORS[i]
			if changes.has(id):
				game.get_node("AffinityFeedback").react(self, Field.FEET[i + 1] + Vector2.UP * 45, changes[id])
		_say(1, "이제 흙이 잘 부서지네." if not field.complete else "내년에 뿌리 내린 거 보러 와야겠어.")
		game._show_notice(tr("두 아저씨와 조금 더 가까워졌어요."))
	game._save_game()
	if field.complete:
		_mark_sites()
		for tool in tools:
			tool.hide()
		departing = 0.0

func _depart(delta: float) -> void:
	var before := departing
	departing += delta
	if before < 1.6 and departing >= 1.6:
		_say(2, "갈고리도 챙겼고, 이제 우리만 타면 되겠네.")
	if departing < 3.6:
		return
	chest.hide()
	hook.hide()
	var progress := clampf((departing - 3.6) / 2.6, 0, 1)
	for i in crew.size():
		var end := Field.TRUCK + Vector2(-30 + 14 * i, 5) if i else Vector2(201, 241)
		var step := sin(progress * 42 + i)
		crew[i].position = Field.FEET[i].lerp(end, progress) + Vector2.UP * absf(step) * 2
		crew[i].rotation = step * 0.045
		crew[i].modulate.a = 1.0 - smoothstep(0.85, 1.0, progress)
	if progress < 1:
		return
	var drive := departing - 6.2
	truck.position = Field.TRUCK + Vector2(-95 * drive * drive, 85 * smoothstep(0, 1.2, drive))
	truck.modulate.a = 1.0 - smoothstep(2.2, 2.6, drive)
	if drive >= 2.6:
		for node in crew + [truck, chest, hook]:
			node.queue_free()
		crew.clear()
		departing = -1
		bubble.hide()

func _set_borrowed(value: bool) -> void:
	if field.borrowed == value:
		return
	field.borrowed = value
	hook.visible = not value
	player.refresh_visual()

func _target() -> Vector2i:
	var best := NONE
	var distance := INF
	for cell in field.pending:
		var gap: float = player.position.distance_squared_to(game.grid.cell_center(cell))
		if gap <= 48 * 48 and gap < distance:
			best = cell
			distance = gap
	return best

func _prompt(text: String, point: Vector2) -> void:
	hint.text = text
	hint.reset_size()
	var screen := get_global_transform_with_canvas() * point
	hint.position = (screen - Vector2(hint.size.x * 0.5, hint.size.y)).clamp(Vector2.ONE * 4, get_viewport_rect().size - hint.size - Vector2.ONE * 4).round()
	hint.show()

func advance(delta: float) -> void:
	hint.hide()
	if not field.enabled or game.calendar.elapsed_days < Field.START_DAY:
		return
	if not built:
		var fresh := not field.started
		field.begin()
		_build()
		if fresh:
			# 날짜가 바뀌는 순간 현장에 있을 때만 트럭이 진입한다. 불러오기는 주차 상태로 시작한다.
			if game.is_node_ready() and Field.BOUNDS.grow(120).has_point(player.position):
				field.arrival_left = 2.4
			announce_arrival = true
			if game.is_node_ready():
				game._save_game()
			else:
				game._save_game.call_deferred()
	if announce_arrival and game._world_feedback_visible() and not game.get_node("HUD/Notice").visible:
		game._show_notice(tr("남서쪽 공동밭에 파란 트럭이 왔어요."))
		announce_arrival = false
	if field.complete and departing < 0:
		return
	speech_left -= delta
	_position_line()
	if departing >= 0:
		_depart(delta)
		return
	field.resting = game.calendar.period == game.calendar.Period.NIGHT or (game.weather != null and game.weather.id in [&"thunderstorm", &"typhoon"])
	if field.arrival_left > 0:
		field.arrival_left = maxf(0, field.arrival_left - delta)
		var distance := field.arrival_left / 2.4
		truck.position = Field.TRUCK + Vector2(320 * distance * distance, 74 * smoothstep(0, 0.55, distance))
		chest.visible = field.arrival_left == 0
		hook.visible = chest.visible
		for actor in crew:
			actor.visible = false
		if field.arrival_left > 0:
			return
	var visit = game.get_node("Farm/Headman/Visit")
	field.headman_present = visit.place == visit.Place.HOME and not game.get_node("FirstGreeting/Interior").visible
	elapsed += delta
	for i in crew.size():
		crew[i].visible = not field.resting and (i != 0 or field.headman_present)
		var bend := maxf(0, sin(elapsed * 2.4 + i * 2.1))
		crew[i].rotation = 0.07 * bend * (-1 if i == 2 else 1)
		crew[i].offset.y = -PEOPLE[i].get_height() * 0.5 + roundf(4 * bend)
		if i != 0:
			tools[i - 1].rotation = 0.5 + 0.8 * bend
			tools[i - 1].position.y = -22 + roundf(7 * bend)
	if not field.reserved(player.occupied_cell()) or player.placement.active() or field.resting or player.is_seated:
		_set_borrowed(false)
	if not field.reserved(player.occupied_cell()):
		greeted.clear()
		return
	if player.get_node("Tilling").is_working():
		speech_left = 0
		bubble.hide()
		return
	if not game._world_feedback_visible() or player.interaction_blocked or game.editor.visible or player.is_seated or player.placement.active():
		return
	var foot := player.position - position
	if field.resting:
		_prompt(tr("지금은 쉬는 시간이에요."), foot + Vector2.UP * 53)
		return
	for i in crew.size():
		if not field.borrowed and not greeted.has(i) and crew[i].visible and speech_left <= 0 and foot.distance_to(Field.FEET[i]) < 78:
			greeted[i] = true
			_say(i, GREETINGS[i])
	var target := _target()
	if speech_left > 0 and bubble.visible and foot.distance_to(Field.CHEST) > 52:
		return
	if not field.borrowed and foot.distance_to(Field.CHEST) <= 52:
		_prompt(tr("Space · 갈고리 집기"), Field.CHEST + Vector2.UP * 38)
	elif field.borrowed and target != NONE:
		_prompt(tr("Space · 밭 갈기"), foot + Vector2.UP * 49)
	elif field.borrowed:
		_prompt(tr("남은 흙 %d칸") % field.pending.size(), foot + Vector2.UP * 49)
	elif speech_left <= 0:
		_prompt(tr("밭 오른쪽 상자에서 갈고리를 집으세요."), foot + Vector2.UP * 49)

func interact(event: InputEvent) -> bool:
	if not field.started or field.complete or field.resting or field.arrival_left > 0 or not field.reserved(player.occupied_cell()):
		return false
	var foot := player.position - position
	var clicked := event is InputEventMouseButton
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position if clicked else foot
	var cell: Vector2i = game.grid.cell_at(position + point) if clicked else _target()
	if not field.borrowed and foot.distance_to(Field.CHEST) <= 52 and (not clicked or Rect2(Field.CHEST - Vector2(30, 37), Vector2(50, 47)).has_point(point)):
		_set_borrowed(true)
		bubble.hide()
		speech_left = 0
		return true
	if cell in field.pending:
		if not field.borrowed:
			game._show_notice(tr("밭 오른쪽 상자에서 갈고리를 집으세요."))
		elif not player.get_node("Tilling").try_common_rake(cell):
			game._show_notice(tr("흙 가까이 다가가세요."))
		else:
			hint.hide()
			bubble.hide()
			speech_left = 0
		return true
	for i in crew.size():
		if crew[i].visible and foot.distance_to(Field.FEET[i]) < 64 and (not clicked or Rect2(Field.FEET[i] - Vector2(14, 44), Vector2(28, 48)).has_point(point)):
			_say(i, GREETINGS[i])
			return true
	return field.borrowed
