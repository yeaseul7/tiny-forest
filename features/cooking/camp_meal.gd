extends RefCounted

const Food = preload("res://config/cooked_food.gd")

const GRACE := 30.0
const WARNING_SECONDS := 10.0
const CHARCOAL := "charcoal"
const CHARCOAL_COOK_RATE := 1.25
const CHARCOAL_HEAT_RATE := 0.5
enum Stage { COOKING, READY, WARNING, BURNT }

var food: Food
# 조리량과 완성 후 누적 열은 장작 기준으로 저장한다. 연료가 바뀌어도 진행률은 유지한다.
var extra_heat := 0.0
var fuel_queue: Array = []
var remaining: float:
	get: return seconds_for(GRACE - extra_heat, fuel_queue, true)
var stage: Stage:
	get:
		if not ready:
			return Stage.COOKING
		if remaining <= 0.0:
			return Stage.BURNT
		return Stage.WARNING if remaining <= WARNING_SECONDS else Stage.READY
var burnt: bool:
	get: return stage == Stage.BURNT
var elapsed := 0.0
var ready: bool:
	get: return elapsed >= food.cook_seconds

func _init(dish: Food, seconds := 0.0, heat := 0.0) -> void:
	food = dish
	elapsed = seconds
	extra_heat = heat

static func seconds_for(units: float, queue: Array, heating := false) -> float:
	var total := 0.0
	var rate := 1.0
	for run in queue:
		rate = 1.0
		if run.id == CHARCOAL:
			rate = CHARCOAL_HEAT_RATE if heating else CHARCOAL_COOK_RATE
		if units <= run.seconds * rate:
			break
		units -= run.seconds * rate
		total += run.seconds
	return total + units / rate

func advance(seconds: float, charcoal := false) -> void:
	if burnt or seconds <= 0:
		return
	var rate := CHARCOAL_COOK_RATE if charcoal else 1.0
	var cooking := minf(seconds, (food.cook_seconds - elapsed) / rate)
	elapsed += cooking * rate
	if food.cook_seconds - elapsed < 0.000001:
		elapsed = food.cook_seconds
	extra_heat += (seconds - cooking) * (CHARCOAL_HEAT_RATE if charcoal else 1.0)
	if GRACE - extra_heat < 0.000001:
		extra_heat = GRACE

func snapshot() -> Array:
	return [food.id, elapsed, extra_heat]

static func restore(data: Array, catalog: Dictionary):
	return new(catalog[data[0]], data[1], data[2] if data.size() == 3 else 0.0)

# 상자처럼 가방에서 빠진 수확물의 의뢰 출처를 조리 중에도 보존한다.
static func storage_key(cell: Vector2i) -> String:
	return "fire_%d_%d" % [cell.x, cell.y]

static func valid(data: Variant, catalog: Dictionary) -> bool:
	if not data is Array or data.size() not in [2, 3] or not data[0] is String:
		return false
	var dish: Resource = catalog.get(data[0])
	if not dish is Food or not data[1] is float or not is_finite(data[1]) or data[1] < 0 or data[1] > dish.cook_seconds:
		return false
	# 기존 저장은 완성 후 가열 시간이 없다.
	if data.size() == 2:
		return true
	return data[2] is float and is_finite(data[2]) and data[2] >= 0 and data[2] <= GRACE and (data[2] == 0 or data[1] == dish.cook_seconds)
