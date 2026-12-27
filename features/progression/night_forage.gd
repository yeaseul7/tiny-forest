extends RefCounted

const Forest := preload("res://features/progression/forest_forage.gd")
const Autumn := preload("res://features/progression/autumn_forage.gd")
const COLLECT := ["glow_mushroom", "evening_primrose", "night_dew"]
const INSECTS := {"firefly": "반딧불이", "night_moth": "밤나방"}
const JAR := preload("res://assets/items/life/firefly_jar.png")
const MOTH := preload("res://assets/items/life/night_moth.png")
const WINGS := [preload("res://assets/effects/life/firefly.png"), preload("res://assets/effects/life/firefly_folded.png")]
const PLANTS := {
	"glow_mushroom": [
		preload("res://assets/terrain/forage/glow_mushroom_day.png"),
		preload("res://assets/terrain/forage/glow_mushroom.png"),
		preload("res://assets/terrain/forage/glow_mushroom_picked.png"),
	],
	"evening_primrose": [
		preload("res://assets/terrain/forage/evening_primrose_bud.png"),
		preload("res://assets/terrain/forage/evening_primrose.png"),
		preload("res://assets/terrain/forage/evening_primrose_picked.png"),
	],
	"night_dew": [
		preload("res://assets/terrain/forage/dew_grass.png"),
		preload("res://assets/terrain/forage/night_dew.png"),
		preload("res://assets/terrain/forage/dew_grass.png"),
	],
}

# 날짜와 위치로 정해진 자리는 충돌이나 영구 시설을 만들지 않는다.
static func habitat(grid: RefCounted, cell: Vector2i, day: int) -> String:
	if not grid.contains(cell) or grid.forage.has(cell) or grid.picked_bush_cells.has(cell):
		return ""
	var id := ""
	for direction: Vector2i in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if grid.stumps.has(cell + direction):
			id = "glow_mushroom"
			break
	if id.is_empty():
		# 넓은 숲에서는 마을보다 성기게 자란다.
		var frequency := 48 if grid.home.has_point(cell) else 384
		match posmod(hash(Vector3i(cell.x, cell.y, day)), frequency):
			0: id = "evening_primrose"
			1: id = "night_dew"
			2: id = "firefly"
			_: return ""
	if grid.home.has_point(cell):
		return id if grid._free_yard_cell(cell, {}) and not grid.village_paths.shop_cells.has(cell) else ""
	if id == "firefly" or grid.tree_feet.has(cell) or grid.stumps.has(cell) or grid.has_ground_object(cell) or grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 1.65):
		return ""
	if not Forest.habitat(grid, cell, day).is_empty() or not Autumn.find(grid, cell, day).is_empty():
		return ""
	return id

static func active(id: String, clock: RefCounted, weather: Resource) -> bool:
	match id:
		"evening_primrose", "night_moth": return clock.evening_or_night
		"glow_mushroom": return clock.period == clock.Period.NIGHT
		"night_dew": return clock.period == clock.Period.NIGHT and weather != null and weather.id == &"clear"
		"firefly": return clock.period == clock.Period.NIGHT and clock.season_id == "summer"
	return false

static func insect(grid: RefCounted, cell: Vector2i, clock: RefCounted) -> String:
	var site: Dictionary = grid.field_life.sites.get(cell, {})
	if site.get("id") == "garden_lamp" and site.lit and active("night_moth", clock, null):
		return "night_moth"
	if active("firefly", clock, null) and (site.get("id") == "observation_jar" or habitat(grid, cell, clock.elapsed_days) == "firefly"):
		return "firefly"
	return ""
