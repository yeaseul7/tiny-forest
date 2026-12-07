extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const SEASON_MUSIC := {
	"spring": preload("res://assets/audio/sunday_morning_in_the_garden.mp3"),
	"summer": preload("res://assets/audio/morning_on_the_porch.mp3"),
	"autumn": preload("res://assets/audio/sunlight_on_the_furrows_autumn.mp3"),
	"winter": preload("res://assets/audio/fireside_carol.mp3"),
}
const DEFAULT_MUSIC := preload("res://assets/audio/sunlight_on_the_furrows.mp3")

@export var settings: Resource = preload("res://config/default_settings.tres")
var calendar := preload("res://game/game_calendar.gd").new()
const Save := preload("res://game/game_save.gd")
var save_path := "user://farm.save"
var legacy_calendar_path := "user://calendar.dat"
var _save := Save.new()
var _save_enabled := false
var _startup_notice := ""
var _first_workbench_goal := false
var grid: RefCounted
var inventory: RefCounted

func _ready() -> void:
	var saved := _load_game() if get_tree().current_scene == self else {}
	if saved.is_empty():
		_new_models()
	_first_workbench_goal = saved.get("first_workbench_goal", saved.is_empty()) == true and not grid.bench_bounds.has_area()
	grid.season_id = calendar.season_id
	$HUD/Calendar.present(calendar)
	calendar.season_changed.connect(_update_season_music)
	_update_season_music(calendar.season_id)
	calendar.season_changed.connect(func(id: String): grid.season_id = id)
	calendar.season_changed.connect($Farm/FarmView.set_season)
	calendar.season_changed.connect(Callable($Farm/Forage, "set_season"))
	calendar.season_changed.connect($HUD/SeedShop.refresh_seed_order)
	$Farm/FarmView.set_season(calendar.season_id)
	$Farm/FarmView.configure(grid)
	$Farm/FieldSparrow.configure(grid)
	$Farm/Sprinklers.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art)
	$Farm/Chests.configure(grid, $Farm/Player, inventory)
	$Farm/FarmView.visibility_changed.connect(func(): $Farm/Chests.set_loaded($Farm/FarmView.visible))
	$Farm/Chests.notice.connect(_show_notice)
	$Farm/Workbench.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art, $HUD/PlacementReason)
	$HUD/Notice/Timer.timeout.connect($HUD/Notice.hide)
	grid.fences_recovered.connect(_show_recovered_fences)
	grid.forage_gathered.connect($Farm/FarmView.show_forage_pickup)
	$Farm/Player/Tilling.wood_collected.connect($Farm/FarmView.show_wood_pickup)
	$Farm/Player.tree_grip_changed.connect($Farm/FarmView.show_tree_grip)
	$Farm/Player/Tilling.axe_struck.connect($Farm/FarmView.show_axe_hit)
	$Farm/Player/Tilling.tillable_changed.connect($Farm/FarmView.show_tillable_cells)
	$Farm/Player/Tilling.rare_harvested.connect($Farm/FarmView.show_rare_harvest)
	$Farm/Player/Tilling.target_changed.connect($Farm/FarmView.show_work_target)
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/FarmView.show_world_focus.unbind(1))
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/ClickFocus.show_target.bind(grid))
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	if not saved.is_empty():
		$Farm/Player.position = saved.position
		$Farm/Player.facing = saved.facing
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$StructurePlacement.bind_inventory(inventory)
	$StructurePlacement.preview_cleared.connect(_clear_placement_feedback)
	$HUD/Storage.configure($Farm/Player, inventory, $Farm/Chests)
	$HUD/Storage.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	$HUD/Inventory.panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.skills_panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Workbench.configure(inventory, $Farm/Player)
	$HUD/Workbench.visibility_changed.connect(_update_farm_hud)
	inventory.progression.level_up.connect(_show_level)

	$HUD/SeedShop.configure(inventory, $Farm/Player)
	$HUD/SeedShop.visibility_changed.connect(_update_farm_hud)
	$HUD/PestGame.configure(grid, $Farm/Player, inventory)
	if saved.has("pest"):
		$HUD/PestGame.restore_snapshot(saved.pest)
	$HUD/PestGame.visibility_changed.connect(_update_farm_hud)
	$HUD/Controls/Popup.visibility_changed.connect(_update_world_feedback)
	$HUD/Controls.save_and_exit_requested.connect(_save_and_exit)
	if _first_workbench_goal:
		$HUD/WorkbenchGoal/Row/Icon.texture = inventory.catalog[grid.BENCH_ITEM].icon
		inventory.changed.connect(_update_workbench_goal)
		inventory.quick_slot_selected.connect(_update_workbench_goal)
		grid.workbench_placed.connect(_finish_workbench_goal, CONNECT_ONE_SHOT)
		_update_workbench_goal()
	var fresh_farm := _save_enabled and saved.is_empty() and not FileAccess.file_exists(legacy_calendar_path)
	var intro: int = saved.get("first_greeting", Greeting.Phase.APPROACH if fresh_farm else Greeting.Phase.DONE)
	if intro >= Greeting.Phase.APPROACH and intro <= Greeting.Phase.NAME:
		$HUD.hide()
		$FirstGreeting.finished.connect(_finish_first_greeting, CONNECT_ONE_SHOT)
		$FirstGreeting.begin($Farm/Player, $Farm/Headman, intro)
		_update_world_feedback()
	_set_starting_zoom()
	get_viewport().size_changed.connect(_follow_player)
	_follow_player()
	if grid.size != grid.home.size:
		$Farm/WorldStream.configure(grid, $Farm/FarmView)
	# 지면 스프라이트의 생성·회수만 관찰한다. 채집 후보와 난수는 기존 모델이 관리한다.
	$Farm/Forage.child_entered_tree.connect($Farm/FarmView.schedule_cover_refresh.unbind(1))
	$Farm/Forage.child_exiting_tree.connect($Farm/FarmView.schedule_cover_refresh.unbind(1))
	$Farm/Forage.configure(grid, $Farm/FarmView, $Farm/WorldStream, $Farm/Player, inventory.catalog, saved.get("forage", {}))
	$Farm/FarmView.refresh_cover_obstacles()
	# 먼 곳에서 재개해도 농장 장식을 읽은 뒤에 첫 청크를 전환한다.
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.position, Vector2.ZERO)
	if not _startup_notice.is_empty():
		_show_notice(_startup_notice)

