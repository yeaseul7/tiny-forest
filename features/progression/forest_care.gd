extends RefCounted

const Orchard := preload("res://features/progression/orchard.gd")
const NUTS := {"oak_sapling": "acorn", "chestnut_sapling": "chestnut", "walnut_sapling": "walnut"}
const MATURE := 5
const SEASONS := ["spring", "summer", "autumn", "winter"]
const VISITORS := {"butterfly": "나비", "dragonfly": "잠자리"}
const ICONS := {
	"butterfly": preload("res://assets/items/life/butterfly.png"),
	"dragonfly": preload("res://assets/items/life/dragonfly.png"),
}

static func handles(id: String) -> bool:
	return id in NUTS or id in ["berry_grove", "mushroom_patch", "nectar_garden", "eco_pond"]

static func visitor(id: String, clock: RefCounted) -> String:
	if clock.evening_or_night:
		return ""
	if id == "nectar_garden" and clock.season_id != "winter":
		return "butterfly"
	if id == "eco_pond" and clock.season_id == "summer":
		return "dragonfly"
	return ""

# 주변 두 칸 안의 실제 나무와 수원을 확인한다. 군락 전체를 매 프레임 순회하지 않는다.
static func mushroom_state(field: RefCounted, grid: RefCounted, cell: Vector2i) -> String:
	var shade := false
	var damp: bool = grid.raining or field.day - field.wet_day <= 1
	for y in range(-2, 3):
		for x in range(-2, 3):
			if x*x + y*y > 4:
				continue
			var pos := cell + Vector2i(x, y)
			var other: Dictionary = field.sites.get(pos, {})
			var id: String = other.get("id", "")
			if grid.tree_feet.has(pos) or (id in NUTS and field.day - other.planted >= MATURE):
				shade = true
			elif id in Orchard.TREES and id not in Orchard.BUSHES and field.day - other.planted >= Orchard.TREES[id].grow:
				shade = true
			elif id == "eco_pond":
				damp = true
	if not shade:
		return "sun"
	if not damp:
		return "dry"
	var age: int = field.day - field.sites[cell].last
	return "ready" if age >= 2 else ("picked" if age == 0 else "buds")

static func state(field: RefCounted, grid: RefCounted, cell: Vector2i) -> String:
	var site: Dictionary = field.sites[cell]
	var season: String = grid.season_id
	if site.id in NUTS:
		var age: int = field.day - site.planted
		if age < MATURE:
			return "sprout" if age < 2 else "young"
		if season == "autumn" and site.last == field.day:
			return "picked"
	elif site.id == "mushroom_patch":
		return "winter" if season == "winter" else mushroom_state(field, grid, cell)
	elif site.id == "berry_grove" and site.last == field.day:
		return "picked"
	return season

static func product(id: String, stage: String) -> String:
	if id in NUTS and stage == "autumn":
		return NUTS[id]
	if id == "berry_grove" and stage in SEASONS:
		return Orchard.BUSHES[SEASONS.find(stage)]
	if id == "mushroom_patch" and stage == "ready":
		return "shiitake"
	return ""
