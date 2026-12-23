extends Label

enum Step { SOIL = 1, TILLED = 2, PLANTED = 4, WATERED = 8, RIPE = 16 }
const ALL := 31
const DURATION := 4.0
const EXHAUSTED := "기력이 다 떨어졌어요. R을 눌러 쉬세요."
const RESTING := "휴식 중 · R로 일어나기"
const MESSAGES := {
	Step.SOIL: "먼저 흙을 갈아 볼까요?",
	Step.TILLED: "좋아요! 씨앗을 골라 심어 볼까요?",
	Step.PLANTED: "씨앗이 목말라요. 물뿌리개로 물을 주세요!",
	Step.WATERED: "이제 싹이 자랄 때까지 기다려 봐요.",
	Step.RIPE: "다 자랐어요! 첫 수확을 해 볼까요?",
}

# 첫 수확 이벤트가 사용하는 seen과 분리해 다른 안내가 방문 시점을 바꾸지 않게 한다.
enum Tip { NONE = 0, TWIG = 1, STONE = 2, SHAKE = 4, CHOP = 8, SLOT = 16, BENCH = 32, SHOP = 64, BAG = 128, SKILL = 256, WEED = 512 }
const TIPS := {
	Tip.TWIG: "떨어진 나뭇가지를 주워 볼까요?",
	Tip.STONE: "돌멩이도 주워 두면 쓸모가 많아요!",
	Tip.SHAKE: "나무를 살짝 흔들어 볼까요?",
	Tip.CHOP: "손도끼로 작은 나무를 베어 봐요.",
	Tip.SLOT: "제작대를 골라 놓을 자리를 찾아봐요.",
	Tip.BENCH: "제작대에서 뭘 만들 수 있을까요?",
	Tip.SHOP: "상점에 들어가 작물을 팔아 볼까요?",
	Tip.BAG: "가방에 어떤 물건이 모였을까요?",
	Tip.SKILL: "실력이 늘었어요! 숙련도를 살펴봐요.",
	Tip.WEED: "잡초를 뽑아 비료 재료로 써 봐요!",
}
var field_seen := 0
var pending := 0
var _tip := Tip.NONE
var _ui: Control
var _space := ""
var _compact := false
var _message := ""

@onready var action_key: Label = $"../FarmActionKey"
var _tilled := false
var _planted := false
var _harvested := false
var seen := 0
var _remaining := 0.0

func _ready() -> void:
	language = preload("res://features/ui/dialogue_wrap.gd").language()
	_space = _binding(&"use_tool")
	action_key.text = _space

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		language = preload("res://features/ui/dialogue_wrap.gd").language()
		if not _message.is_empty():
			text = tr(_message)

func _binding(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode if event.physical_keycode else event.keycode)
	return ""

func configure(ui: Control, grid: RefCounted, bench: Control, shop: Control) -> void:
	_ui = ui
	grid.workbench_placed.connect(_learn.bind(Tip.SLOT))
	for pair in [[ui.panel, Tip.BAG], [ui.skills_panel, Tip.SKILL], [bench, Tip.BENCH], [shop, Tip.SHOP]]:
		var window: Control = pair[0]
		var tip: int = pair[1]
		window.visibility_changed.connect(func():
			if window.visible:
				_learn(tip)
		)
	var work := ui.player.get_node("Tilling") as Node
	# 첫인사 직후에는 슬롯 배치가 안내보다 늦게 끝날 수 있다.
	ui.quick_bar.sort_children.connect(func():
		if _tip == Tip.SLOT:
			_show_bench_slot()
	)
	work.weed_collected.connect(func(_cell, _icon): _learn(Tip.WEED))
	work.tree_shaken.connect(func(_cell): _learn(Tip.SHAKE))
	work.wood_collected.connect(func(_cell, _icon, _amount):
		if work.active_action == "chop": _learn(Tip.CHOP)
	)
	grid.forage_gathered.connect(func(_cell, item):
		if item.id == "twig": _learn(Tip.TWIG)
		if item.id == "pebble": _learn(Tip.STONE)
		queue_tip(Tip.BAG)
	)

func queue_tip(tip: int) -> void:
	if not (field_seen & tip):
		pending |= tip

func _learn(tip: int) -> void:
	field_seen |= tip
	pending &= ~tip
	if _tip == tip:
		dismiss()

