extends Sprite2D

signal lift_changed(cell: Vector2i)

# 발을 기준으로 양손이 모이는 위치. 작물은 네 번째 접촉 자세 뒤에만 옮긴다.
const GRIP := {
	Vector2i.DOWN: Vector2(0, -4), Vector2i.LEFT: Vector2(-10, -4),
	Vector2i.RIGHT: Vector2(10, -4), Vector2i.UP: Vector2(7, -8),
}
const CARRY := {
	Vector2i.DOWN: Vector2(0, -13), Vector2i.LEFT: Vector2(-10, -13),
	Vector2i.RIGHT: Vector2(10, -13), Vector2i.UP: Vector2(9, -17),
}
const LIFT_FRAME := 4
var _sounded := false
@onready var player := get_parent()
@onready var body: AnimatedSprite2D = $"../Visual"

func present(cell: Vector2i, progress: float) -> void:
	var count := body.sprite_frames.get_frame_count(body.animation)
	var phase := progress * count
	body.frame = mini(floori(phase), count - 1)
	# 손이나 호미가 흙에 닿을 때 시작해, 작물을 들어 올리는 동안 한 번만 재생한다.
	if body.frame >= LIFT_FRAME - 1 and not _sounded:
		_sounded = true
		$HarvestSound.play()
	if body.frame < LIFT_FRAME:
		return
	if not visible:
		var id: String = player.grid.harvest_id(cell)
		texture = player.inventory.catalog[id].icon
		show()
		lift_changed.emit(cell)
	var unit: float = player.grid.tile_size / 32.0
	var ground: Vector2 = player.grid.cell_center(cell) - player.position
	var grip: Vector2 = GRIP[player.facing] * body.display_scale
	var carry: Vector2 = CARRY[player.facing] * body.display_scale
	var reach := smoothstep(4.0, 5.0, phase)
	var lift := smoothstep(4.9, 6.0, phase)
	position = ground.lerp(grip, reach).lerp(carry, lift).round()
	scale = Vector2.ONE * lerpf(22.0 * unit, 14.0 * body.display_scale, reach) / maxf(texture.get_width(), texture.get_height())

func clear() -> void:
	if _sounded:
		$HarvestSound.stop()
		_sounded = false
	if visible:
		hide()
		texture = null
		lift_changed.emit(Vector2i(-1, -1))
