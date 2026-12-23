extends RefCounted

const Hearth := preload("res://features/cooking/hearth.gd")
const SIZE := Vector2i(4, 3)
const ART_SCALE := 1.8
const COST := 22000
const MATERIALS := {"wood": 30, "pebble": 20}
const DAYS := 2
const STOVE := Vector2i(-1, -1)

var kitchen: Hearth
var kitchen_side := 0  # -1 왼쪽 벽, 0 미배치, 1 오른쪽 벽
var contract_day := -1
var finished := false

func _init() -> void:
	_reset_kitchen()

func _reset_kitchen() -> void:
	kitchen = Hearth.new()
	kitchen.campfires[STOVE] = 0.0

func started() -> bool:
	return contract_day >= 0

func is_heating() -> bool:
	var meal = kitchen.meals.get(STOVE)
	return meal != null and not meal.ready and kitchen.campfires[STOVE] > 0

func phase(day: int) -> int:
	return clampi(day - contract_day, 0, DAYS) if started() else -1

func can_pay(inv) -> bool:
	return inv.money >= COST and inv.exchange(MATERIALS, {}, true)

func survey(grid, standing: Vector2i) -> Dictionary:
	var lot := Rect2i(grid.cabin_lot.position - Vector2i.ONE, SIZE)
	var site := {"lot": lot, "blocked": [], "fields": [], "crops": {}, "plants": {}, "error": ""}
	if started() or not grid.cabin_lot.has_area() or lot.has_point(standing):
		site.error = tr("집터를 비워 주세요.")
		return site
	site.error = grid.cabin_site_error(lot.position, {}, false, true)
	for y in range(lot.position.y, lot.end.y):
		for x in range(lot.position.x, lot.end.x):
			var cell := Vector2i(x, y)
			if grid.footprint_obstacle_reason(Rect2i(cell, Vector2i.ONE), grid.cabin_lot) != "" or grid.bed_rect.has_point(cell):
				site.blocked.append(cell)
	for vertex in grid.sprinklers:
		if grid.sprinkler_area(vertex).intersects(lot):
			site.error = tr("시설과 겹칩니다.")
	var saved: Dictionary = grid.boundary.snapshot()
	for cell: Vector2i in grid.boundary.extra:
		if not lot.has_point(cell):
			continue
		site.fields.append(cell)
		saved.cells.erase(cell)
		var crop: Resource = grid.planted_crop(cell)
		if crop:
			site.plants[cell] = crop.id
			site.crops[crop.id] = site.crops.get(crop.id, 0) + 1
	var front: Rect2i = grid.cabin_front(grid.cabin_lot.position)
	var entries: Array[Vector2i] = [front.position, front.position + Vector2i.RIGHT]
	if not grid.Boundary.new(grid.bed_rect, grid.home, grid.uses_east_lane()).read_saved(saved):
		site.error = tr("밭이 둘로 나뉘어요. 텐트를 옮겨 주세요.")
	elif not grid._keeps_access(lot, standing, grid.cabin_lot, entries):
		site.error = tr("집 앞을 오갈 길이 필요해요.")
	return site

func sign(grid, inv, standing: Vector2i, day: int, roof: String, approved: Dictionary) -> bool:
	if started() or day < 0 or roof not in grid.CABIN_COLORS or not can_pay(inv):
		return false
	var current := survey(grid, standing)
	if current.is_empty() or current != approved or current.error != "":
		return false
	contract_day = day
	inv.money -= COST
	grid.reserve_home(current.lot, roof)
	inv.exchange(MATERIALS, {})
	return true

func snapshot() -> Dictionary:
	if not started():
		return {}
	var state := {"day": contract_day, "finished": finished, "fuel": kitchen.campfires[STOVE]}
	state.kitchen_side = kitchen_side
	if kitchen.fuel_queues.has(STOVE):
		state.queue = kitchen.fuel_queues[STOVE].duplicate(true)
	if kitchen.meals.has(STOVE):
		state.meal = kitchen.meals[STOVE].snapshot()
	return state

func restore(state: Variant, catalog: Dictionary) -> bool:
	if not state is Dictionary:
		return false
	_reset_kitchen()
	kitchen_side = 0
	contract_day = -1
	finished = false
	if state.is_empty():
		return true
	if not state.get("day") is int or state.day < 0 or not state.get("finished") is bool:
		return false
	if not state.get("fuel") is float or not is_finite(state.fuel) or state.fuel < 0:
		return false
	# 이전 저장에서 사용 중이던 주방은 기존 위치로 복원한다.
	var side: Variant = state.get("kitchen_side", 1 if state.fuel > 0 or state.has("meal") else 0)
	if not side is int or side not in [-1, 0, 1]:
		return false
	if not state.finished and (side != 0 or state.fuel or state.has("queue") or state.has("meal")):
		return false
	kitchen_side = side
	contract_day = state.day
	finished = state.finished
	kitchen.campfires[STOVE] = state.fuel
	if state.has("queue"):
		if not Hearth._valid_fuel_queue(state.queue, state.fuel):
			return false
		kitchen.fuel_queues[STOVE] = state.queue.duplicate(true)
	if state.has("meal"):
		if not Hearth.Meal.valid(state.meal, catalog):
			return false
		kitchen.meals[STOVE] = Hearth.Meal.restore(state.meal, catalog)
		kitchen.meals[STOVE].fuel_queue = kitchen.fuel_queues.get(STOVE, [])
	return true
