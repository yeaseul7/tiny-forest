extends RefCounted

signal changed(value: float)
signal insufficient

const MAXIMUM := 100
const CRAFT := 2
const PLACE := 1
const COSTS := {
	"gather": 3, "weed_pull": 3, "plant": 2, "water": 3,
	"fertilize": 2, "harvest": 2, "chop": 10, "expand": 15,
}

var current := float(MAXIMUM)
var weather: Resource
var _rest_credit := 0.0

func work_cost(action: String, tool: Resource, cells: int) -> float:
	if action == "place_fence":
		return PLACE
	var base: int = tool.till_stamina * cells if action == "till" else COSTS.get(action, 0)
	return base * weather.work_stamina_percent / 100.0 if weather else float(base)

func can_afford(cost: float) -> bool:
	if current >= cost:
		return true
	insufficient.emit()
	return false

func spend(cost: float) -> void:
	assert(cost >= 0 and current >= cost)
	if cost > 0:
		current = roundf((current - cost) * 100.0) / 100.0
		changed.emit(current)

func restore(value: float = MAXIMUM) -> void:
	current = clampf(value, 0, MAXIMUM)
	_rest_credit = 0.0
	changed.emit(current)

func rest(delta: float, seated: bool, sleeping: bool, by_fire := false) -> void:
	if current >= MAXIMUM or not (seated or sleeping):
		_rest_credit = 0.0
		return
	var seated_rate := 0.5 if not by_fire and weather and weather.id != &"clear" else 1.0
	_rest_credit += delta * (2.0 if sleeping else seated_rate)
	var points := floori(_rest_credit + 0.000001)
	if points > 0:
		_rest_credit = maxf(0.0, _rest_credit - points)
		current = minf(MAXIMUM, current + points)
		changed.emit(current)
