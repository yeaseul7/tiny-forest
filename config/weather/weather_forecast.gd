extends Resource
## 게임 날짜마다 날씨를 하나 정한다. 같은 날짜는 항상 같은 날씨라 저장하지 않는다.

## 첫 항목은 확률 추첨에서 남은 날의 기본 날씨(맑음)다.
@export var weathers: Array[Resource] = []
## 누적 날짜(0부터) → 고정 날씨 ID
@export var fixed_days: Dictionary = {}
@export var seed := 0

func weather_on(elapsed_days: int, season_id: String) -> Resource:
	if fixed_days.has(elapsed_days):
		var fixed := by_id(StringName(fixed_days[elapsed_days]))
		if fixed != null:
			return fixed
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, elapsed_days])
	var roll := rng.randf()
	for weather: Resource in weathers.slice(1):
		roll -= weather.chance_in(season_id)
		if roll < 0.0:
			return weather
	return weathers[0] if not weathers.is_empty() else null

func by_id(id: StringName) -> Resource:
	for weather: Resource in weathers:
		if weather.id == id:
			return weather
	return null
