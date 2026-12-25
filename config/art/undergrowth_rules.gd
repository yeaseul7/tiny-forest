extends Resource

# 0~19는 제거한 장식 시트, 20~23은 들꽃, 24~25는 덤불, 26은 낮은 풀, 27은 이끼 바위다.
const FLOWERS := 20
const BUSHES := 24
const SHORT_GRASS := 26
const MOSSY_ROCK := 27
const ROCK_ATLAS := 4
const ROOT := 11
const LOW := [0, 1, 2, SHORT_GRASS]
const TALL := [4, 5, 6]
const WEEDS := [3, 7, 8, 9]
const SHRUB := [10, 24, 25]
const BLOOMS := [20, 21, 22, 23]
const ROCK := [MOSSY_ROCK, 17, 18]
const GROUPS := [LOW, TALL, WEEDS, BLOOMS, [], SHRUB, ROCK]

@export var cover: Dictionary[String, int]
@export var meadow: Dictionary[String, PackedInt32Array]
@export var verge: Dictionary[String, PackedInt32Array]
@export var edge: Dictionary[String, PackedInt32Array]
@export var litter: Dictionary[String, PackedInt32Array]

func choose(cell: Vector2i, seed_value: int, season: String, patch: float, near_path: bool, wooded: bool) -> int:
	var bits := hash(Vector3i(cell.x, cell.y, seed_value ^ 0x5B31))
	if bits % 100 >= clampi(cover[season] + roundi(patch * 48.0), 14, 100):
		return -1
	var habitat := meadow
	if near_path:
		habitat = verge
	elif wooded or patch > 0.20:
		habitat = edge
	var groups := habitat[season]
	var group := groups[(bits >> 9) % groups.size()]
	var pool: PackedInt32Array = litter[season] if group == 4 else PackedInt32Array(GROUPS[group])
	return pool[(bits >> 18) % pool.size()]

static func source(index: int) -> int:
	if index < FLOWERS:
		return -1
	if index == MOSSY_ROCK:
		return ROCK_ATLAS
	return 2 if index < BUSHES else 1

static func coords(index: int) -> Vector2i:
	if index == MOSSY_ROCK:
		return Vector2i.ZERO
	if index < FLOWERS:
		return Vector2i(index % 4, index / 4)
	if index < BUSHES:
		return Vector2i(index - FLOWERS, 0)
	return Vector2i(0 if index == SHORT_GRASS else index - BUSHES + 4, 0)
