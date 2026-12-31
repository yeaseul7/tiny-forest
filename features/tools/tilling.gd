extends Node

signal tree_shaken(cell: Vector2i)
signal weed_collected(cell: Vector2i, icon: Texture2D)
signal wood_collected(cell: Vector2i, icon: Texture2D, amount: int)
signal axe_struck(cell: Vector2i, player_foot: Vector2)
signal chop_blocked(cell: Vector2i)
signal rare_harvested(cell: Vector2i, icon: Texture2D)
signal harvest_collected(tool_id: String, produce_id: String)
signal field_work_completed(action: String, cell: Vector2i)
signal seed_planted
signal preview_changed(cell: Vector2i, kind: PreviewKind)
signal world_focus_changed(area: Rect2i)
signal tillable_changed(cells: Array[Vector2i], row: Array[Vector2i])

var _tillable_cells: Array[Vector2i] = []
var _till_row: Array[Vector2i] = []
var _work_till_cells: Array[Vector2i] = []

const NO_CELL := Vector2i(-1, -1)
var field_action: StringName = &""
var selected_cell := NO_CELL
var _mouse_selected := false
var _mouse_cell := NO_CELL
var _focus_area := Rect2i()
var _preview_cell := NO_CELL
var _preview_kind := PreviewKind.GROUND
var _blocked_hint_sent := false
var _stamina_cost := 0.0
var _work_origin := Vector2.ZERO
var _last_aim := Vector2.ZERO
var _last_auto_cell := NO_CELL

enum State { IDLE, WORKING, COMPLETED, CANCELLED }
enum PreviewKind { GROUND, TREE, BLOCKED_TREE }
const ItemDefinition = preload("res://config/item_definition.gd")
const CONSUMABLE_KINDS := {
	"plant": ItemDefinition.Kind.SEED,
	"fertilize": ItemDefinition.Kind.FERTILIZER,
}
const SeasonCatalog = preload("res://config/season_catalog.gd")

var state: State = State.IDLE
var message: String = tr("표시된 대상에 클릭 또는 Space로 작업하세요.")
var work_cell := Vector2i(-1, -1)
var completing_target := Vector2.INF
var tool: Resource
var active_tool: Resource
var active_action: String = "till"
var _active_item_id: String = ""
var _gathered_item: Resource
var work_animation: StringName = &"hands"
var _player: Node2D
var _grid: RefCounted
var _elapsed: float = 0.0
var _duration: float = 1.5

var progress: float:
	get:
		if state == State.COMPLETED:
			return 1.0
		return clampf(_elapsed / _duration, 0.0, 1.0) if is_working() else 0.0

func configure(player: Node2D, grid: RefCounted, equipment: Resource) -> void:
	assert(equipment == null or equipment.work_duration > 0.0)
	_player = player
	if _grid != null and _grid.tiles_changed.is_connected(update_target):
		_grid.tiles_changed.disconnect(update_target)
	_grid = grid
	_grid.tiles_changed.connect(update_target)
	clear_mouse_target()
	_last_auto_cell = NO_CELL
	tool = equipment
	active_tool = null
	active_action = "till"
	_active_item_id = ""
	state = State.IDLE
	_elapsed = 0.0
	work_cell = Vector2i(-1, -1)
	message = tr("표시된 대상에 클릭 또는 Space로 작업하세요.")

func is_working() -> bool:
	return state == State.WORKING

func set_tool(equipment: Resource) -> void:
	if tool != equipment:
		cancel()
		if _mouse_cell == NO_CELL:
			_mouse_selected = false
	tool = equipment
	message = tr("표시된 대상에 클릭 또는 Space로 작업하세요.") if equipment != null else tr("이 아이템으로는 작업할 수 없습니다.")

func clear_mouse_target() -> void:
	if _player != null and _player.placement != null:
		_player.placement.use_facing()
	_mouse_selected = false
	_mouse_cell = NO_CELL

func select_cell(cell: Vector2i) -> void:
	if is_working() or _player.interaction_blocked or _player.is_moving:
		return
	clear_mouse_target()
	_mouse_selected = true
	_mouse_cell = cell if _in_reach(cell) else NO_CELL
	update_target()

func _action_from(equipment: Resource, cell: Vector2i) -> Dictionary:
	if equipment == null or equipment.work_method != equipment.WorkMethod.SINGLE_TILE:
		return {}
	if equipment == _player.bare_hands_tool and _grid.boundary.drops.has(cell):
		if _can_apply("collect_fence", cell, equipment):
			return {"action": "collect_fence", "equipment": equipment}
		return {}
	for action in equipment.supported_actions:
		if _can_apply(action, cell, equipment):
			return {"action": action, "equipment": equipment}
	return {}

func uses_boundary_target(cell: Vector2i) -> bool:
	if tool == null:
		return false
	if tool.supported_actions.has("place_fence"):
		return true
	return tool.supported_actions.has("expand") and _grid.expansion_error(cell, _player.occupied_cell()).is_empty()

