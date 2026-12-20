extends RefCounted

const Food = preload("res://config/cooked_food.gd")

const GRACE := 30.0
const WARNING_SECONDS := 10.0
enum Stage { COOKING, READY, WARNING, BURNT }

var food: Food
var extra_heat := 0.0
var remaining: float:
	get: return GRACE - extra_heat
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

func advance(seconds: float) -> void:
	if burnt or seconds <= 0:
		return
	var cooking := minf(seconds, food.cook_seconds - elapsed)
	elapsed += cooking
	extra_heat = minf(GRACE, extra_heat + (seconds - cooking))
	# 프레임별 누적 오차로 경계에서 한 프레임이 더 걸리지 않게 한다.
	if remaining < 0.000001:
		extra_heat = GRACE
	elif absf(remaining - WARNING_SECONDS) < 0.000001:
		extra_heat = GRACE - WARNING_SECONDS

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
