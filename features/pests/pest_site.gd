extends TextureRect

const WARNING_SECONDS := 0.26

@onready var bug: TextureButton = $Bug
@onready var home := position
var reveal_at := INF
var escape_at := INF

func warn(at: float, exposure: float, flipped: bool) -> void:
	reveal_at = at + WARNING_SECONDS
	escape_at = reveal_at + exposure
	bug.flip_h = flipped

# 잎만 먼저 흔들고, 벌레가 보이는 동안에는 클릭 위치를 고정한다.
func advance(at: float) -> bool:
	if escape_at == INF:
		return false
	if at >= escape_at:
		reset()
		return true
	if at < reveal_at:
		var phase := 1.0 - (reveal_at - at) / WARNING_SECONDS
		position.x = home.x + roundf(sin(phase * TAU * 1.5) * 3)
	else:
		position = home
		bug.show()
	return false

func reset() -> void:
	position = home
	reveal_at = INF
	escape_at = INF
	bug.hide()
