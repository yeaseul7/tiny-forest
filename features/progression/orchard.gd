extends RefCounted

const Calendar := preload("res://game/game_calendar.gd")
const Shape := preload("res://config/placement_shape.gd")
const BASKET := "fruit_basket"
const FORAGE_BASKET := "forage_basket"
const BUSHES := ["wild_cherry", "black_raspberry", "wild_grape", "rosehip"]
const POLE := "fruit_pole"
const PEACH := "peach_sapling"
const WILD := "mulberry"
const TREES := {
	"wild_cherry": {"fruit": "wild_cherry", "season": "spring", "grow": 0, "regrow": 1},
	"black_raspberry": {"fruit": "black_raspberry", "season": "summer", "grow": 0, "regrow": 1},
	"wild_grape": {"fruit": "wild_grape", "season": "autumn", "grow": 0, "regrow": 1},
	"rosehip": {"fruit": "rosehip", "season": "winter", "grow": 0, "regrow": 1},
	PEACH: {"fruit": "peach", "season": "summer", "grow": 5, "regrow": 3},
	WILD: {"fruit": WILD, "season": "summer", "grow": 5, "regrow": 1},
	"plum_sapling": {"fruit": "plum", "season": "spring", "grow": 5, "regrow": 3},
	"apple_sapling": {"fruit": "apple", "season": "autumn", "grow": 7, "regrow": 3},
	"persimmon_sapling": {"fruit": "persimmon", "season": "autumn", "grow": 7, "regrow": 4},
	"yuzu_sapling": {"fruit": "yuzu", "season": "winter", "grow": 7, "regrow": 4},
}

static func wild_fruit(id: String) -> bool:
	return id == WILD or id in BUSHES

static func cultivated(id: String) -> bool:
	return TREES.has(id) and not wild_fruit(id)

static func can_wrap(site: Dictionary, today: int) -> bool:
	return cultivated(site.id) and not site.get("wrapped", false) and not site.get("insulated", false) and today - site.planted < TREES[site.id].grow

static func insulate(site: Dictionary, today: int, season: String) -> void:
	if season == "winter" and site.get("wrapped", false) and today - site.planted < TREES[site.id].grow:
		site.insulated = true

static func stage(site: Dictionary, today: int, season: String) -> String:
	var spec: Dictionary = TREES[site.id]
	var age: int = today - site.planted + int(site.get("insulated", false))
	if age < 2 and spec.grow > 0:
		return "sapling"
	if age < spec.grow:
		if site.id == "plum_sapling" and season == "spring" and age == spec.grow - 1:
			return "spring"
		return "young"
	if season == spec.season:
		return "ripe" if site.last < 0 or today - site.last >= spec.regrow else "picked"
	if season == "summer":
		return "mature"
	if season == "spring" and site.id == PEACH:
		var spring_day := today % Calendar.DAYS_PER_SEASON
		if spring_day < 5:
			return "bud"
		return "spring" if spring_day < 20 else "mature"
	return season

# 표시와 실행 모두 발 위치에서 같은 순서로 판정한다. 산과일은 별도 채집이다.
static func targets(sites: Dictionary, today: int, season: String, standing: Vector2i, facing: Vector2i, held: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if held not in [BASKET, POLE, FORAGE_BASKET]:
		return result
	var offsets := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT] if held != POLE else [facing, facing * 2]
	for step: Vector2i in offsets:
		var cell := standing + step
		var site: Dictionary = sites.get(cell, {})
		var id: String = site.get("id", "")
		var eligible := wild_fruit(id) if held == FORAGE_BASKET else cultivated(id)
		if eligible and stage(site, today, season) == "ripe":
			result.append(cell)
			if held == POLE:
				break
	return result

static func site_at(id: String, today: int) -> Dictionary:
	return {"id": id, "planted": today, "last": -1, "stock": [], "lit": false, "next": 0.0}

# 농장 가장자리의 기존 나무 근처에 한 그루만 정착시킨다. 기존 저장도 빈자리만 쓴다.
static func grow_wild(grid: RefCounted, sites: Dictionary, standing: Vector2i, today: int) -> void:
	for site: Dictionary in sites.values():
		if site.id == WILD:
			return
	var area: Rect2i = grid.home.grow(-1)
	var shape := Shape.new()
	for tree: Vector2i in grid.tree_feet:
		if not area.has_point(tree):
			continue
		for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var pos: Vector2i = tree + direction * 3
			if not area.has_point(pos) or grid.bed_rect.grow(3).has_point(pos) or pos.distance_squared_to(standing) < 9:
				continue
			if grid._free_yard_cell(pos, {}) and not grid.village_paths.shop_cells.has(pos) and grid.can_place_shape(shape, pos, standing) and grid.can_move(pos + Vector2i.DOWN, pos):
				sites[pos] = site_at(WILD, today)
				return

# 숲 근처의 빈 잔디에 두 포기를 두고, 가능하면 가운데 한 칸에서 둘 다 담게 한다.
static func refresh_bushes(grid: RefCounted, sites: Dictionary, standing: Vector2i, today: int) -> void:
	var current := ""
	for id: String in BUSHES:
		if TREES[id].season == grid.season_id:
			current = id
	var present: Array[Vector2i] = []
	for cell: Vector2i in sites.keys():
		if sites[cell].id in BUSHES:
			if sites[cell].id == current:
				present.append(cell)
			else:
				sites.erase(cell)
	if current.is_empty() or present.size() >= 2:
		return
	var origins: Array[Vector2i] = []
	if current == "wild_grape":
		for cell: Vector2i in grid.forage:
			if grid.home.has_point(cell) and grid.forage[cell].id == "vine":
				origins.append(cell)
	origins.append_array(grid.tree_feet.keys())
	var area: Rect2i = grid.home.grow(-1)
	var shape := Shape.new()
	for origin in origins:
		if not area.has_point(origin):
			continue
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var middle := origin + direction * 2
			if not area.has_point(middle) or not grid._free_yard_cell(middle, {}):
				continue
			var side := Vector2i(direction.y, -direction.x)
			for pos: Vector2i in [middle + side, middle - side]:
				if not area.has_point(pos) or grid.bed_rect.grow(3).has_point(pos) or pos.distance_squared_to(standing) < 9:
					continue
				if not grid._free_yard_cell(pos, {}) or grid.village_paths.shop_cells.has(pos):
					continue
				if grid.can_move(middle, pos) and grid.can_place_shape(shape, pos, standing):
					sites[pos] = site_at(current, today)
					present.append(pos)
					if present.size() == 2:
						return
