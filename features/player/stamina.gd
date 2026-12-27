extends RefCounted

signal changed(value: float)
signal insufficient

enum Rest { NONE, GROUND, BENCH, FIRE, BED, STANDING }

const MAXIMUM := 100
const EXHAUSTED_SPEED_RATIO := 0.6
const CRAFT := 2
const PLACE := 1
const COSTS := {
	"gather": 3, "weed_pull": 3, "plant": 2, "water": 3,
	"fertilize": 2, "harvest": 2, "chop": 10, "expand": 15,
}

var current := float(MAXIMUM)
var exhausted: bool:
	# 날씨 배율로 남은 소수점 기력도 HUD에 표시되는 정수와 맞춘다.
	get: return current < 1.0
var weather: Resource
var _rest_credit := 0.0
var _rest_mode := Rest.NONE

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

func rest(delta: float, mode: Rest) -> void:
	if mode != _rest_mode:
		_rest_mode = mode
		_rest_credit = 0.0
	if current >= MAXIMUM or mode == Rest.NONE:
		_rest_credit = 0.0
		return
	var rate := 0.0
	match mode:
		Rest.STANDING: rate = 0.5
		Rest.GROUND: rate = 3.0
		Rest.BENCH: rate = 3.0 if weather and weather.id != &"clear" else 4.0
		Rest.FIRE: rate = 6.0
		Rest.BED: rate = 8.0
	_rest_credit += delta * rate
	var points := floori(_rest_credit + 0.000001)
	if points > 0:
		_rest_credit = maxf(0.0, _rest_credit - points)
		current = minf(MAXIMUM, current + points)
		changed.emit(current)