func _resolve_action(cell: Vector2i) -> Dictionary:
	if _grid.has_weed(cell):
		return {"action": "weed_pull", "equipment": _player.bare_hands_tool}
	return _equipment_action(cell)

## 잡초를 빼고 손에 든 장비로 이 칸에서 할 수 있는 작업.
func _equipment_action(cell: Vector2i) -> Dictionary:
	var resolved := _action_from(tool, cell)
	if not resolved.is_empty() or tool == _player.bare_hands_tool or uses_boundary_target(cell):
		return resolved
	# 도끼로 벨 수 없는 큰 나무는 흔들기로 바꾸지 않고 필요한 도구를 안내한다.
	if _too_big_to_chop(cell):
		return resolved
	return _action_from(_player.bare_hands_tool, cell)

func _too_big_to_chop(cell: Vector2i) -> bool:
	return tool != null and tool.supported_actions.has("chop") and _grid.tree_feet.has(cell) and tool.max_tree_size < _grid.tree_at(cell).size_class

func _action_equipment_at(cell: Vector2i) -> Resource:
	var resolved := _resolve_action(cell)
	if not resolved.is_empty():
		return resolved.equipment
	if _too_big_to_chop(cell):
		return tool
	if _grid.forage.has(cell) or _grid.tree_feet.has(cell):
		return _player.bare_hands_tool
	return tool if tool != null else _player.bare_hands_tool

func _action_duration(action: String, cell: Vector2i, equipment: Resource) -> float:
	if action == "weed_pull":
		return _grid.weed_rules.pull_seconds
	if action == "gather":
		return 1.0
	if action == "chop":
		var seconds: float = equipment.duration_for(action)
		return seconds * _grid.tree_at(cell).chop_time_scale
	if action == "harvest":
		return equipment.harvest_seconds(_grid.planted_crop(cell).harvest_seconds)
	return equipment.duration_for(action)

func _in_reach(cell: Vector2i) -> bool:
	var standing: Vector2i = _player.occupied_cell()
	# 같은 포기는 잡초를 뽑은 뒤에도 그 자리에서 수확할 수 있다.
	if _grid.has_weed(cell) or _grid.can_harvest(cell):
		return standing.distance_squared_to(cell) <= 2 and not _grid.crosses_fence(_player.position, _grid.cell_center(cell))
	if tool != null and tool.supported_actions.has("place_fence"):
		return _grid.contains(cell)
	if uses_boundary_target(cell):
		return _grid.contains(cell) and standing.distance_squared_to(cell) == 1
	if _grid.is_farmland(standing) and not _grid.is_farmland(cell):
		return false
	if _grid.blocks.has(cell):
		return standing.distance_squared_to(cell) == 1 and not _grid.crosses_fence(_player.position, _grid.cell_center(cell))
	if _grid.boundary.drops.has(cell):
		return standing.distance_squared_to(cell) <= 1 and not _grid.crosses_fence(_player.position, _grid.cell_center(cell))
	var target_tool := _action_equipment_at(cell)
	if _grid.tree_feet.has(cell) and target_tool != null and (target_tool.supported_actions.has("chop") or target_tool.supported_actions.has("shake")):
		var foot: Vector2 = _grid.tree_feet[cell]
		var reach: Vector2 = Vector2(target_tool.work_range) * _grid.tile_size
		return ((_player.position - foot) / reach).length_squared() <= 1.00001 and not _grid.crosses_fence(_player.position, foot)
	if _grid.stumps.has(cell) and target_tool != null:
		var stump: Vector2 = _grid.stumps[cell]
		var stump_reach: Vector2 = Vector2(target_tool.work_range.max(Vector2i.ONE)) * _grid.tile_size
		return ((_player.position - stump) / stump_reach).length_squared() <= 1.00001 and not _grid.crosses_fence(_player.position, stump)
	var gathering: bool = _grid.forage.has(cell) and target_tool == _player.bare_hands_tool
	if target_tool == null or (not gathering and not _grid.is_farmland(cell)):
		return false
	var center: Vector2 = _grid.cell_center(cell)
	var side: float = _grid.tile_size
	var reach := Vector2(target_tool.work_range) * side
	if reach.x <= 0 or reach.y <= 0:
		return false
	# 중심점에서 조금 비껴 서도 칸 중앙 ¾에 손이 닿으면 된다. 발밑 채집물도 줍는다.
	var offset: Vector2 = (_player.position - center).abs()
	if not gathering and offset.length() < side * 0.125:
		return false
	var gap := (offset - Vector2.ONE * side * 0.375).max(Vector2.ZERO)
	return (gap / reach).length_squared() <= 1.00001 and not _grid.crosses_fence(_player.position, center)

func _action_at(cell: Vector2i) -> String:
	return String(_resolve_action(cell).get("action", ""))

