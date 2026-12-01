extends RefCounted

# 밭 외곽에서도 울타리 안에 서도록 대상 중심에서 0.6칸 떨어진 위치를 사용한다.
static func stand_by(player: Node2D, cell: Vector2i, direction := Vector2i.DOWN) -> void:
	player.position = player.grid.cell_center(cell) - Vector2(direction) * player.grid.tile_size * 0.6
	player.facing = direction
	player.is_moving = false
	player.refresh_visual()
	player.get_node("Tilling").select_cell(cell)
