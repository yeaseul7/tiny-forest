extends RefCounted

const REQUIRED_SECONDS := 5.0
const MAX_TAPS_PER_SECOND := 6.5
const ZONE_WIDTH := 0.20
const ZONE_COUNT := 5

var zone := Vector2.ZERO
var speed := 0.0
var holding_since := -1.0
var missed_until := -1.0
var complete := false
var _previous_band := -1
var _intervals: Array[float] = []
var _last_tap := -1.0
var _mean_interval := 0.0

func start() -> void:
	if _previous_band < 0:
		_previous_band = randi_range(0, ZONE_COUNT - 1)
	else:
		_previous_band = (_previous_band + randi_range(1, ZONE_COUNT - 1)) % ZONE_COUNT
	var center := 0.33 + 0.10 * _previous_band + randf_range(-0.014, 0.014)
	zone = Vector2(center - ZONE_WIDTH / 2, center + ZONE_WIDTH / 2)
	complete = false
	reset_input()

func reset_input() -> void:
	_intervals.clear()
	_last_tap = -1.0
	_mean_interval = 0.0
	speed = 0.0
	holding_since = -1.0
	missed_until = -1.0

func advance(now: float) -> void:
	if complete or _mean_interval <= 0.0:
		return
	# 다음 입력이 늦어지면 프레임 사이에도 커서가 느린 쪽으로 돌아간다.
	var interval := maxf(_mean_interval, now - _last_tap)
	speed = clampf(1.0 / (MAX_TAPS_PER_SECOND * interval), 0.0, 1.0)
	if holding_since >= 0.0 and not _in_zone():
		holding_since = -1.0
		missed_until = now + 0.14
	elif holding_since >= 0.0 and now - holding_since >= REQUIRED_SECONDS:
		complete = true

func tap(now: float) -> void:
	if complete:
		return
	advance(now)
	if complete:
		return
	if _last_tap >= 0.0:
		var interval := now - _last_tap
		if interval <= 0.0:
			return
		if interval > 1.4:
			reset_input()
		else:
			_intervals.append(interval)
			if _intervals.size() > 3:
				_intervals.pop_front()
			_mean_interval = 0.0
			for sample in _intervals:
				_mean_interval += sample
			_mean_interval /= _intervals.size()
	_last_tap = now
	advance(now)
	if _in_zone() and holding_since < 0.0:
		holding_since = now

func _in_zone() -> bool:
	return speed >= zone.x and speed <= zone.y
