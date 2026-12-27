extends RefCounted

const TRELLIS := [
	preload("res://assets/structures/vines/single.png"),
	preload("res://assets/structures/vines/right.png"),
	preload("res://assets/structures/vines/left.png"),
	preload("res://assets/structures/vines/middle.png"),
]

static func texture(grid: RefCounted, id: String, cell: Vector2i, source := Vector2i(-1, -1)) -> Texture2D:
	match id:
		"bamboo_stake":
			if grid.planted_seed(cell) == "kidney_bean_seed" and grid.visual_stage(cell) >= 2:
				return preload("res://assets/structures/vines/wrapped.png")
			return preload("res://assets/structures/vines/stake.png")
		"grape_trellis":
			var ends := 0
			for side in [Vector2i.RIGHT, Vector2i.LEFT]:
				if cell + side != source and grid.plot_items.get(cell + side) == id:
					ends += 1 if side == Vector2i.RIGHT else 2
			return TRELLIS[ends]
		"bird_net":
			return preload("res://assets/structures/vines/net.png")
		"advanced_sprinkler":
			return preload("res://assets/structures/vines/idle.png")
	return null

# 빈 칸과 심은 칸의 가로대는 같은 높이를 유지한다.
static func bounds(grid: RefCounted, cell: Vector2i, id: String) -> Rect2:
	var size: float = grid.tile_size
	var rect := Rect2(Vector2(cell) * size, Vector2.ONE * size)
	if id == "grape_trellis":
		rect.position.y -= size * 0.125
	elif grid.planted_crop(cell) != null:
		if id == "advanced_sprinkler" or (id == "bamboo_stake" and grid.planted_seed(cell) != "kidney_bean_seed"):
			rect.position.x -= size * 0.32
			rect = rect.grow(-size * 0.16)
		elif id == "bamboo_stake":
			rect.position += Vector2(0.075, -0.06) * size
	return rect

static func position_sprite(sprite: Sprite2D, grid: RefCounted, id: String, cell: Vector2i, source := Vector2i(-1, -1)) -> void:
	var rect := bounds(grid, cell, id)
	sprite.position = rect.get_center()
	sprite.scale = rect.size / 32.0
	sprite.texture = texture(grid, id, cell, source)