func dismiss() -> void:
	action_key.hide()
	action_key.self_modulate.a = 1.0
	hide()
	_tip = Tip.NONE

func fit_panel(compact: bool) -> void:
	_compact = compact
	# 단축키 안내는 좁은 화면에서도 퀵슬롯 바로 위에 붙인다.
	var slot_gap := 40 if _tip == Tip.BAG else 20 if _tip == Tip.SLOT else 0
	var top := compact and _tip not in [Tip.SLOT, Tip.SKILL, Tip.BAG, Tip.SHOP]
	grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
	var field: Control = get_parent().get_parent()
	var requests: Control = field.get_node("RequestCorner")
	var width := 292.0
	var x := (field.size.x - width) * 0.5
	if top and requests.get_node("ActiveRequest").is_visible_in_tree():
		x = maxf(x, requests.get_rect().end.x + 6)
		width = minf(width, field.size.x - x - 8)
	size.x = width
	size.y = get_combined_minimum_size().y
	position.x = roundf(x) - get_parent().position.x
	position.y = 48 - get_parent().position.y if top else 1 - size.y - slot_gap

func restore(saved: Dictionary, history: RefCounted) -> void:
	if saved.get("field_hints") is int:
		field_seen = saved.field_hints & ((Tip.WEED << 1) - 1)
		if saved.get("pending_hints") is int:
			pending = saved.pending_hints & (Tip.BAG | Tip.SKILL) & ~field_seen
	elif not saved.is_empty():
		# 구버전 농장에서 이미 해 본 일은 다시 가르치지 않는다.
		if history.count("gather", "twig"): field_seen |= Tip.TWIG
		if history.count("gather", "pebble"): field_seen |= Tip.STONE
		if history.count("shake"): field_seen |= Tip.SHAKE
		if history.count("chop"): field_seen |= Tip.CHOP
		if history.count("place", "workbench"): field_seen |= Tip.BENCH
		if history.count("sell") or history.count("buy"): field_seen |= Tip.SHOP
		if history.count("harvest") or history.count("gather"): field_seen |= Tip.BAG
	# 이전 저장에서는 시간 경과나 배치 모드 진입만으로도 SLOT이 기록됐다.
	if history.count("place", "workbench"):
		field_seen |= Tip.SLOT
	else:
		field_seen &= ~Tip.SLOT
	# 비로 물주기를 건너뛰어도 첫 수확이 끝나면 안내 전체를 마친다.
	_tilled = history.count("till") > 0
	_planted = history.count("plant") > 0
	_harvested = history.count("harvest") > 0
	if _harvested:
		seen = ALL
		return
	if not (field_seen & Tip.SLOT):
		# 이전 버전에서 설치 전에 표시한 안내도 현재 밭 상태에 맞춰 다시 판단한다.
		seen = Step.SOIL if _tilled else 0
		return
	if saved.get("farm_hints") is int:
		seen = saved.farm_hints & ALL
		return
	if _planted:
		seen = Step.SOIL | Step.TILLED | Step.PLANTED
	elif _tilled:
		seen = Step.SOIL | Step.TILLED
	if history.count("water") > 0:
		seen |= Step.WATERED

func completed(action: String, watered: bool) -> void:
	match action:
		"till":
			_tilled = true
			seen |= Step.SOIL
			_present(Step.TILLED)
		"plant":
			_planted = true
			if watered:
				# 비 또는 먼저 준 물로 이미 성장 중인 칸이다.
				_present(Step.WATERED)
			else:
				_present(Step.PLANTED)
		"water":
			_present(Step.WATERED)
		"harvest":
			_harvested = true
			seen = ALL
			if _tip != Tip.SLOT:
				dismiss()
			queue_tip(Tip.BAG)

