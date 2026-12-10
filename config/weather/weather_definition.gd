extends Resource
## 날씨 한 종류의 예보 아이콘·화면 연출·계절별 하루 확률.

@export var id: StringName
@export var icon: Texture2D
## 월드에 곱하는 색조. HUD에는 적용하지 않는다.
@export var tint := Color.WHITE
## 계절 ID → 그날 이 날씨가 될 확률(0~1). 없는 계절에는 오지 않는다.
@export var season_chances: Dictionary = {}
## 물을 주지 않은 빈 농지에 덮는 마른 흙 갈라짐. 없으면 표시하지 않는다.
@export var dry_cracks: Texture2D
## true면 이 날씨가 이어지는 동안 경작한 농지가 모두 물을 준 상태가 된다.
@export var waters_farmland := false
## true면 이 날씨에는 주민이 가끔 하는 행동(끄덕임·먼지 털기·망치질)을 쉬고 대기 동작만 한다.
@export var calms_residents := false
## true면 이 날씨에는 의뢰 없이 집 앞에 나와 있던 주민이 집 안에 머문다. 의뢰 중인 주민은 하던 일을 이어간다.
@export var shelters_residents := false
@export var particles: Array[Resource] = []

func chance_in(season_id: String) -> float:
	return clampf(float(season_chances.get(season_id, 0.0)), 0.0, 1.0)