func _finish_first_greeting() -> void:
	$Farm/Player.greeting_open = false
	$HUD.show()
	_update_farm_hud()
	_save_game()

func _update_season_music(season_id: String) -> void:
	var music: AudioStreamPlayer = $SeasonMusic
	var track: AudioStream = SEASON_MUSIC.get(season_id, DEFAULT_MUSIC)
	if music.stream == track:
		return
	music.stream = track
	if AudioServer.get_driver_name() != "Dummy":
		music.play()

func _new_models() -> void:
	grid = FarmGrid.new(Vector2i(settings.farm_width, settings.farm_height), settings.tile_size, settings.bed_size, settings.inventory_settings, settings.world_seed, settings.world_layout)
	inventory = Inventory.new(settings.inventory_settings)

func _load_game() -> Dictionary:
	_save.path = save_path
	var found := false
	var damaged_primary := false
	var unsupported_primary := false
	for path: String in [save_path, save_path + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		found = true
		var data := _save.read(path)
		if data.has("unsupported_version"):
			if path == save_path:
				unsupported_primary = true
			continue
		if data.is_empty():
			if path == save_path:
				damaged_primary = true
			continue
		if not data.get("played") is float or not is_finite(data.played) or data.played < 0:
			if path == save_path:
				damaged_primary = true
			continue
		if not data.get("farm") is Dictionary or not data.get("inventory") is Dictionary or not data.get("forage") is Dictionary:
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("first_greeting") and (not data.first_greeting is int or data.first_greeting < Greeting.Phase.DONE or data.first_greeting > Greeting.Phase.NAME):
			if path == save_path:
				damaged_primary = true
			continue
		_new_models()
		if not data.get("position") is Vector2 or not data.position.is_finite() or not Rect2(Vector2.ZERO, Vector2(grid.size) * grid.tile_size).has_point(data.position):
			if path == save_path:
				damaged_primary = true
			continue
		if data.get("facing") not in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if path == save_path:
				damaged_primary = true
			continue
		var quick_count := Inventory.saved_quick_slot_count(data.inventory)
		var migrated := quick_count > 0 and Save.migrate_items(data.inventory, data.farm, quick_count, inventory.store.max_stack("twig"))
		if not migrated or not inventory.restore_snapshot(data.inventory) or not grid.restore_snapshot(data.farm, inventory.catalog) or not $Farm/Forage.validate_snapshot(data.forage, inventory.catalog, grid):
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("pest") and (not data.pest is Dictionary or not $HUD/PestGame.validate_snapshot(data.pest, grid)):
			if path == save_path:
				damaged_primary = true
			continue
		if not data.inventory.progression.has("levels"):
			Save.restore_action_evidence(inventory.progression, grid, data.farm, data.forage)
		if not data.farm.has("first_harvest"):
			grid.events.first_harvest = inventory.progression.history.count("harvest") > 0
		if not data.farm.has("strawberry_planted"):
			var history = inventory.progression.history
			grid.events.strawberry_planted = grid.events.strawberry_planted or history.count("plant", "strawberry") > 0 or history.count("harvest", "strawberry") > 0
		var old_boundary: Variant = data.farm.get("boundary")
		if not old_boundary is Dictionary or not old_boundary.has("posts"):
			grid.clear_legacy_post_conflicts(data.position, data.forage.active)
		_save_enabled = not unsupported_primary
		_save.rotate_primary = path == save_path
		calendar.played_seconds = data.played
		if unsupported_primary:
			_startup_notice = tr("현재 저장 형식은 읽기 전용으로 불러왔습니다. 게임을 업데이트한 뒤 다시 저장해 주세요.")
		elif path != save_path:
			_startup_notice = tr("기본 저장을 읽지 못해 백업에서 농장을 복원했습니다.")
		return data
	if found:
		_save_enabled = false
		_startup_notice = tr("저장 파일을 복원하지 못했습니다. 원본을 보존하고 새 농장을 열었습니다.")
	else:
		if FileAccess.file_exists(legacy_calendar_path) and not calendar.import_legacy(legacy_calendar_path):
			_startup_notice = tr("이전 달력 기록을 읽지 못해 새 달력으로 시작합니다.")
		_save_enabled = true
	return {}

func _save_game() -> bool:
	if not _save_enabled or not is_node_ready():
		return false
	var data := {"played": calendar.played_seconds, "position": $Farm/Player.position,
		"facing": $Farm/Player.facing, "inventory": inventory.snapshot(),
		"farm": grid.snapshot(), "forage": $Farm/Forage.snapshot(), "pest": $HUD/PestGame.snapshot()}
	if _first_workbench_goal:
		data["first_workbench_goal"] = true
	if $FirstGreeting.phase != Greeting.Phase.DONE:
		data["first_greeting"] = $FirstGreeting.phase
	var saved := _save.write(data)
	if not saved:
		push_warning(tr("농장을 저장하지 못했습니다. 다음 저장 시 다시 시도합니다."))
	return saved

func _save_and_exit() -> void:
	if _save_game():
		get_tree().quit()
	else:
		var message := tr("저장하지 못했습니다. 저장 공간을 확인하고 다시 시도해 주세요.")
		if not _save_enabled:
			message = tr("저장 원본을 보호 중이라 덮어쓸 수 없습니다. 게임을 업데이트하거나 저장 파일을 확인해 주세요.")
		$HUD/Controls.show_save_status(message)

func _exit_tree() -> void:
	_save_game()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		_save_game()

func _show_recovered_fences(stored: int, dropped: int) -> void:
	if dropped == 0:
		_show_notice(tr("울타리 %d개를 가방에 담았어요.") % stored)
	elif stored == 0:
		_show_notice(tr("가방이 가득 차 울타리 %d개가 밭에 떨어졌어요.") % dropped)
	else:
		_show_notice(tr("울타리 %d개 회수 · %d개는 밭에 떨어졌어요.") % [stored, dropped])

func _show_notice(text: String) -> void:
	if not _world_feedback_visible():
		return
	$HUD/Notice.text = text
	$HUD/Notice.show()
	$HUD/Notice/Timer.start()

func _update_farm_hud() -> void:
	var world_visible: bool = not ($HUD/Storage.visible or $HUD/SeedShop.visible or $HUD/PestGame.visible or $HUD/Workbench.visible)
	$HUD/Inventory.visible = world_visible
	$HUD/Controls.visible = world_visible and not ($HUD/Inventory.panel.visible or $HUD/Inventory.skills_panel.visible)
	_update_world_feedback()

func _world_feedback_visible() -> bool:
	return $HUD.visible and $HUD/Controls.visible and not $HUD/Controls/Popup.visible

func _finish_workbench_goal() -> void:
	_first_workbench_goal = false
	inventory.changed.disconnect(_update_workbench_goal)
	inventory.quick_slot_selected.disconnect(_update_workbench_goal)
	_update_workbench_goal()

func _update_workbench_goal() -> void:
	var card: PanelContainer = $HUD/WorkbenchGoal
	card.visible = _first_workbench_goal and _world_feedback_visible() and inventory.quantity(grid.BENCH_ITEM) > 0
	if card.visible:
		var slot: int = inventory.quick_index(grid.BENCH_ITEM)
		if slot < 0:
			%WorkbenchStep.text = tr("가방에서 제작대를 퀵슬롯에 등록하세요.")
		elif inventory.selected_slot != slot or $StructurePlacement.selection_cancelled():
			%WorkbenchStep.text = tr("%d번 슬롯에서 제작대를 선택하세요.") % (slot + 1)
		else:
			%WorkbenchStep.text = tr("밭 밖의 빈 잔디 두 칸 옆에 서세요.")
		card.reset_size()
	$HUD/WorkStatus.position.y = card.position.y + card.size.y + 4 if card.visible else 20.0

func _clear_placement_feedback() -> void:
	$HUD/Inventory/%PlacementPanel.hide()
	$Farm/FarmView.show_fence_preview($Farm/FarmView.NO_FENCE, false)
	_update_workbench_goal()

func _update_world_feedback() -> void:
	var in_field := _world_feedback_visible()
	$StructurePlacement.set_field_visible(in_field)
	_update_workbench_goal()
	$HUD/Calendar.visible = in_field
	$HUD/Position.visible = in_field
	$HUD/WorkStatus.visible = in_field
	$HUD/Inventory/%SkillsButton.visible = in_field
	if not in_field:
		$HUD/Notice/Timer.stop()
		$HUD/Notice.hide()
		$HUD/LevelChime.stop()

func _unhandled_input(event: InputEvent) -> void:
	var player = $Farm/Player
	if not _world_feedback_visible() or player.interaction_blocked or player.is_moving or event.is_echo():
		return
	var work = player.get_node("Tilling")
	if work.is_working():
		return
	var clicked: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if not clicked and not event.is_action_pressed("use_tool"):
		if event is InputEventMouseMotion:
			work.update_target()
		return
	work.update_target()
	match work.field_action:
		&"pest":
			if event.is_action_pressed("use_tool"):
				$HUD/PestGame.start_pending(work.selected_cell)
		&"place": player.placement.confirm()
		&"storage": $Farm/Chests.interact(work.selected_cell)
		&"bench": $HUD/Workbench.open()
		&"shop": $HUD/SeedShop._enter()
		&"work": work.try_start(clicked)
	get_viewport().set_input_as_handled()

func _set_starting_zoom() -> void:
	var tile: float = grid.tile_size
	# 시작 밭과 주변 잔디가 들어오던 구도를 설치한 울타리 수와 관계없이 유지한다.
	var farm_frame := (Vector2(grid.bed_rect.size) + Vector2(2.5, 3.45)) * tile

	var available := (get_viewport_rect().size - Vector2(32, 114)).max(Vector2.ONE)
	var fit := available / farm_frame
	$Farm/Camera2D.zoom = Vector2.ONE * minf(4.0, minf(fit.x, fit.y))

func _follow_player() -> void:
	var camera: Camera2D = $Farm/Camera2D
	# 걸음이나 작업 프레임에 따라 흔들리지 않도록 발에서 반 칸 위의 몸통을 따라간다.
	var center: Vector2 = $Farm/Player.position + Vector2.UP * grid.tile_size * 0.5
	if $FirstGreeting.visible:
		center = $Farm/Player.position + Vector2(-0.6, -0.125) * grid.tile_size
	elif $StructurePlacement.active():
		var viewport := get_viewport_rect()
		var field: Rect2 = $HUD/Inventory/FieldHUD.get_global_rect()
		if field.has_area() and (field.size.x < viewport.size.x - 1 or field.size.y < viewport.size.y - 1):
			# 정수 배율로 잘린 창에서는 실제 퀵슬롯 위의 필드 안에 미리보기를 둔다.
			var bar_top: float = $HUD/Inventory/%QuickSlotFrame.global_position.y
			var focus := Vector2(field.get_center().x, (field.position.y + bar_top) / 2)
			center += (viewport.get_center() - focus) / camera.zoom
	if grid.size != grid.home.size:
		var half_view := get_viewport_rect().size / (2.0 * camera.zoom)
		var world_size: Vector2 = Vector2(grid.size) * grid.tile_size
		var margin := half_view.min(world_size * 0.5)
		center = center.clamp(margin, world_size - margin)
	if camera.position != center:
		camera.position = center
		camera.force_update_scroll()
		$Farm/FarmView.queue_redraw()

func _process(delta: float) -> void:
	var previous_day := calendar.elapsed_days
	var previous_checkpoint := floori(calendar.played_seconds / Save.INTERVAL)
	calendar.advance(delta)
	if calendar.elapsed_days != previous_day:
		$HUD/Calendar.present(calendar)
	grid.advance_growth(delta)
	$Farm/FieldSparrow.advance(grid, $Farm/Player.position, delta, $Farm/Player.interaction_blocked or not _world_feedback_visible())
	grid.advance_tree_cooldowns(delta)
	_follow_player()
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.displayed_foot, $Farm/Player.input_direction())
		$Farm/WorldStream.advance_regrowth(delta, $Farm/Player.occupied_cell())
	var work = $Farm/Player/Tilling
	work.update_target()
	var cell: Vector2i = work.selected_cell
	$HUD/Position.text = ""
	if grid.is_farmland(cell):
		var soil_state := tr("미경작 · 마른 흙") if grid.can_till(cell) else (tr("경작 · 젖은 흙") if grid.is_watered(cell) else tr("경작 · 마른 흙"))
		$HUD/Position.text = tr("대상 (%d, %d) · %s") % [cell.x, cell.y, soil_state]
		if grid.is_fertilized(cell):
			$HUD/Position.text += tr(" · 비료 완료")
		var crop: Resource = grid.planted_crop(cell)
		if crop != null:
			var status: String = tr(crop.STAGE_NAMES[grid.growth_stage(cell)]) if grid.is_watered(cell) else tr("물 필요")
			if grid.harvest_count(cell) > 0 and grid.is_watered(cell) and not grid.can_harvest(cell):
				status = tr("재성장 중")
			if grid.events.blocks_growth(cell):
				status = tr("성장 멈춤")
			$HUD/Position.text += "\n%s · %s" % [tr(crop.rare_display_name) if grid.is_rare(cell) else tr(crop.display_name), status]
	var player = $Farm/Player
	var prompt := ""
	match work.field_action:
		&"storage":
			prompt = tr("클릭 / Space · 나무 상자 열기") if grid.chests.has(cell) else tr("클릭 / Space · 나뭇가지 100개 풀기")
		&"bench": prompt = tr("클릭 / Space · 제작대 열기")
		&"shop": prompt = tr("클릭 / Space · 농장 상점 열기")
		&"pest": prompt = tr("Space · 해충 잡기")
		&"work": prompt = work.action_hint()
	var placement: Node = player.placement
	var guiding: bool = placement.active() and not player.interaction_blocked and work.field_action not in [&"storage", &"pest"]
	$HUD/Inventory/%PlacementPanel.present(inventory.selected_item() if guiding else null)
	$HUD/Position.visible = _world_feedback_visible() and not guiding
	var fence_cell: Vector2i = work.NO_CELL
	if guiding and inventory.selected_id() == grid.FENCE_ITEM and placement.can_preview():
		var target: Vector2i = work.work_cell if work.is_working() else player.placement.target_cell()
		fence_cell = target
	$Farm/FarmView.show_fence_preview(fence_cell, fence_cell != work.NO_CELL and grid.fence_placement_error(player.occupied_cell(), fence_cell).is_empty())
	$HUD/WorkStatus.text = prompt
	# 시작 직후에는 맨손 경작 안내와 첫 목표가 동시에 서로 다른 입력을 권하지 않게 한다.
	$HUD/WorkStatus.visible = _world_feedback_visible() and not ($HUD/WorkbenchGoal.visible and inventory.selected_id().is_empty() and work.field_action == &"work" and grid.can_till(cell))
	if previous_checkpoint != floori(calendar.played_seconds / Save.INTERVAL):
		_save_game()

func _show_level(_id: String, _level: int) -> void:
	if _world_feedback_visible():
		$HUD/LevelChime.play()