func _tree_preview(cell: Vector2i) -> PreviewKind:
	if _grid.tree_feet.has(cell):
		if _too_big_to_chop(cell):
			return PreviewKind.BLOCKED_TREE
		if _action_at(cell) in ["shake", "chop"]:
			return PreviewKind.TREE
	return PreviewKind.GROUND

func is_tree_target(cell: Vector2i) -> bool:
	return _tree_preview(cell) != PreviewKind.GROUND

func shows_blocked_tree() -> bool:
	return _preview_kind == PreviewKind.BLOCKED_TREE

func has_feedback_target(cell: Vector2i) -> bool:
	var selected: Resource = _player.inventory.selected_item() if _player.inventory != null else null
	# 자라는 작물의 잡초는 직접 가리킬 때만 작업 대상으로 표시한다.
	if tool != null and tool.tills_in_rows() and _grid.is_farmland(cell):
		return _grid.can_till(cell)
	if _grid.blocks.has(cell) or _grid.boundary.drops.has(cell) or _grid.forage.has(cell) or _grid.tree_feet.has(cell) or _grid.stumps.has(cell) or _grid.can_harvest(cell) or (_grid.planted_crop(cell) != null and _grid.harvest_count(cell) > 0) or not _equipment_action(cell).is_empty():
		return true
	return _grid.can_plant(cell) and selected != null and selected.crop != null

func update_target() -> void:
	if _player == null:
		return
	var next := NO_CELL
	var tillable: Array[Vector2i] = []
	var row: Array[Vector2i] = []
	var directional: bool = tool != null and tool.tills_in_rows()
	var placement: Node = _player.placement
	var pointer: bool = placement != null and placement.using_mouse()
	var aim: Vector2i = _mouse_cell if _mouse_selected else _player.occupied_cell() + _player.facing
	if pointer:
		aim = placement.target_cell()
	field_action = &""
	if is_working():
		next = work_cell
		if directional and active_action == "till":
			row = _work_till_cells
	elif not _player.interaction_blocked and not _player.is_moving and (placement == null or not placement.editing) and (not pointer or placement.can_preview()):
		var cancelled: bool = placement != null and placement.selection_cancelled()
		if pointer and not placement.active() and not cancelled and _grid.has_weed(aim) and _in_reach(aim):
			next = aim
		elif uses_boundary_target(aim):
			if not cancelled and _in_reach(aim):
				next = aim
		elif not cancelled and (_player.inventory == null or _player.inventory.selected_id() != _grid.SPRINKLER_ITEM):
			var candidates := _reachable_targets()
			if not directional:
				for cell in candidates:
					if _resolve_action(cell).get("action", "") == "till":
						tillable.append(cell)
			if pointer or _mouse_selected:
				var pointed := aim
				if pointer and not placement.active():
					pointed = placement.pointed_work_cell(aim, candidates)
				if candidates.has(pointed):
					next = pointed
			elif directional:
				next = aim if candidates.has(aim) else NO_CELL
			else:
				next = _facing_target(candidates)
				_last_auto_cell = next
				_last_aim = _aim_direction()
		field_action = &"work" if next != NO_CELL else &""
		if placement != null and _player.inventory != null:
			field_action = placement.field_action(aim, next)
			match field_action:
				&"headman", &"woody", &"couple", &"sundeok", &"cabin", &"woody_home", &"couple_home", &"grandmother_home": next = NO_CELL
				&"storage": next = aim
				&"bench": next = _grid.cell_at(_grid.bench_bounds.position)
				&"shop": next = _grid.cell_at(_grid.shop_door)
				&"place":
					if not uses_boundary_target(aim):
						next = NO_CELL
		if directional and field_action == &"work" and _action_at(next) == "till":
			row = _grid.till_line(next, _player.facing, tool.till_length)
	if tillable != _tillable_cells or row != _till_row:
		_tillable_cells = tillable
		_till_row = row
		tillable_changed.emit(tillable, row)
	selected_cell = next
	var opening_chest: bool = field_action == &"storage" and _grid.chests.has(next)
	var preview := next
	if is_working() or field_action in [&"shop", &"bench"] or opening_chest:
		preview = NO_CELL
	var kind := _tree_preview(preview) if field_action == &"work" else PreviewKind.GROUND
	if preview != _preview_cell or kind != _preview_kind:
		_preview_cell = preview
		_preview_kind = kind
		_blocked_hint_sent = false
		preview_changed.emit(preview, kind)
	# 나뭇가지 더미와 숲의 작업 표시는 월드 위에, 농지 표시는 작물 아래에 그린다.
	var focus := Rect2i()
	if row.is_empty() and preview != NO_CELL and kind == PreviewKind.GROUND and (field_action == &"storage" or _grid.blocks.has(preview) or _grid.stumps.has(preview) or not _grid.home.has_point(preview)):
		focus = Rect2i(preview, Vector2i.ONE)
	if focus != _focus_area:
		_focus_area = focus
		world_focus_changed.emit(focus)

