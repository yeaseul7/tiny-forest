extends AnimatedSprite2D

const FLIGHT := 0.70
var peck_elapsed := 0.0
var flight_left := 0.0
var flight_start := Vector2.ZERO
var direction := 1.0
var pixel := 1.0

func configure(grid: RefCounted) -> void:
	sprite_frames = preload("res://assets/field_events/sparrow.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	offset = Vector2(-16, -29)
	pixel = grid.tile_size / 32.0
	scale = Vector2.ONE * pixel
	hide()
	grid.events.bird_left.connect(_fly)

func _fly(point: Vector2) -> void:
	flight_start = point
	flight_left = FLIGHT
	peck_elapsed = 0.0
	show()

func advance(grid: RefCounted, foot: Vector2, delta: float, blocked: bool) -> void:
	if blocked:
		return
	if flight_left > 0:
		flight_left = maxf(0, flight_left - delta)
		var t := 1.0 - flight_left / FLIGHT
		pose(&"fly", int(t * 8) % 2)
		position = (flight_start + Vector2(direction * 27, -38) * pixel * t).round()
		visible = flight_left > 0
		return
	grid.events.advance_bird(grid, foot, delta)
	if flight_left > 0:
		pose(&"fly", 0)
		position = flight_start.round()
		return
	var cell: Vector2i = grid.events.pecking_cell
	var feeding: bool = cell != grid.events.NO_CELL
	if not feeding:
		cell = grid.events.active_bird()
	visible = cell != grid.events.NO_CELL
	if not visible:
		return
	var ground: Vector2 = grid.events.bird_ground(grid, cell)
	direction = -1.0 if grid.cell_center(cell).x < grid.events.landing_point(grid, cell).x else 1.0
	if feeding:
		_peck(ground, peck_elapsed)
		peck_elapsed = fmod(peck_elapsed + delta, 0.5)
		return
	peck_elapsed = 0.0
	var elapsed: float = grid.events.APPROACH_SECONDS - grid.events.remaining[cell]
	var height := 0.0
	if elapsed < 0.50:
		pose(&"land", int(elapsed >= 0.25))
		height = 6.0 * (1 - elapsed / 0.50)
	elif grid.events.remaining[cell] > grid.events.PECK_SECONDS:
		var hop := fmod((elapsed - 0.5) * 1.5, 1.0)
		height = 4.0 * sin(PI * hop)
		pose(&"hop", int(height >= 2.0))
	else:
		_peck(ground, grid.events.PECK_SECONDS - grid.events.remaining[cell])
		return
	position = (ground - Vector2.DOWN * height * pixel).round()

func _peck(ground: Vector2, elapsed: float) -> void:
	var bite := fposmod(elapsed, 0.5) / 0.5
	var head_down := bite >= 0.20 and bite < 0.68
	pose(&"peck", int(head_down))
	var lean := Vector2(direction * 2.0 * sin(PI * bite), 1.0 if head_down else -1.0)
	position = (ground + lean * pixel).round()

func pose(action: StringName, index: int) -> void:
	animation = action
	frame = index
	flip_h = direction < 0