func advance(delta: float, player: Node2D, available: bool, free := true, suggest_bench := false) -> void:
	if not available or (player.is_seated and not player.on_ground):
		dismiss()
		return
	# 기력 표시가 0인 동안에는 첫 작업 안내보다 휴식 방법을 먼저 보여 준다.
	if player.on_ground or player.stamina.exhausted:
		var message := RESTING if player.on_ground else EXHAUSTED
		if not visible or _message != message:
			dismiss()
			_show_message(message)
		return
	if visible and _message in [EXHAUSTED, RESTING]:
		dismiss()
	# 이동과 작업 중에도 첫 설치 안내를 유지하고, 다른 안내는 설치 후에 처리한다.
	if suggest_bench:
		_show_bench_slot()
		return
	if _tip == Tip.SLOT:
		dismiss()
	if visible:
		_remaining -= delta
		modulate.a = smoothstep(0.0, 0.35, _remaining)
		if _remaining <= 0:
			hide()
	var work = player.get_node("Tilling")
	var idle: bool = free and not player.is_moving and not work.is_working()
	# 자라는 포기의 잡초는 일반 작업 포커스가 없어도 Space로 뽑을 수 있다.
	if idle:
		var weed: Vector2i = work.weed_target()
		if weed != work.NO_CELL:
			if (_tip == Tip.WEED or not (field_seen & Tip.WEED)) and work.can_pull_weed(weed) \
					and player.stamina.current >= player.stamina.work_cost("weed_pull", player.bare_hands_tool, 0):
				_start_tip(Tip.WEED, _space)
				_point_at(player, player.grid.weed_base(weed), 24.0)
			else:
				dismiss()
			return
	# 현장 작업이 우선이고, 가방·승급은 다른 안내가 끝난 뒤 빈 순간에만 꺼낸다.
	var target := _field_tip(player, work) if idle else Tip.NONE
	if target != Tip.NONE:
		_present_field(target, player, work)
		return
	if _tip != Tip.NONE and (not idle or work.field_action != &"" or _tip not in [Tip.SKILL, Tip.BAG] or not visible):
		dismiss()
	if _tip == Tip.NONE and field_seen & Tip.SLOT:
		_update_key(player, work, idle and not _harvested)
		if not _harvested and not (seen & Step.SOIL and seen & Step.RIPE):
			_check_farm(player)
	if not idle or visible or action_key.visible or work.field_action != &"":
		return
	if _ui.get_node("%SkillTip").visible:
		return
	if pending & Tip.SKILL:
		_present_shortcut(Tip.SKILL, &"skills_toggle", _ui.get_node("%SkillsButton"))
	elif pending & Tip.BAG:
		_present_shortcut(Tip.BAG, &"inventory_toggle", _ui.quick_bar)

func _show_bench_slot() -> void:
	var slot: int = _ui.inventory.quick_index("workbench")
	if slot < 0:
		# 가방으로 옮긴 경우 이전 칸을 가리키지 않는다.
		_start_tip(Tip.SLOT, "")
		action_key.hide()
		return
	action_key.show()
	_present_shortcut(Tip.SLOT, "quick_slot_%d" % (slot + 1), _ui.quick_slots[slot])

func _field_tip(player: Node2D, work: Node) -> Tip:
	var tip := Tip.NONE
	match work.field_action:
		&"shop": tip = Tip.SHOP
		&"bench": tip = Tip.BENCH
		&"work":
			if not player.grid.tree_feet.has(work.selected_cell) and not player.grid.forage.has(work.selected_cell):
				return Tip.NONE
			match work.tutorial_action():
				"gather":
					match player.grid.forage[work.selected_cell].id:
						"twig": tip = Tip.TWIG
						"pebble": tip = Tip.STONE
				"shake": tip = Tip.SHAKE
				"chop":
					if player.inventory.selected_id() == "axe":
						tip = Tip.CHOP
	return tip if tip == _tip or not (field_seen & tip) else Tip.NONE

func _start_tip(tip: Tip, binding: String) -> void:
	if _tip == tip:
		return
	_tip = tip
	# 제작대는 실제 설치가 끝났을 때만 완료로 기록한다.
	if tip != Tip.SLOT:
		field_seen |= tip
	pending &= ~tip
	# 퀵슬롯과 숙련도 버튼에는 이미 단축키가 있어 자식 화살표만 보인다.
	action_key.self_modulate.a = 0.0 if tip in [Tip.SLOT, Tip.SKILL] else 1.0
	action_key.text = binding
	action_key.show()
	_show_message(TIPS[tip])

func _present_field(tip: Tip, player: Node2D, work: Node) -> void:
	_start_tip(tip, _space)
	var grid = player.grid
	var target: Vector2 = grid.cell_center(work.selected_cell)
	var gap := 14.0
	match tip:
		Tip.SHAKE, Tip.CHOP:
			target = grid.tree_feet[work.selected_cell]
			gap = 40.0
		Tip.BENCH:
			target = grid.bench_bounds.get_center()
			gap = 32.0
		Tip.SHOP:
			target = grid.shop_door
			gap = 70.0
	_point_at(player, target, gap)

