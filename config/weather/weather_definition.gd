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
@export var particles: Array[Resource] = []

func chance_in(season_id: String) -> float:
	return clampf(float(season_chances.get(season_id, 0.0)), 0.0, 1.0)