func _aim_direction() -> Vector2:
	return Vector2(_player.diagonal_aim if _player.diagonal_aim != Vector2i.ZERO else _player.facing).normalized()

func _reachable_targets() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin: Vector2i = _player.occupied_cell()
	var radius: Vector2i = tool.work_range if tool != null else Vector2i.ZERO
	if _player.inventory != null:
		radius = radius.max(_player.bare_hands_tool.work_range)
	# 나무 밑동이 칸 중앙에서 벗어날 수 있다. 실제 작업 거리는 _in_reach에서 확인한다.
	var bounds := Rect2i(origin - radius, radius * 2 + Vector2i.ONE).grow(1)
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if _in_reach(cell) and has_feedback_target(cell):
				cells.append(cell)
	return cells

func _facing_target(candidates: Array[Vector2i]) -> Vector2i:
	var underfoot: Vector2i = _player.occupied_cell()
	if candidates.has(underfoot) and (_grid.forage.has(underfoot) or _grid.boundary.drops.has(underfoot)):
		return underfoot
	var foot: Vector2 = _player.position
	var forward := _aim_direction()
	# 바로 앞 두둑을 먼저 겨냥한다. 대각선도 두 축에서 같은 칸 비율만큼 내다본다.
	var aim: Vector2 = foot + forward.sign() * (_grid.tile_size * 0.625)
	# 시선이 지나가는 칸만 자동 선택한다. 고랑 경계에서는 양옆 한 픽셀을 허용한다.
	var half_width: float = _grid.tile_size * (0.5 + 1.0 / 32.0)
	var best := NO_CELL
	var best_distance := INF
	for cell in candidates:
		var center: Vector2 = _grid.tree_feet.get(cell, _grid.stumps.get(cell, _grid.cell_center(cell)))
		if absf(forward.cross(center - foot)) > half_width:
			continue
		if forward.dot(foot.direction_to(center)) < 0.5:
			continue
		var distance := aim.distance_to(center)
		# 모서리에서 거의 같은 두 후보는 직전 선택을 두 픽셀까지 우선한다.
		if cell == _last_auto_cell and _last_aim == forward:
			distance -= 2.0 * _grid.tile_size / 32.0
		if distance < best_distance:
			best = cell
			best_distance = distance
	if best == NO_CELL and candidates.has(underfoot) and _grid.can_harvest(underfoot):
		return underfoot
	return best

func targets_boundary_work() -> bool:
	return selected_cell != NO_CELL and (uses_boundary_target(selected_cell) or _grid.boundary.drops.has(selected_cell)) and _action_at(selected_cell) in ["expand", "place_fence", "collect_fence"]

func targets_forage() -> bool:
	return _grid != null and _grid.forage.has(selected_cell)

func seasonal_hint() -> String:
	var placement: Node = _player.placement
	var cell := selected_cell
	if field_action == &"" and placement.using_mouse() and placement.can_preview():
		cell = placement.target_cell()
	elif field_action != &"work":
		return ""
	var item: Resource = _grid.forage.get(cell)
	if item == null or item.season.is_empty() or placement.selection_cancelled():
		return ""
	if not placement.resident_in_talk_range().is_empty() or _player.can_sit_on_bench() or weed_target() != NO_CELL:
		return ""
	if cell != selected_cell:
		return tr("%s · 가까이 다가가세요.") % tr(item.display_name)
	return action_hint()

## 작업과 안내 모두 선택한 칸의 잡초를 우선하고, 없으면 바로 앞 칸을 본다.
func weed_target() -> Vector2i:
	if selected_cell != NO_CELL and _grid.has_weed(selected_cell):
		return selected_cell
	if selected_cell != NO_CELL and _grid.can_harvest(selected_cell):
		return NO_CELL
	var ahead: Vector2i = _player.occupied_cell() + _player.facing
	return ahead if _grid.has_weed(ahead) else NO_CELL

func can_pull_weed(cell: Vector2i) -> bool:
	return _can_apply("weed_pull", cell, _player.bare_hands_tool) and _in_reach(cell)

func try_pull_weed() -> bool:
	if is_working() or _player == null:
		return false
	update_target()
	var cell := weed_target()
	if cell == NO_CELL:
		return false
	# 가방이 가득 차도 같은 입력이 설치나 수확으로 흘러가지 않게 소비한다.
	if can_pull_weed(cell):
		_start_resolved(cell, _resolve_action(cell))
	return true

# update_target 직후 Space로 시작할 수 있는 작업만 안내한다.
func tutorial_action() -> String:
	if field_action != &"work" or is_working() or _grid.has_weed(_player.occupied_cell() + _player.facing):
		return ""
	var resolved := _resolve_action(selected_cell)
	if resolved.is_empty():
		return ""
	var cells := 0
	if resolved.action == "till":
		cells = _till_row.size() if resolved.equipment.till_length > 1 else 1
		if cells == 0:
			return ""
	var cost: float = _work_cost(resolved, cells)
	return resolved.action if _player.stamina.can_afford(cost) else ""

