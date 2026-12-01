extends ColorRect

@export_range(0.0, 1.0) var encounter_chance := 0.35
@export_range(1.0, 300.0) var cooldown_seconds := 60.0
@export_range(3.0, 30.0) var round_seconds := 10.0
@export var beetle_texture: Texture2D

const NO_CELL := Vector2i(-1, -1)
const BUG_COUNT := 3
const SITES := [Vector2(85, 45), Vector2(225, 45), Vector2(365, 45),
		Vector2(85, 131), Vector2(225, 131), Vector2(365, 131)]

var grid: RefCounted
var player: Node2D
var pending_cell := NO_CELL
var cooldown := 0.0
var remaining := 0.0
var caught := 0
var showing_result := false
var rng := RandomNumberGenerator.new()
var leaves: Array[TextureRect] = []
var bugs: Array[TextureButton] = []
var sites: Array[Vector2] = []

func configure(farm_grid: RefCounted, actor: Node2D) -> void:
	grid = farm_grid
	player = actor
	grid.crop_sprouted.connect(_roll_encounter)
	grid.tile_updated.connect(_check_pending)
	%Dismiss.pressed.connect(_close)
	for site: Vector2 in SITES:
		var leaves_at_site := TextureRect.new()
		leaves_at_site.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leaves_at_site.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		leaves_at_site.size = Vector2(96, 96)
		leaves_at_site.position = site - leaves_at_site.size / 2
		%Field.add_child(leaves_at_site)
		leaves.append(leaves_at_site)
	for i in range(BUG_COUNT):
		var bug := TextureButton.new()
		bug.texture_normal = beetle_texture
		bug.ignore_texture_size = true
		bug.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
		bug.size = Vector2(46, 40)
		bug.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bug.focus_mode = Control.FOCUS_NONE
		bug.pressed.connect(_catch.bind(bug))
		%Field.add_child(bug)
		bugs.append(bug)

func _roll_encounter(cell: Vector2i) -> void:
	if beetle_texture == null or visible or pending_cell != NO_CELL or cooldown > 0 or encounter_chance <= 0:
		return
	if encounter_chance >= 1 or rng.randf() < encounter_chance:
		pending_cell = cell

func _check_pending(cell: Vector2i) -> void:
	if cell == pending_cell and (grid.planted_crop(cell) == null or grid.can_harvest(cell)):
		pending_cell = NO_CELL

func _process(delta: float) -> void:
	if not visible:
		cooldown = maxf(0.0, cooldown - delta)
		if pending_cell != NO_CELL and not player.interaction_blocked and not player.is_moving and not player.get_node("Tilling").is_working():
			if player.position.distance_to(grid.cell_center(pending_cell)) <= grid.tile_size * 3:
				_open(pending_cell)
		return
	if showing_result:
		remaining -= delta
		if remaining <= 0:
			_close()
		return
	remaining = maxf(remaining - delta, 0)
	if remaining <= 0:
		_finish(false)
		return
	%Clock.text = "%d초" % ceili(remaining)
	_move_bugs(round_seconds - remaining)

func _open(cell: Vector2i) -> void:
	var crop: Resource = grid.planted_crop(cell)
	pending_cell = NO_CELL
	player.pest_game_open = true
	player.refresh_visual()
	caught = 0
	remaining = round_seconds
	showing_result = false
	%Title.text = "%s에 해충이 나타났어요!" % crop.display_name
	%Hint.text = "잎 위를 기어가는 벌레 세 마리를 클릭하세요."
	%Clock.text = "%d초" % ceili(remaining)
	%Count.text = "잡은 벌레  0 / %d" % BUG_COUNT
	%Dismiss.text = "건너뛰기"
	var foliage := AtlasTexture.new()
	foliage.atlas = crop.stages
	var side := foliage.atlas.get_height()
	foliage.region = Rect2(crop.Stage.GROWING * side, 0, side, side)
	for leaf in leaves:
		leaf.texture = foliage
	var available := SITES.duplicate()
	sites.clear()
	for bug in bugs:
		sites.append(available.pop_at(rng.randi_range(0, available.size() - 1)))
		bug.show()
	_move_bugs(0.0)
	show()

func _move_bugs(elapsed: float) -> void:
	for i in range(bugs.size()):
		var phase := elapsed * (1.6 + i * 0.15) + sites[i].x
		var drift := Vector2(16 * sin(phase), 5 * cos(phase * 1.4))
		bugs[i].position = (sites[i] + drift - bugs[i].size / 2).round()
		bugs[i].flip_h = cos(phase) < 0

func _catch(bug: TextureButton) -> void:
	if not visible or showing_result or not bug.visible:
		return
	bug.hide()
	caught += 1
	%Count.text = "잡은 벌레  %d / %d" % [caught, BUG_COUNT]
	if caught == BUG_COUNT:
		_finish(true)

func _finish(won: bool) -> void:
	showing_result = true
	remaining = 1.6
	for bug in bugs:
		bug.hide()
	%Title.text = "해충을 모두 잡았어요!" if won else "남은 벌레가 도망갔어요!"
	%Hint.text = "잠시 후 밭으로 돌아갑니다."
	%Clock.text = ""
	%Dismiss.text = "밭으로"

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("cancel_work"):
			_close()

func _close() -> void:
	if not visible:
		return
	hide()
	showing_result = false
	cooldown = cooldown_seconds
	player.pest_game_open = false
	player.refresh_visual()
