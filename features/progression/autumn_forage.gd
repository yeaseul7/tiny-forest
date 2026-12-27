extends RefCounted

const TREES := ["chestnut", "ginkgo", "walnut", "pine_cone"]
const LEAF := "fallen_leaf"
const RAKE := "rake"

# 마을 밖에 이미 서 있는 나무만 사용한다. 청크를 다시 불러도 수종은 같다.
static func species(grid: RefCounted, cell: Vector2i) -> String:
	if grid.home.has_point(cell):
		return ""
	var index := posmod(hash(Vector3i(cell.x, cell.y, grid.world_seed ^ 0x22FA)), 10)
	return TREES[index] if index < TREES.size() else ""

static func find(grid: RefCounted, cell: Vector2i, today: int) -> String:
	if grid.season_id != "autumn" or not grid.contains(cell) or grid.home.has_point(cell):
		return ""
	if grid.tree_feet.has(cell):
		return species(grid, cell)
	if posmod(hash(Vector3i(cell.x, cell.y, today)), 41) != 0:
		return ""
	if grid.forage.has(cell) or grid.picked_bush_cells.has(cell) or grid.has_ground_object(cell) or grid.stumps.has(cell) or grid.near_trail(Vector2(cell) + Vector2(0.5, 0.5), 1.65):
		return ""
	return LEAF