func try_common_rake(cell: Vector2i) -> bool:
	if is_working() or _player.is_moving or _player.interaction_blocked or not _grid.common_field.can_rake(cell, _player.position):
		return false
	return _start_resolved(cell, {"action": "common_rake", "equipment": preload("res://config/common_field_hook.tres")})

func try_start() -> bool:
	if is_working() or _player == null:
		return false
	update_target()
	if selected_cell == NO_CELL:
		message = action_hint()
		return false
	var cell := selected_cell
	var resolved := _resolve_action(cell)
	if resolved.is_empty():
		message = action_hint()
		if shows_blocked_tree() and not _blocked_hint_sent:
			_blocked_hint_sent = true
			chop_blocked.emit(cell)
		return false
	if resolved.action == "weed_pull" and not can_pull_weed(cell):
		return false
	return _start_resolved(cell, resolved)

func _start_resolved(cell: Vector2i, resolved: Dictionary) -> bool:
	var cells: Array[Vector2i] = []
	if resolved.action == "till":
		if resolved.equipment.till_length > 1:
			if _till_row.is_empty():
				return false
			cells = _till_row.duplicate()
		else:
			cells.append(cell)
	var cost: float = _work_cost(resolved, cells.size())
	if not _player.stamina.can_afford(cost):
		return false
	active_action = resolved.action
	_work_till_cells = cells
	_stamina_cost = cost
	var target: Vector2 = _grid.tree_feet.get(cell, _grid.stumps.get(cell, _grid.cell_center(cell)))
	var toward: Vector2 = target - _player.position
	if _till_row.is_empty() and not toward.is_zero_approx() and (not is_equal_approx(absf(toward.x), absf(toward.y)) or toward.dot(Vector2(_player.facing)) <= 0):
		_player.facing = Vector2i(signi(toward.x), 0) if absf(toward.x) > absf(toward.y) else Vector2i(0, signi(toward.y))
	_work_origin = _player.position
	_gathered_item = _grid.forage.get(cell) if active_action == "gather" else null
	_active_item_id = _player.inventory.selected_id() if _player.inventory != null else ""
	work_cell = cell
	active_tool = resolved.equipment
	_duration = _action_duration(active_action, cell, active_tool)
	work_animation = &"weed_pull" if active_action == "weed_pull" else active_tool.animation_prefix
	if active_action == "shake":
		work_animation = &"shake"
	if active_action in ["gather", "collect_fence"]:
		work_animation = &"plant"
	if active_action == "harvest":
		work_animation = &"harvest" if active_tool == _player.bare_hands_tool else &"hoe_harvest"
	assert(_duration > 0.0)
	_elapsed = 0.0
	state = State.WORKING
	message = tr("수확 중") if active_action == "harvest" else tr("%s 작업 중") % tr(active_tool.tool_name)
	if active_action == "weed_pull":
		message = tr("잡초 뽑는 중")
	elif active_action == "shake":
		message = tr("나무 흔드는 중")
	elif active_action == "chop":
		message = tr("벌목 중")
	elif active_action == "split":
		message = tr("장작 쪼개는 중")
	elif active_action == "uproot":
		message = tr("그루터기 캐는 중")
	elif active_action == "gather":
		message = tr("%s 채집 중") % tr(_grid.forage[cell].display_name)
	_player.refresh_visual()
	return true