func _present_shortcut(tip: Tip, action: StringName, target: Control) -> void:
	_start_tip(tip, _binding(action))
	var to_local: Transform2D = action_key.get_parent().get_global_transform_with_canvas().affine_inverse()
	var box: Rect2 = to_local * target.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, target.size)
	var arrow := action_key.get_node("Arrow") as Label
	if tip == Tip.SKILL:
		arrow.text = "▶"
		arrow.position = Vector2(action_key.size.x * 0.5 + 8, 3)
		action_key.position = Vector2(box.position.x - action_key.size.x - 16, box.get_center().y - 10).round()
	else:
		arrow.text = "▼"
		arrow.position = Vector2(0, 20)
		action_key.position = Vector2(box.get_center().x - action_key.size.x * 0.5, box.position.y - 36).round()

func _check_farm(player: Node2D) -> void:
	var grid = player.grid
	var origin: Vector2i = player.occupied_cell()
	var step := 0
	for y in range(origin.y - 1, origin.y + 2):
		for x in range(origin.x - 1, origin.x + 2):
			var cell := Vector2i(x, y)
			if not grid.is_farmland(cell) or grid.has_weed(cell):
				continue
			var center: Vector2 = grid.cell_center(cell)
			if player.position.distance_to(center) > grid.tile_size * 1.25 or grid.crosses_fence(player.position, center):
				continue
			if grid.can_harvest(cell):
				_present(Step.RIPE)
				return
			# 제작대보다 먼저 농사를 지었다면 주변에서 가장 진행된 칸부터 안내한다.
			if grid.planted_crop(cell) != null:
				step = maxi(step, Step.WATERED if grid.is_watered(cell) else Step.PLANTED)
			elif not _planted and grid.can_plant(cell):
				step = maxi(step, Step.TILLED)
			elif grid.can_till(cell):
				step = maxi(step, Step.SOIL)
	if step:
		_present(step)

# 4초짜리 문구와 달리 키는 아직 끝내지 않은 첫 작업을 따라간다.
func _update_key(player: Node2D, work: Node, free: bool) -> void:
	if not free or _space.is_empty() or not player.grid.is_farmland(work.selected_cell):
		action_key.hide()
		return
	var action: String = work.tutorial_action()
	var cell: Vector2i = work.selected_cell
	var show_key := action == "harvest" or (action == "till" and not _tilled) or (action == "plant" and not _planted)
	if action == "water":
		show_key = player.grid.planted_crop(cell) != null and not (seen & Step.WATERED)
	action_key.visible = show_key
	if not show_key:
		return
	action_key.text = _space
	_point_at(player, player.grid.cell_center(cell), 19.0 if action == "harvest" else 8.0)

func _point_at(player: Node2D, target: Vector2, gap: float) -> void:
	var to_hud: Transform2D = action_key.get_parent().get_global_transform_with_canvas().affine_inverse() * player.get_parent().get_global_transform_with_canvas()
	var center: Vector2 = to_hud * target
	var foot := to_hud * player.position
	var arrow: Label = action_key.get_node("Arrow")
	var below := gap < 60.0 and absf(foot.x - center.x) < action_key.size.x * 0.5 + 12 and foot.y < center.y
	# 좁은 창에서는 키가 퀵슬롯이나 안내문과 겹치지 않도록 작물 옆으로 옮긴다.
	if below and center.y + 32 + action_key.size.y > -size.y - 4:
		arrow.text = "◀"
		arrow.position = Vector2(-action_key.size.x * 0.5 - 8, 3)
		action_key.position = (center + Vector2(32, -14)).round()
		return
	arrow.position.x = 0
	arrow.text = "▲" if below else "▼"
	arrow.position.y = -arrow.size.y if below else action_key.size.y - 1
	var y := center.y + 32.0 if below else center.y - gap - arrow.size.y - action_key.size.y
	action_key.position = Vector2(center.x - action_key.size.x * 0.5, y).round()

func _present(step: int) -> void:
	if not (field_seen & Tip.SLOT) or seen & step or (step == Step.TILLED and _planted):
		return
	seen |= step
	if _tip != Tip.NONE:
		dismiss()
	_show_message(MESSAGES[step])

func _show_message(message: String) -> void:
	_message = message
	text = tr(message)
	fit_panel(_compact)
	_remaining = DURATION
	modulate.a = 1.0
	show()
