extends Sprite2D

signal crop_bend(cell: Vector2i, angle: float)

# 72×96 작업 시트의 2~4번 프레임 주둥이 끝. 아래, 왼쪽, 오른쪽, 위 순서.
const SPOUTS := [
	[Vector2(49, 73), Vector2(46, 77), Vector2(46, 79)],
	[Vector2(6, 70), Vector2(9, 74), Vector2(6, 76)],
	[Vector2(64, 68), Vector2(66, 74), Vector2(67, 75)],
	[Vector2(63, 63), Vector2(62, 65), Vector2(63, 67)],
]
# 위를 볼 때는 손잡이를 고정하고 주둥이만 밭 쪽으로 향하게 한다.
const GRIPS := [Vector2(47, 56), Vector2(45, 58), Vector2(46, 60)]
const TILTS := [-0.85, -0.93, -0.86]

const DROP := preload("res://assets/effects/weather/rain_streak.png")
const LANES := 5
const PER_STREAM := 10
const FLIGHT := 0.30
const SPRAY := 6
var _drops: Array[Sprite2D] = []

func _ready() -> void:
	for i in LANES * PER_STREAM + SPRAY:
		var drop := Sprite2D.new()
		drop.texture = DROP
		drop.region_enabled = true
		drop.region_rect = Rect2(4, 1, 1, 2 if i % 3 == 0 else 1)
		drop.scale = Vector2.ONE * 1.5
		drop.self_modulate = Color(1.45, 1.35, 1.25) if i % 3 else Color(1.05, 1.2, 1.25)
		add_child(drop)
		_drops.append(drop)

func nozzle(direction: int, pose: int) -> Vector2:
	var tip: Vector2 = SPOUTS[direction][pose]
	if direction == 3:
		var grip: Vector2 = GRIPS[pose]
		return grip + (tip - grip).rotated(TILTS[pose])
	return tip

func clear() -> void:
	if visible:
		hide()
		crop_bend.emit(Vector2i(-1, -1), 0.0)

# 가까이 서면 주둥이가 칸 중심을 넘는다. 그때만 칸 안쪽의 먼 지점까지 뿌린다.
func contact(center: Vector2, tile: float, facing: Vector2i) -> Vector2:
	var aim := center / tile
	if facing.x:
		aim.x = facing.x * minf(maxf(absf(aim.x), 1.04), absf(aim.x) + 0.32)
		aim.y += 0.29
	elif facing.y < 0:
		aim.y -= 0.32
		aim.x += 0.24
	else:
		aim.y += 0.18
		aim.x += 0.12
	return aim * tile

func pour(cell: Vector2i, landing: Vector2, foot: Vector2, direction: int, pose: int, phase: float) -> void:
	show()
	var time := (pose + phase) / 3.0
	var side := direction in [1, 2]
	var count := 5 if side else (6 if direction == 3 else PER_STREAM)
	var fall := 9.0 if side else (19.0 if direction == 3 else 27.0)
	var width := Vector2(6 if direction == 2 else -6, -6) if side else Vector2(10, 2)
	var current := nozzle(direction, pose) - foot - landing
	var previous := nozzle(direction, maxi(0, pose - 1)) - foot - landing
	# 각 방울은 분사된 자세의 주둥이에서 출발한다. 다음 자세로 바뀌어도 날아가던 물은 그대로 이어진다.
	for lane in LANES:
		var fan := (lane - 2) * 0.5
		var end := width * fan
		var flight := FLIGHT - absf(fan) * 0.03
		var shift := fposmod(time * count / flight + lane * 0.38, 1.0)
		for i in PER_STREAM:
			var drop := _drops[lane * PER_STREAM + i]
			var t := (i + shift) / count
			var born := time - t * flight
			drop.visible = t < 1.0 and born >= 0.0 and born <= 1.0 - flight
			if not drop.visible:
				continue
			var origin := current if int(born * 3) == pose else previous
			var point := origin.lerp(end, t)
			# 물방울은 주둥이 앞에서 퍼지고 중력에 따라 점차 가파르게 떨어진다.
			var arc := t * (1.0 - t)
			point.y -= arc * fall
			if direction == 3:
				point.x += arc * 5.0
			drop.position = point.round()
	var impact := time - (FLIGHT - 0.03)
	frame = 0 if impact < 0 else 2 + int(impact * 14) % 2
	for i in SPRAY:
		var bead := _drops[LANES * PER_STREAM + i]
		var age := impact * 3.5 - (i % 3) * 0.23
		var t := fposmod(age, 1.0)
		bead.visible = age >= 0.0 and t < 0.9
		var sign_x := -1 if i % 2 else 1
		bead.position = Vector2(sign_x * (3 + 8 * t), 2 - (4 + i % 3) * 4 * t * (1 - t)).round()
	var lean := smoothstep(0.0, 0.22, impact) * (1.0 - smoothstep(0.48, 0.77, impact))
	crop_bend.emit(cell, lean * (-0.11 if direction == 1 else 0.11))