func advance(delta: float) -> void:
	if not is_working():
		return
	var valid: bool
	if active_action == "common_rake":
		valid = _grid.common_field.can_rake(work_cell, _player.position)
	else:
		valid = _in_reach(work_cell) and _can_apply(active_action, work_cell, active_tool)
	if _player.is_moving or not _player.position.is_equal_approx(_work_origin) or not valid or not _equipment_valid():
		cancel()
		return
	_elapsed = minf(_elapsed + maxf(delta, 0.0), _duration)
	# 물리 틱의 소수점 누적 오차 때문에 완료가 한 틱 밀리지 않게 한다.
	if _duration - _elapsed > 1.0e-12:
		return
	if not _player.stamina.can_afford(_stamina_cost):
		cancel()
		return
	# 상태를 먼저 확정해 마지막 소모품 소비 신호가 완료 작업을 취소하지 않게 한다.
	state = State.COMPLETED
	# 채집·벌목으로 대상이 사라지기 전에 완료 알림에 쓸 위치를 확보한다.
	completing_target = _grid.tree_feet.get(work_cell, _grid.stumps.get(work_cell, _grid.cell_center(work_cell)))
	var applied := false
	var subject := ""
	var detail := ""
	if active_action in ["water", "fertilize"] and _grid.planted_crop(work_cell) != null:
		subject = _grid.planted_crop(work_cell).id
		detail = "planted"
	match active_action:
		"common_rake":
			applied = _grid.common_field.rake(work_cell, _player.position)
		"weed_pull":
			applied = _grid.collect_weed(work_cell, _player.inventory)
			if applied:
				weed_collected.emit(work_cell, _player.inventory.catalog["weed"].icon)
		"expand": applied = _grid.expand_field(work_cell, _player.occupied_cell(), _player.inventory)
		"place_fence": applied = _grid.install_fence(work_cell, _player.occupied_cell(), _player.inventory)
		"collect_fence": applied = _grid.collect_fence(work_cell, _player.inventory)
		"gather":
			applied = _grid.gather(work_cell, _player.inventory)
		"shake":
			applied = true
			tree_shaken.emit(work_cell)
		"chop":
			detail = _active_item_id
			var tree: Resource = _grid.tree_at(work_cell)
			subject = tree.id
			applied = _grid.fell_tree(work_cell, _player.position, active_tool.leaves_stump)
			if applied:
				var drops: Dictionary = _grid.field_life.logs(tree, _player.inventory, work_cell)
				_grid.field_life.long_log = Vector2i(-1, -1)
				_player.inventory.exchange({}, drops)
				for id: String in drops:
					wood_collected.emit(work_cell, _player.inventory.catalog[id].icon, drops[id])
		"uproot": applied = _grid.remove_stump(work_cell)
		"split":
			subject = "wood"
			detail = _active_item_id
			applied = _grid.split_wood(work_cell, _player.inventory)
			if applied:
				wood_collected.emit(work_cell, _player.inventory.catalog[_grid.SPLIT_PRODUCT].icon, _grid.SPLIT_YIELD)
		"till": applied = _grid.till_cells(_work_till_cells)
		"water": applied = _grid.water(work_cell)
		"fertilize": applied = _grid.fertilize(work_cell, _player.inventory.catalog[_active_item_id])
		"harvest":
			var crop_id: String = _grid.planted_crop(work_cell).id
			var produce_id: String = _grid.harvest_id(work_cell)
			applied = _grid.harvest(work_cell)
			if applied:
				if _player.inventory.add_item(produce_id, 1, crop_id, _active_item_id):
					_grid.events.first_harvest = true
					harvest_collected.emit("" if active_tool == _player.bare_hands_tool else _active_item_id, produce_id)
				var produce: Resource = _player.inventory.catalog[produce_id]
				if produce.is_rare_produce:
					rare_harvested.emit(work_cell, produce.icon)
		"plant":
			applied = _grid.plant(work_cell, _active_item_id)
			if applied:
				subject = _grid.planted_crop(work_cell).id
				if _grid.is_fertilized(work_cell):
					detail = "planted"
	if applied:
		_player.stamina.spend(_stamina_cost)
		if active_action in CONSUMABLE_KINDS:
			_player.inventory.consume(_active_item_id)
		if active_action == "plant":
			seed_planted.emit()
		if _player.inventory != null and active_action not in ["gather", "harvest", "weed_pull", "common_rake"]:
			_player.inventory.progression.record_action(active_action, subject, detail, _work_till_cells.size() if active_action == "till" else 1)
		message = {"common_rake": tr("경작 완료"), "weed_pull": tr("잡초 뽑기 완료"), "expand": tr("한 칸 개간 완료"), "place_fence": tr("울타리 설치 완료"), "collect_fence": tr("울타리 회수 완료"), "shake": tr("나무 흔들기 완료"), "gather": tr("채집 완료"), "chop": tr("벌목 완료 · 목재 획득"), "split": tr("장작 쪼개기 완료 · 장작 획득"), "uproot": tr("그루터기 제거 완료"), "till": tr("경작 완료"), "water": tr("물 주기 완료"), "fertilize": tr("비료 주기 완료"), "plant": tr("씨앗 심기 완료"), "harvest": tr("수확 완료")}[active_action]
		if active_action in ["till", "plant", "water", "harvest"]:
			field_work_completed.emit(active_action, work_cell)
		_player.refresh_visual()
	else:
		state = State.WORKING
		cancel()
	completing_target = Vector2.INF

func _work_cost(resolved: Dictionary, cells: int) -> float:
	var cost: float = _player.stamina.work_cost(resolved.action, resolved.equipment, cells)
	if resolved.action == "chop" and resolved.equipment.axe_grade >= 2:
		cost *= 0.8
	return cost

