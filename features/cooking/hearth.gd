extends RefCounted

# 야외 모닥불과 실내 주방의 조리·연료 규칙을 공유한다.
signal chests_changed
signal meal_stage_changed(meal: Meal)

const Meal := preload("res://features/cooking/camp_meal.gd")
var meals: Dictionary[Vector2i, Meal] = {}
const CAMPFIRE := "campfire"
const BURN_SECONDS := 300.0
const CHARCOAL_SECONDS := 900.0
# 값은 남은 초. 0이면 불이 꺼진 설치물이다.
var campfires: Dictionary[Vector2i, float] = {}
# 장작만 남은 화로는 기존 남은 초만 쓴다. 숯을 넣으면 투입 순으로 연소 구간을 보관한다.
var fuel_queues: Dictionary[Vector2i, Array] = {}

const SPLIT_PRODUCT := "split_firewood"

var raining := false

func start_cooking(cell: Vector2i, id: String, inv: RefCounted) -> bool:
	var food: Resource = inv.catalog.get(id)
	if not food is Meal.Food or raining or campfires.get(cell, 0.0) <= 0.0 or meals.has(cell):
		return false
	if not food.unlocked(inv):
		return false
	meals[cell] = Meal.new(food)
	meals[cell].fuel_queue = fuel_queues.get(cell, [])
	if not inv.reserve_meal(food, Meal.storage_key(cell)):
		meals.erase(cell)
		return false
	return true

func take_meal(cell: Vector2i, inv: RefCounted, cancel: bool) -> bool:
	var meal: Meal = meals.get(cell)
	if meal == null or meal.burnt or meal.ready == cancel:
		return false
	var outputs := meal.food.materials() if cancel else {meal.food.id: 1}
	if not inv.exchange({}, outputs, true):
		return false
	_clear_meal(cell, inv, cancel)
	return inv.exchange({}, outputs)

func discard_burnt(cell: Vector2i, inv: RefCounted) -> bool:
	if not meals.has(cell) or not meals[cell].burnt:
		return false
	_clear_meal(cell, inv, false)
	return true

func _clear_meal(cell: Vector2i, inv: RefCounted, cancel: bool) -> void:
	var meal := meals[cell]
	meals.erase(cell)
	var history = inv.progression.history
	var key := Meal.storage_key(cell)
	for id: String in meal.food.materials():
		if history.count("stored_harvest", id, key) > 0:
			history.move_stored_harvest(id, key, 1, false)
			if not cancel:
				history.record_removal("cook", id, 1)
		elif not cancel and id == meal.food.side_ingredient and history.gathered_available(id) > 0:
			history.record("material", id)

static func _valid_fuel_queue(queue: Variant, remaining: float) -> bool:
	if not queue is Array or queue.is_empty() or remaining <= 0:
		return false
	var total := 0.0
	for run in queue:
		if not run is Dictionary or run.get("id") not in [SPLIT_PRODUCT, Meal.CHARCOAL]:
			return false
		if not run.get("seconds") is float or not is_finite(run.seconds) or run.seconds <= 0:
			return false
		total += run.seconds
	return is_finite(total) and absf(total - remaining) < 0.00001

func current_fuel(cell: Vector2i) -> String:
	if campfires.get(cell, 0.0) <= 0:
		return ""
	return fuel_queues[cell][0].id if fuel_queues.has(cell) else SPLIT_PRODUCT

func _extinguish(cell: Vector2i) -> void:
	campfires[cell] = 0.0
	fuel_queues.erase(cell)
	if meals.has(cell):
		meals[cell].fuel_queue = []

func advance_campfires(delta: float) -> void:
	var changed := false
	for cell in campfires:
		if campfires[cell] <= 0.0:
			continue
		if raining:
			_extinguish(cell)
			changed = true
			continue
		var meal: Meal = meals.get(cell)
		var before := meal.stage if meal else Meal.Stage.COOKING
		var time := clampf(delta, 0.0, campfires[cell])
		campfires[cell] -= time
		if fuel_queues.has(cell):
			var queue := fuel_queues[cell]
			# 큰 프레임에서도 연료 경계마다 정확히 나눠 조리와 가열에 적용한다.
			while time > 0.0 and not queue.is_empty():
				var run: Dictionary = queue.front()
				var portion := minf(time, run.seconds)
				if meal:
					meal.advance(portion, run.id == Meal.CHARCOAL)
				time -= portion
				run.seconds -= portion
				if run.seconds < 0.000001:
					queue.pop_front()
					changed = true
			if queue.is_empty():
				campfires[cell] = 0.0
			elif queue.size() == 1 and queue[0].id == SPLIT_PRODUCT:
				fuel_queues.erase(cell)
				if meal:
					meal.fuel_queue = []
		elif meal:
			meal.advance(time)
		if campfires[cell] < 0.000001:
			_extinguish(cell)
			changed = true
		if meal and meal.stage != before:
			meal_stage_changed.emit(meal)
	if changed:
		chests_changed.emit()

func add_fuel(cell: Vector2i, inventory: RefCounted, id: String) -> String:
	if not campfires.has(cell) or id not in [SPLIT_PRODUCT, Meal.CHARCOAL]:
		return ""
	if raining:
		return tr("비가 그친 뒤에 불을 피워요.")
	var charcoal := id == Meal.CHARCOAL
	if not inventory.remove_item(id, 1):
		return tr("숯 1개가 필요해요.") if charcoal else tr("장작 1개가 필요해요.")
	var seconds := CHARCOAL_SECONDS if charcoal else BURN_SECONDS
	var previous := campfires[cell]
	if charcoal or fuel_queues.has(cell):
		if not fuel_queues.has(cell):
			fuel_queues[cell] = []
			if previous > 0:
				fuel_queues[cell].append({"id": SPLIT_PRODUCT, "seconds": previous})
		var queue := fuel_queues[cell]
		if not queue.is_empty() and queue.back().id == id:
			queue.back().seconds += seconds
		else:
			queue.append({"id": id, "seconds": seconds})
		if meals.has(cell):
			meals[cell].fuel_queue = queue
	campfires[cell] += seconds
	if previous == 0:
		inventory.progression.record_action("ignite", CAMPFIRE)
	chests_changed.emit()
	if charcoal:
		return tr("숯을 넣었어요. 15분간 타요.")
	return tr("장작을 더했어요. 불이 5분 더 타요.") if previous > 0 else tr("불을 붙였어요. 장작 하나로 5분간 타요.")

func tend_fire(cell: Vector2i, inventory: RefCounted, add_wood := false) -> String:
	if not campfires.has(cell):
		return ""
	var held: String = SPLIT_PRODUCT if add_wood else inventory.selected_id()
	if held in [SPLIT_PRODUCT, Meal.CHARCOAL]:
		return add_fuel(cell, inventory, held)
	if campfires[cell] > 0.0:
		if not held.is_empty():
			return tr("장작이나 숯을 들고 연료를 더하세요.")
		_extinguish(cell)
		chests_changed.emit()
		return tr("불을 껐어요.")
	if not held.is_empty():
		return tr("맨손으로 불을 붙이세요.")
	return add_fuel(cell, inventory, SPLIT_PRODUCT if inventory.quantity(SPLIT_PRODUCT) > 0 or inventory.quantity(Meal.CHARCOAL) == 0 else Meal.CHARCOAL)
