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
enum Tip { NONE = 0, TWIG = 1, STONE = 2, SHAKE = 4, CHOP = 8, SLOT = 16, BENCH = 32, SHOP = 64, BAG = 128, SKILL = 256, WEED = 512, AXE = 1024, CRAFT = 2048, FARM_SLOT = 4096 }
const Greeting := preload("res://features/greeting/first_greeting.gd")
const FARM_SLOTS := {
	Step.SOIL: "hoe", Step.TILLED: "spinach_seed", Step.PLANTED: "watering_can", Step.RIPE: "hoe",
}
const SELECT := {
	Step.SOIL: "호미를 꺼내 볼까요?",
	Step.TILLED: "시금치 씨앗을 골라 주세요.",
	Step.PLANTED: "물뿌리개를 꺼내 볼까요?",
	Step.RIPE: "다 자랐어요! 호미로 거둬 볼까요?",
}
const TIPS := {
	Tip.AXE: "손도끼 재료로 나뭇가지 %d개와 돌멩이 %d개를 모아 봐요!",
	Tip.CRAFT: "제작대의 ‘도구’에서 손도끼를 만들어 봐요!",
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
var _slot_step := 0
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
			_refresh_text()

func _binding(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode if event.physical_keycode else event.keycode)
	return ""

func configure(ui: Control, grid: RefCounted, bench: Control) -> void:
	_ui = ui
	grid.workbench_placed.connect(_learn.bind(Tip.SLOT))
	for pair in [[ui.panel, Tip.BAG], [ui.skills_panel, Tip.SKILL], [bench, Tip.BENCH]]:
		var window: Control = pair[0]
		var tip: int = pair[1]
		window.visibility_changed.connect(func():
			if window.is_visible_in_tree():
				_learn(tip)
		)
	ui.inventory.progression.history.recorded.connect(func(action, item, _detail, _amount):
		if action == "sell":
			_learn(Tip.SHOP)
		elif action == "craft" and item == "axe":
			_learn(Tip.CRAFT)
	)
	var work := ui.player.get_node("Tilling") as Node
	# 첫인사 직후에는 슬롯 배치가 안내보다 늦게 끝날 수 있다.
	ui.quick_bar.sort_children.connect(func():
		if _tip in [Tip.SLOT, Tip.FARM_SLOT]:
			_show_slot(_slot_step)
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
	var slot_gap := 40 if _tip == Tip.BAG else 20 if _tip in [Tip.SLOT, Tip.FARM_SLOT] else 0
	var top := compact and _tip not in [Tip.SLOT, Tip.FARM_SLOT, Tip.SKILL, Tip.BAG, Tip.SHOP]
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
	# 이전 버전은 표시만 해도 완료로 저장했다. 작업은 실제 이력으로 복원한다.
	var windows := Tip.BAG | Tip.SKILL | Tip.BENCH
	var shortcuts := Tip.BAG | Tip.SKILL
	var old: int = saved.field_hints if saved.get("field_hints") is int else 0
	field_seen = 0
	pending = saved.pending_hints & shortcuts if saved.get("pending_hints") is int else 0
	if saved.get("hint_version") == 2:
		field_seen = old & windows
	else:
		# 열었는지 구분할 수 없는 예전 단축키는 한 번 더 확인할 수 있게 한다.
		pending |= old & shortcuts
		if history.count("craft"): field_seen |= Tip.BENCH
	if history.count("sell"): field_seen |= Tip.SHOP
	pending &= ~field_seen
	if history.count("gather", "twig"): field_seen |= Tip.TWIG
	if history.count("gather", "pebble"): field_seen |= Tip.STONE
	if history.count("shake"): field_seen |= Tip.SHAKE
	if history.count("chop"): field_seen |= Tip.CHOP
	if history.count("weed_pull"): field_seen |= Tip.WEED
	if history.count("place", "workbench"): field_seen |= Tip.SLOT
	if history.count("craft", "axe"): field_seen |= Tip.CRAFT
	_tilled = history.count("till") > 0
	_planted = history.count("plant") > 0
	_harvested = history.count("harvest") > 0
	seen = 0
	if _harvested:
		seen = ALL
		return
	if _tilled: seen |= Step.SOIL
	if _planted: seen |= Step.TILLED
	if saved.get("farm_hints") is int and saved.farm_hints & Step.WATERED:
		seen |= Step.PLANTED | Step.WATERED

func completed(action: String, watered: bool) -> void:
	match action:
		"till":
			_tilled = true
			seen |= Step.SOIL
			if not _planted:
				dismiss()
		"plant":
			_planted = true
			seen |= Step.TILLED
			if watered:
				# 비 또는 먼저 준 물로 이미 성장 중인 칸이다.
				_present(Step.WATERED)
			elif not (seen & Step.WATERED):
				dismiss()
		"water":
			if watered:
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
	# 성장을 기다리라는 결과 문구만 자동으로 사라진다.
	if visible and _message == MESSAGES[Step.WATERED]:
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
	# 첫 포기가 자라기 전에는 농사를, 익은 뒤에는 수확을 먼저 안내한다.
	var crop: Vector2i = player.grid.first_crop_cell() if not _harvested else Vector2i(-1, -1)
	var ripe: bool = crop.x >= 0 and player.grid.can_harvest(crop)
	var growing: bool = crop.x >= 0 and player.grid.is_watered(crop)
	if not _harvested and (ripe or not growing):
		var step := Step.TILLED if _tilled else Step.SOIL
		if crop.x >= 0:
			step = Step.RIPE if ripe else Step.PLANTED
		if _tip not in [Tip.NONE, Tip.FARM_SLOT]:
			dismiss()
		if not work.is_working() and _ui.inventory.selected_id() != FARM_SLOTS[step] and _ui.inventory.quick_index(FARM_SLOTS[step]) >= 0:
			_show_slot(step)
			return
		if _tip == Tip.FARM_SLOT:
			dismiss()
		_update_key(player, work, idle)
		if idle:
			_present(step)
		elif visible:
			dismiss()
		return
	if _tip == Tip.FARM_SLOT or (visible and _tip == Tip.NONE and _message != MESSAGES[Step.WATERED]):
		dismiss()
	if _tip == Tip.NONE:
		action_key.hide()
	if growing and not (seen & Step.WATERED):
		_present(Step.WATERED)
	if visible and _message == MESSAGES[Step.WATERED]:
		return
	if suggest_bench:
		_show_slot(0)
		return
	if _tip == Tip.SLOT:
		dismiss()
	var target := _field_tip(player, work) if idle else Tip.NONE
	if target != Tip.NONE:
		_present_field(target, player, work)
		return
	if not idle:
		dismiss()
		return
	var free_target: bool = work.field_action == &""
	if free_target and pending & Tip.SKILL:
		_present_shortcut(Tip.SKILL, &"skills_toggle", _ui.get_node("%SkillsButton"))
	elif free_target and pending & Tip.BAG:
		_present_shortcut(Tip.BAG, &"inventory_toggle", _ui.quick_bar)
	elif field_seen & Tip.SLOT and not Greeting.has_hatchet(player.inventory):
		_start_tip(_axe_tip(player.inventory), "")
		action_key.hide()
	else:
		dismiss()

func _show_slot(step: int) -> void:
	var tip := Tip.FARM_SLOT if step else Tip.SLOT
	if _slot_step != step:
		dismiss()
	_slot_step = step
	var slot: int = _ui.inventory.quick_index(FARM_SLOTS.get(step, "workbench"))
	if slot < 0:
		_start_tip(tip, "")
		action_key.hide()
		return
	action_key.show()
	_present_shortcut(tip, "quick_slot_%d" % (slot + 1), _ui.quick_slots[slot])

func _axe_tip(inventory: RefCounted) -> Tip:
	var materials: Dictionary = inventory.progression.recipes["recipe_axe"].materials
	for id in materials:
		if inventory.quantity(id) < materials[id]:
			return Tip.AXE
	return Tip.CRAFT

func _field_tip(player: Node2D, work: Node) -> Tip:
	var tip := Tip.NONE
	match work.field_action:
		&"shop": tip = Tip.SHOP
		&"bench":
			if not Greeting.has_hatchet(player.inventory):
				return _axe_tip(player.inventory)
			tip = Tip.BENCH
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
	if _tip == tip and action_key.text == binding and visible:
		return
	_tip = tip
	# 퀵슬롯과 숙련도 버튼에는 이미 단축키가 있어 자식 화살표만 보인다.
	action_key.self_modulate.a = 0.0 if tip in [Tip.SLOT, Tip.FARM_SLOT, Tip.SKILL] else 1.0
	action_key.text = binding
	action_key.show()
	_show_message(SELECT[_slot_step] if tip == Tip.FARM_SLOT else TIPS[tip])

func _present_field(tip: Tip, player: Node2D, work: Node) -> void:
	_start_tip(tip, _space)
	var grid = player.grid
	var target: Vector2 = grid.cell_center(work.selected_cell)
	var gap := 14.0
	match tip:
		Tip.SHAKE, Tip.CHOP:
			target = grid.tree_feet[work.selected_cell]
			gap = 40.0
		Tip.BENCH, Tip.AXE, Tip.CRAFT:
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

# 조작 키는 실제로 작업할 수 있는 칸에서만 표시한다.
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
	if step == Step.WATERED:
		if seen & Step.WATERED:
			return
		seen |= Step.PLANTED | Step.WATERED
	elif visible and _message == MESSAGES[step]:
		return
	if _tip != Tip.NONE:
		dismiss()
	_show_message(MESSAGES[step])

func _show_message(message: String) -> void:
	_message = message
	_refresh_text()
	fit_panel(_compact)
	_remaining = DURATION
	modulate.a = 1.0
	show()


func _refresh_text() -> void:
	text = tr(_message)
	if _message == TIPS[Tip.AXE]:
		var materials: Dictionary = _ui.inventory.progression.recipes["recipe_axe"].materials
		text = text % [materials.twig, materials.pebble]