func _can_apply(action: String, cell: Vector2i, equipment: Resource) -> bool:
	if action == "weed_pull":
		return _grid.has_weed(cell) and _player.inventory != null and _player.inventory.can_store("weed", 1)
	if equipment == null or not equipment.supported_actions.has(action):
		return false
	match action:
		"expand": return _player.inventory != null and _grid.expansion_error(cell, _player.occupied_cell()).is_empty()
		"place_fence": return _player.inventory != null and _grid.fence_placement_error(_player.occupied_cell(), cell).is_empty()
		"collect_fence": return _grid.boundary.drops.has(cell) and _player.inventory != null and _player.inventory.can_store(_grid.FENCE_ITEM, 1)
		"gather":
			var item: Resource = _grid.forage.get(cell)
			var inv = _player.inventory
			return equipment == _player.bare_hands_tool and item != null and inv != null and item.can_gather(inv.progression) and inv.can_store(item.id, 1)
		"shake":
			return _grid.tree_feet.has(cell) and equipment == _player.bare_hands_tool
		"chop":
			var inv = _player.inventory
			var tree: Resource = _grid.tree_at(cell)
			return _grid.tree_feet.has(cell) and equipment.max_tree_size >= tree.size_class and inv != null and not _grid.field_life.sites.has(cell) and inv.exchange({}, _grid.field_life.logs(tree, inv, cell), true)
		"split": return equipment == tool and _grid.can_split_wood(cell, _player.inventory)
		"uproot": return equipment == tool and _grid.stumps.has(cell)
		"till": return _grid.can_till(cell)
		"harvest":
			if not _grid.can_harvest(cell) or _player.inventory == null:
				return false
			if equipment.harvest_grade < _grid.planted_crop(cell).min_harvest_grade:
				return false
			var id: String = _grid.harvest_id(cell)
			return _player.inventory.can_store(id, 1)
		"water": return _grid.can_water(cell)
		"fertilize": return _grid.can_fertilize(cell) and _has_consumable(action)
		"plant":
			var item: Resource = _player.inventory.selected_item() if _player.inventory != null else null
			return item != null and item.crop != null and _player.inventory.progression.level("farming") >= item.crop.planting_level and _grid.can_plant(cell) and _has_consumable(action) and item.crop.seasons.has(_grid.season_id)
	return false

func _has_consumable(action: String) -> bool:
	if _player.inventory == null:
		return false
	var item: Resource = _player.inventory.selected_item()
	return item != null and item.kind == CONSUMABLE_KINDS[action] and item.consumable and _player.inventory.quantity(item.id) > 0 and (action != "plant" or item.crop != null)

func _equipment_valid() -> bool:
	if active_action == "gather" and _grid.forage.get(work_cell) != _gathered_item:
		return false
	if _player.inventory != null and _player.inventory.selected_id() != _active_item_id:
		return false
	return active_action not in CONSUMABLE_KINDS or _has_consumable(active_action)

