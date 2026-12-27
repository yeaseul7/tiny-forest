extends RefCounted

const SPADE := "root_spade"
const ROOTS := ["deodeok", "balloon_flower_root", "solomons_seal", "kudzu_root"]
const FUNGI := ["reishi", "wood_ear"]
const PLANTS := {
	"deodeok": preload("res://assets/terrain/forage/deodeok.png"),
	"balloon_flower_root": preload("res://assets/terrain/forage/balloon_flower_root.png"),
	"solomons_seal": preload("res://assets/terrain/forage/solomons_seal.png"),
	"kudzu_root": preload("res://assets/terrain/forage/kudzu_root.png"),
	"reishi": preload("res://assets/terrain/forage/reishi.png"),
	"wood_ear": preload("res://assets/terrain/forage/wood_ear.png"),
}
const BUDS := {
	"reishi": preload("res://assets/terrain/forage/reishi_bud.png"),
	"wood_ear": preload("res://assets/terrain/forage/wood_ear_bud.png"),
}
const DUG := preload("res://assets/terrain/forage/dug_root.png")
const CUT := preload("res://assets/terrain/forage/cut_fungus.png")

# 약초는 매일, 버섯은 자리마다 엇갈린 이틀 주기로 발생한다.
static func habitat(grid: RefCounted, cell: Vector2i, day: int) -> String:
	if not grid.contains(cell) or grid.home.has_point(cell):
		return ""
	var spot := posmod(hash(Vector3i(cell.x, cell.y, grid.world_seed ^ 0x27FA)), 54)
	if spot >= 6 or grid.tree_feet.has(cell) or grid.stumps.has(cell) or grid.forage.has(cell) or grid.picked_bush_cells.has(cell):
		return ""
	if grid.has_ground_object(cell) or grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 1.65):
		return ""
	if spot >= 4:
		return FUNGI[spot - 4]
	return ROOTS[(spot + day) % ROOTS.size()] if posmod(hash(Vector3i(cell.x, cell.y, day)), 3) == 0 else ""

static func mature(id: String, cell: Vector2i, day: int) -> bool:
	return id in ROOTS or (day + cell.x + cell.y) % 2 == 1

static func texture(id: String, cell: Vector2i, day: int, picked: bool) -> Texture2D:
	if picked:
		return DUG if id in ROOTS else CUT
	return PLANTS[id] if mature(id, cell, day) else BUDS[id]
