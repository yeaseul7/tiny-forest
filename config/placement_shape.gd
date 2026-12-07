extends Resource

@export var rotatable := false
@export var tiles := Vector2i.ONE
# 0이면 캐릭터와의 거리를 제한하지 않는다.
@export var placement_radius := 0
@export var home_only := true
@export var draw_offset := Vector2.ZERO
# 중심에서 접지점까지 원본 높이에 대한 비율. 렌더링 배율과 점유 칸 수는 독립적이다.
@export_range(0.0, 0.5) var foot_fraction := 0.5

func area(target: Vector2i, standing: Vector2i, rotation: int = 0) -> Rect2i:
	var size := tiles if rotation % 2 == 0 else Vector2i(tiles.y, tiles.x)
	var look := (target - standing).sign()
	var step := Vector2i(look.x if look.x != 0 else -look.y, look.y if look.y != 0 else look.x)
	var last := target + (size - Vector2i.ONE) * step
	return Rect2i(target.min(last), size)

func foot_offset(height: float) -> Vector2:
	return Vector2.DOWN * height * foot_fraction