func action_hint() -> String:
	if _player.interaction_blocked:
		return tr("Tab / I로 인벤토리를 닫은 뒤 작업하세요.")
	if _player.is_moving:
		return tr("이동을 멈추면 작업할 농지가 표시됩니다.")
	if _grid.has_weed(selected_cell):
		return tr("클릭 / Space · 잡초 뽑기")
	if uses_boundary_target(selected_cell):
		if tool.supported_actions.has("place_fence"):
			var reason: String = _grid.fence_placement_error(_player.occupied_cell(), selected_cell)
			return tr("클릭 / Space · 이 칸에 울타리 설치") if reason.is_empty() else reason
		if _action_at(selected_cell) == "expand":
			return tr("클릭 / Space · 밭 한 칸 개간")
		return tr("클릭 / Space · 울타리 기둥 회수")
	if _grid.boundary.drops.has(selected_cell):
		return tr("클릭 / Space · 떨어진 울타리 줍기") if _player.inventory.can_store(_grid.FENCE_ITEM, 1) else tr("울타리를 담을 공간이 필요해요.")
	if selected_cell == NO_CELL:
		var item: Resource = _grid.forage.get(_player.occupied_cell())
		if item != null and _player.inventory != null:
			if not _player.inventory.can_store(item.id, 1):
				return tr("%s 줍기 · 인벤토리 공간이 부족해요.") % tr(item.display_name)
		if tool != null and tool.supported_actions.has("chop"):
			return tr("벌목하려면 나무줄기 가까이 다가가세요.")
		if tool != null and not tool.supported_actions.has("till"):
			return tr("작업 가능한 칸을 향하세요 · 파종·물·비료는 먼저 경작하세요.")
		return tr("인접한 농지를 향하거나 작업할 칸을 클릭하세요.")
	var forage: Resource = _grid.forage.get(selected_cell)
	if forage != null and _player.inventory != null:
		if not forage.can_gather(_player.inventory.progression):
			return tr("%s · 채집 Lv.%d 필요") % [tr(forage.display_name), forage.required_gather_level]
		if not _player.inventory.can_store(forage.id, 1):
			return tr("%s 줍기 · 인벤토리 공간이 부족해요.") % tr(forage.display_name)
	var resolved := _resolve_action(selected_cell)
	if resolved.is_empty() and _grid.blocks.has(selected_cell):
		if tool == null or not tool.supported_actions.has("split"):
			return tr("도끼를 들고 장작 받침대에서 목재를 쪼개세요.")
		if _player.inventory.quantity("wood") < 1:
			return tr("쪼갤 목재가 없어요.")
		return tr("장작을 담을 공간이 부족해요.")
	if resolved.is_empty():
		if _too_big_to_chop(selected_cell):
			return tr("%s · 벌목용 도끼가 필요해요") % tr(_grid.tree_at(selected_cell).display_name)
		if _grid.stumps.has(selected_cell):
			return tr("그루터기 · 벌목용 도끼가 필요해요")
		if _grid.can_harvest(selected_cell):
			var crop: Resource = _grid.planted_crop(selected_cell)
			if _player.inventory == null or not _player.inventory.can_store(_grid.harvest_id(selected_cell), 1):
				return tr("인벤토리에 수확물을 담을 공간이 필요합니다.")
			return tr("%s 수확 · %s 필요") % [tr(crop.display_name), crop.harvest_requirement()]
		var regrowing: Resource = _grid.planted_crop(selected_cell)
		if regrowing != null and _grid.harvest_count(selected_cell) > 0:
			if _grid.is_watered(selected_cell):
				return tr("%s · 다시 자라는 중") % tr(regrowing.display_name)
			return tr("%s · 물을 주면 다시 자라요") % tr(regrowing.display_name)
		var selected: Resource = _player.inventory.selected_item() if _player.inventory != null else null
		if _grid.can_plant(selected_cell) and selected != null and selected.crop != null and _player.inventory.progression.level("farming") < selected.crop.planting_level:
			return tr("%s · 농사 Lv.%d 필요") % [tr(selected.crop.display_name), selected.crop.planting_level]
		if _grid.can_plant(selected_cell) and selected != null and selected.crop != null and not selected.crop.seasons.has(_grid.season_id):
			var seasons := SeasonCatalog.labels_for(selected.crop.seasons)
			var source_name: String = selected.crop.display_name
			var last_character := source_name.unicode_at(source_name.length() - 1)
			var hint := tr("%s은 %s에 심을 수 있어요.") if (last_character - 0xAC00) % 28 != 0 else tr("%s는 %s에 심을 수 있어요.")
			return hint % [tr(source_name), "·".join(seasons)]
		if _grid.can_water(selected_cell):
			return tr("물뿌리개를 선택하세요.")
		if _grid.can_fertilize(selected_cell):
			return tr("비료를 선택하세요.")
		return tr("이 대상에서 지금 할 수 있는 작업이 없습니다.")
	var action: String = resolved.action
	if action == "gather":
		if not _player.stamina.can_afford(_work_cost(resolved, 0)):
			return tr("기력이 부족해요.")
		return tr("클릭 / Space · %s 줍기") % tr(forage.display_name)
	if _grid.can_harvest(selected_cell):
		var crop: Resource = _grid.planted_crop(selected_cell)
		return tr("클릭 / Space · %s · %d회 중 %d회째 수확 가능 · %s초") % [tr(crop.display_name), crop.harvests_per_plant, _grid.harvest_count(selected_cell) + 1, String.num(_action_duration(action, selected_cell, resolved.equipment), 3).trim_suffix(".0")]
	var planted: Resource = _grid.planted_crop(selected_cell)
	if planted != null and _grid.harvest_count(selected_cell) > 0 and not _grid.is_watered(selected_cell) and action == "water":
		return tr("%s · 물을 주면 다시 자라요 · 클릭 / Space로 물 주기") % tr(planted.display_name)
	var label := tr("땅 갈기")
	if action == "plant":
		label = tr("%s 심기") % tr(_player.inventory.selected_item().crop.display_name)
	elif action == "water":
		label = tr("물 주기")
	elif action == "fertilize":
		label = tr("비료 주기")
	if action == "shake":
		var seconds: int = _grid.shake_seconds_left(selected_cell)
		if seconds > 0:
			return tr("클릭 / Space · 나무 흔들기 · 나뭇가지 대기 %d초") % seconds
		label = tr("나무 흔들기")
	elif action == "chop":
		label = tr("벌목")
	elif action == "uproot":
		label = tr("그루터기 캐기")
	elif action == "split":
		return tr("클릭 / Space · 장작 쪼개기 · 목재 1개 → 장작 %d개") % _grid.SPLIT_YIELD
	return tr("클릭 / Space · %s") % label

func on_work_frame_changed() -> void:
	if is_working() and active_action in ["chop", "uproot"] and active_tool != _player.bare_hands_tool and _player.get_node("Visual").frame == 3:
		axe_struck.emit(work_cell, _player.position)

func cancel() -> bool:
	if not is_working():
		return false
	state = State.CANCELLED
	active_tool = null
	_elapsed = 0.0
	message = tr("작업 취소 · 진행률 초기화")
	_player.refresh_visual()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("cancel_work") and is_working():
		cancel()
		get_viewport().set_input_as_handled()
