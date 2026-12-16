extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")
const ResidentVisit := preload("res://features/greeting/resident_visit.gd")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const CoupleDialogue := preload("res://features/greeting/couple_dialogue.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const SEASON_MUSIC := {
	"spring": preload("res://assets/audio/sunlit_furrows.mp3"),
	"summer": preload("res://assets/audio/morning_on_the_porch.mp3"),
	"autumn": preload("res://assets/audio/sunlight_on_the_furrows_autumn.mp3"),
	"winter": preload("res://assets/audio/fireside_carol.mp3"),
}
const DEFAULT_MUSIC := preload("res://assets/audio/sunlight_on_the_furrows.mp3")
const WEATHER_FORECAST := preload("res://config/weather/forecast.tres")

@export var settings: Resource = preload("res://config/default_settings.tres")
var calendar := preload("res://game/game_calendar.gd").new()
const Save := preload("res://game/game_save.gd")
var save_path := "user://farm.save"
var legacy_calendar_path := "user://calendar.dat"
var _save := Save.new()
var _save_enabled := false
var _startup_notice := ""
@onready var village_feast = $Farm/VillageFeast
@onready var editor = $HUD/Inventory/%StructureEditor
@onready var active_request = $HUD/Inventory/%ActiveRequest
@onready var request_panels := [active_request, $FirstGreeting/RoomRequestCorner/ActiveRequest, $HUD/ShopRoom/RequestCorner/ActiveRequest]
var grid: RefCounted
var inventory: RefCounted
var weather: Resource
var _couple_dialogue := CoupleDialogue.new()
var _couple_chat_open := false
var _resident_ambient_wait := 2.5
var _resident_last_lines := {}
var _resident_lines: Array = []
var _resident_bubble: Control
var _couple_ambient_story: Array = []
var _couple_ambient_line := -1
var _couple_ambient_wait := 6.0
var _couple_ambient_indoors := false
var _couple_ambient_blocked := false
var _pre_feast_headman_visible := false
var _pre_feast_headman_walking := false

func _enter_tree() -> void:
	preload("res://features/ui/locale_fonts.gd").apply(TranslationServer.get_locale())

func _ready() -> void:
	var saved := _load_game() if get_tree().current_scene == self else {}
	_couple_dialogue.met = saved.get("couple_met") == true
	if saved.is_empty():
		_new_models()
	grid.season_id = calendar.season_id
	inventory.season_id = calendar.season_id
	$HUD/Calendar.present(calendar)
	calendar.season_changed.connect(_update_season_music)
	_update_season_music(calendar.season_id)
	calendar.season_changed.connect(func(id: String): grid.season_id = id)
	calendar.season_changed.connect(func(id: String): inventory.season_id = id)
	calendar.season_changed.connect($Farm/FarmView.set_season)
	calendar.season_changed.connect(Callable($Farm/Forage, "set_season"))
	calendar.season_changed.connect($HUD/SeedShop.refresh_seed_order)
	$Farm/FarmView.set_season(calendar.season_id)
	$Farm/PlacementGround/Grid.tile_size = grid.tile_size
	var placement_ground: Node2D = $Farm/PlacementGround
	$Farm/FarmView.configure(grid, placement_ground)
	$Farm/Weather.bind(grid)
	_update_weather(not saved.get("farm", {}).has("couple_porch_time"))
	$Farm/Sprinklers.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art, placement_ground)
	$Farm/Chests.configure(grid, $Farm/Player, inventory, placement_ground)
	$Farm/FieldSparrow.configure(grid)
	$Farm/FarmView.visibility_changed.connect(func(): $Farm/Chests.set_loaded($Farm/FarmView.visible))
	$Farm/Chests.notice.connect(_show_notice)
	$Farm/Workbench.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art, $HUD/PlacementReason, placement_ground)
	$HUD/Notice/Timer.timeout.connect($HUD/Notice.hide)
	grid.fences_recovered.connect(_show_recovered_fences)
	$Farm/Player.weed_grip_changed.connect($Farm/FarmView.pose_weed)
	$Farm/Player/Tilling.weed_collected.connect($Farm/FarmView.show_weed_pickup)
	grid.forage_gathered.connect($Farm/FarmView.show_forage_pickup)
	var play_pickup: Callable = $GatherPickup.play.bind(0.0)
	$Farm/Player/Tilling.weed_collected.connect(play_pickup.unbind(2))
	$Farm/Player/Tilling.harvest_collected.connect(func(_tool_id: String, produce_id: String):
		if not inventory.catalog[produce_id].is_rare_produce:
			play_pickup.call()
	)
	grid.forage_gathered.connect(play_pickup.unbind(2))
	$Farm/Chests.bundle_unpacked.connect(play_pickup)
	$Farm/Player/Tilling.seed_planted.connect($PlantingSound.play.bind(0.0))
	$Farm/Player/Tilling.wood_collected.connect($Farm/FarmView.show_wood_pickup)
	$Farm/Player.tree_grip_changed.connect($Farm/FarmView.show_tree_grip)
	$Farm/Player/Tilling.axe_struck.connect($Farm/FarmView.show_axe_hit)
	$Farm/Player/Tilling.chop_blocked.connect($Farm/FarmView.show_blocked_tree_hint)
	$Farm/Player/Tilling.chop_blocked.connect($ChopBlockedSound.play.bind(0.0).unbind(1))
	$Farm/Player/Tilling.tillable_changed.connect($Farm/FarmView.show_tillable_cells)
	$Farm/Player/Tilling.rare_harvested.connect($Farm/FarmView.show_rare_harvest)
	$Farm/Player/Tilling.harvest_collected.connect($FirstGreeting.shop_order.record_harvest.bind(inventory.progression.history))
	$Farm/Player/Tilling.preview_changed.connect($Farm/FarmView.show_work_target)
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/FarmView.show_world_focus)
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/ClickFocus.show_target.bind(grid))
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	if not saved.is_empty():
		$Farm/Player.position = saved.position
		$Farm/Player.facing = saved.facing
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$StructurePlacement.bind_inventory(inventory)
	var resident_feet: Dictionary = saved.npc_positions if saved.get("npc_positions") is Dictionary else {}
	var journeys: Dictionary = saved.resident_visits if saved.get("resident_visits") is Dictionary else {}
	if $Farm/FarmView.shopkeeper != null:
		$Farm/FarmView.shopkeeper.hide()
	$StructurePlacement.preview_cleared.connect(_clear_placement_feedback)
	$HUD/Storage.configure($Farm/Player, inventory, $Farm/Chests)
	$HUD/Storage.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	editor.configure($Farm/Player)
	editor.mode_changed.connect(_update_world_feedback)
	editor.committed.connect(_save_game)
	editor.committed.connect($Farm/FarmView.schedule_cover_refresh.bind(true))
	$HUD/Inventory/%EditButton.pressed.connect(_toggle_editor)
	$HUD/Inventory/FieldHUD.item_rect_changed.connect(_refresh_work_hint)
	active_request.visibility_changed.connect(_refresh_work_hint)
	_refresh_work_hint()
	$HUD/Inventory.panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.skills_panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Workbench.configure(inventory, $Farm/Player)
	$HUD/Workbench.visibility_changed.connect(_update_farm_hud)
	inventory.progression.level_up.connect(_show_level)

	$HUD/SeedShop.configure(inventory, $Farm/Player, $FirstGreeting.shop_order)
	$HUD/SeedShop.first_order_accepted.connect(_on_first_order_accepted)
	$HUD/SeedShop.first_order_declined.connect(_save_game)
	$FirstGreeting.shop_order.wood_request_changed.connect(_on_wood_request_changed)
	$HUD/SeedShop.order_filled.connect(_on_shop_order_filled)
	$HUD/CabinRoom.exit_requested.connect(_exit_cabin.bind($HUD/CabinRoom))
	$HUD/CabinRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/CoupleRoom.exit_requested.connect(_exit_cabin.bind($HUD/CoupleRoom))
	$HUD/CoupleRoom.talk_requested.connect(_open_couple_conversation)
	$HUD/CoupleRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/WoodyRoom.exit_requested.connect(_exit_cabin.bind($HUD/WoodyRoom))
	$HUD/WoodyRoom.talk_requested.connect(_open_woody_conversation)
	$HUD/WoodyRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/ShopRoom.talk_requested.connect(_talk_at_shop_counter)
	$HUD/ShopRoom.exit_requested.connect(_exit_shop)
	$HUD/ShopRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/SeedShop.conversation_closed.connect(_resume_shop_visit)
	$HUD/SeedShop.visibility_changed.connect(_update_shop_marker)
	$HUD/ShopRoom.visibility_changed.connect(_update_shop_marker)
	$FirstGreeting.shop_page_changed.connect(_update_shop_marker)
	$HUD/SeedShop.visibility_changed.connect(_update_farm_hud)
	$FirstGreeting.shop_order.hoe_lesson_changed.connect(_update_headman_marker)
	$HUD/Controls/Popup.visibility_changed.connect(_update_world_feedback)
	$HUD/Controls.save_and_exit_requested.connect(_save_and_exit)
	var fresh_farm := _save_enabled and saved.is_empty() and not FileAccess.file_exists(legacy_calendar_path)
	var intro: int = saved.get("first_greeting", Greeting.Phase.APPROACH if fresh_farm else Greeting.Phase.DONE)
	$FirstGreeting.player_name = saved.get("player_name", "")
	$FirstGreeting.has_house = grid.headman_lot.has_area()
	$FirstGreeting.has_woody = grid.woody_lot.has_area()
	$FirstGreeting.farm_grid = grid
	$FirstGreeting.woody = saved.get("woody_lesson", Greeting.Woody.NONE)
	$FirstGreeting.woody_repair_remarked = saved.get("woody_repair_remarked", false)
	$FirstGreeting.woody_changed.connect(_save_game)
	$FirstGreeting.woody_visit_finished.connect(_close_woody_conversation)
	$FirstGreeting.feast = saved.get("feast_request", Greeting.Feast.NOT_OFFERED)
	$FirstGreeting.feast_held = saved.get("feast_held", false)
	$HUD/SeedShop.feast_held = $FirstGreeting.feast_held
	$FirstGreeting.kimjang = saved.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
	if saved.has("shop_order_season"):
		$FirstGreeting.shop_order.season = saved.shop_order_season
		$FirstGreeting.shop_intro = saved.shop_intro
		$FirstGreeting.shop_order.accepted = $FirstGreeting.shop_intro == Greeting.ShopIntro.DONE
		$FirstGreeting.shop_order.declined = not $FirstGreeting.shop_order.accepted and saved.get("shop_order_declined") == true
	$FirstGreeting.shop_order.hoe_harvests = saved.get("shop_hoe_harvests", -1)
	# 이전 저장의 '상점 주인에게 사용감 전하기' 완료는 이장님께 전달한 것으로 읽는다.
	$FirstGreeting.shop_order.hoe_delivered = saved.get("shop_hoe_followup_seen", false)
	# 품질별 수량을 따로 저장하던 농장은 가방의 직접 수확분만 새 출처 기록으로 옮긴다.
	if $FirstGreeting.shop_order.hoe_lesson_open():
		for id: String in saved.get("shop_hoe_produce", {}):
			var count := mini(saved.shop_hoe_produce[id], inventory.harvested_quantity(id))
			if count > 0:
				inventory.progression.history.record("rooted", id, "", count)
	$FirstGreeting.shop_order.wood = saved.get("shop_wood_request", Greeting.ShopOrder.Wood.NONE)
	if $FirstGreeting.shop_order.wood == Greeting.ShopOrder.Wood.ACCEPTED:
		# 예전 상점 납품은 진행과 지급 여부를 유지한 채 우디에게 넘긴다.
		$FirstGreeting.shop_order.wood = Greeting.ShopOrder.Wood.REPAIRED if $FirstGreeting.shop_order.wood_delivered(inventory) else Greeting.ShopOrder.Wood.WOODY
	$FirstGreeting.shop_order.hoe_lesson_changed.connect(_on_hoe_lesson_changed)
	$FirstGreeting.shop_page_changed.connect(_save_game)
	$FirstGreeting.lesson = saved.get("fertilizer_lesson", Greeting.Lesson.NONE)
	if $FirstGreeting.feast == Greeting.Feast.DELIVERED and $FirstGreeting.lesson != Greeting.Lesson.COMPLETE:
		$FirstGreeting.lesson = Greeting.Lesson.ASSIGNED
	if saved.has("headman_remarks"):
		$FirstGreeting.headman_remarks.assign(saved.headman_remarks)
	elif not saved.is_empty():
		# 성과 반응이 생기기 전의 저장은 이미 이룬 성과를 이야기한 것으로 보고 평소 대화부터 시작한다.
		$FirstGreeting.headman_remarks = $FirstGreeting.achieved_remarks(inventory)
	$FirstGreeting.feast_changed.connect(_settle_request_rewards.bind(false))
	$FirstGreeting.feast_changed.connect(_save_game)
	$FirstGreeting.kimjang_changed.connect(_settle_request_rewards.bind(false))
	$FirstGreeting.kimjang_changed.connect(_save_game)
	$FirstGreeting.recipe_revealed.connect(_on_recipe_revealed)
	$FirstGreeting.visit_finished.connect(_close_headman_conversation)
	$FirstGreeting/Interior.talk_requested.connect(_open_headman_conversation.bind(true))
	$FirstGreeting/Interior.exit_requested.connect(_exit_headman_house)
	$HouseEntry.finished.connect($FirstGreeting.finish_house_transition)
	var visitor: ResidentVisit = $Farm/Headman/Visit
	var meeting := Greeting.headman_foot(grid)
	var door: Vector2 = grid.headman_door if grid.headman_lot.has_area() else meeting + Vector2.LEFT * grid.tile_size * 3
	$Farm/Headman.threshold_travel = 6.0 * grid.headman_house_scale
	visitor.configure($Farm/Headman, $StructurePlacement/Residents, door, meeting, grid.village_paths.headman)
	$Farm/Headman.scale = Vector2.ONE * grid.tile_size / 32.0
	visitor.arrived.connect($FirstGreeting.visitor_arrived)
	visitor.arrived.connect(func(_place): _update_headman_marker())
	visitor.door_changed.connect($Farm/FarmView.set_headman_door_open)
	var journey: Dictionary = journeys.Headman if journeys.get("Headman") is Dictionary else {}
	if intro >= Greeting.Phase.APPROACH and intro <= Greeting.Phase.SEED_GIFT:
		$FirstGreeting.name_field.text = saved.get("name_draft", "")
		$FirstGreeting.name_confirmed.connect(_save_game, CONNECT_ONE_SHOT)
		$HUD.hide()
		$FirstGreeting.finished.connect(_finish_first_greeting, CONNECT_ONE_SHOT)
		$FirstGreeting.begin($Farm/Player, $Farm/Headman, intro, journey)
		_update_world_feedback()
	elif get_tree().current_scene == self:
		if $FirstGreeting.feast == Greeting.Feast.NOT_OFFERED or not grid.headman_lot.has_area():
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
		elif _headman_waiting_in_yard():
			_wait_in_headman_yard()
		elif journey.get("place") == ResidentVisit.Place.TO_HOME:
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
			visitor.mission_given(ResidentVisit.Report.AT_HOME)
			visitor.restore_journey(journey)
		else:
			visitor.wait_at_home()
	village_feast.configure(grid, inventory, $Farm/Player, $FirstGreeting, $HouseEntry)
	village_feast.presentation_changed.connect(_present_village_feast)
	village_feast.completed.connect(_finish_village_feast)
	$FirstGreeting.festival_announced_now.connect(village_feast.announced)
	for panel in request_panels:
		panel.configure($FirstGreeting, inventory, grid)
		panel.fold_requested.connect(_set_requests_folded)
	inventory.changed.connect(_settle_request_rewards)
	grid.workbench_placed.connect(_update_headman_marker)
	inventory.changed.connect(_update_headman_marker)
	$FirstGreeting.feast_changed.connect(_update_headman_marker)
	$FirstGreeting.kimjang_changed.connect(_update_headman_marker)
	$FirstGreeting.woody_changed.connect(_update_headman_marker)
	inventory.progression.changed.connect(_update_headman_marker)
	$FirstGreeting.visibility_changed.connect(_update_headman_marker)
	$FirstGreeting/Dialogue.visibility_changed.connect(_update_headman_marker)
	_update_headman_marker()
	_set_starting_zoom()
	get_viewport().size_changed.connect(_follow_player)
	_follow_player()
	if grid.size != grid.home.size:
		var reserved := {}
		if not saved.is_empty():
			reserved[grid.cell_at(saved.position)] = true
			for entry in saved.forage.active:
				reserved[Vector2i(entry.cell[0], entry.cell[1])] = true
		$Farm/WorldStream.configure(grid, $Farm/FarmView, reserved)
	$Farm/Forage.configure(grid, $Farm/FarmView, $Farm/WorldStream, $Farm/Player, inventory.catalog, saved.get("forage", {}))
	$Farm/FarmView.refresh_cover_obstacles()
	# 먼 곳에서 재개해도 농장 장식을 읽은 뒤에 첫 청크를 전환한다.
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.position, Vector2.ZERO)
	if not _startup_notice.is_empty():
		_show_notice(_startup_notice)
	_settle_request_rewards()

func _set_requests_folded(folded: bool) -> void:
	for panel in request_panels:
		panel.set_folded(folded)

func _settle_request_rewards(save_payment := true) -> void:
	var amount: int = inventory.credit_request_rewards($FirstGreeting.earned_request_rewards(inventory))
	if amount == 0:
		return
	_show_request_payment(amount)
	if save_payment:
		# 작업을 마친 뒤 지갑과 월드를 함께 저장한다.
		_save_game.call_deferred()

func _on_shop_order_filled(amount_paid: int) -> void:
	if _headman_waiting_in_yard():
		_wait_in_headman_yard()
	_save_game()
	_show_request_payment(amount_paid)

func _on_hoe_lesson_changed() -> void:
	# 이장님께 실제로 건넨 순간에만 사례를 정산한다. 구버전 완료 저장은 소급 지급하지 않는다.
	if $FirstGreeting.shop_order.hoe_delivered:
		var amount: int = inventory.credit_request_rewards({Greeting.HOE_REWARD: Greeting.RequestRewards.PAYOUT[Greeting.RequestRewards.Difficulty.VERY_EASY]} as Dictionary[String, int])
		if amount > 0:
			_show_request_payment(amount)
	_save_game()

func _show_request_payment(amount_paid: int) -> void:
	$RequestPayment/Receipt/Amount.text = tr("의뢰 보상 +%d원") % amount_paid
	$RequestPayment/Receipt.show()
	$RequestPayment/Timer.start()

## 호미 의뢰를 받거나 보고할 동안 이장님은 현관 앞에서 기다린다.
func _headman_waiting_in_yard() -> bool:
	var order = $FirstGreeting.shop_order
	return grid.headman_lot.has_area() and (order.can_offer_hoe_lesson(inventory) or order.hoe_lesson_open())

func _wait_in_headman_yard() -> void:
	var visitor: ResidentVisit = $Farm/Headman/Visit
	var foot: Vector2 = grid.headman_door + Vector2(0.72, 0.6) * grid.tile_size
	visitor.wait_at_field(foot)
	_update_headman_marker()

func _on_first_order_accepted() -> void:
	$FirstGreeting.shop_intro = Greeting.ShopIntro.DONE
	$FirstGreeting.shop_page_changed.emit()

func _on_wood_request_changed() -> void:
	_update_headman_marker()
	_save_game()

func _update_headman_marker() -> void:
	_update_shop_marker()
	var ready: bool = not $FirstGreeting.visible and $FirstGreeting.is_request_ready(inventory)
	var place: int = $Farm/Headman/Visit.place
	$Farm/Headman/RequestMarker.visible = ready and place == ResidentVisit.Place.FARM
	var room = $FirstGreeting/Interior
	room.request_marker.visible = room.visible and not $FirstGreeting/Dialogue.visible and ($FirstGreeting.can_report_request(inventory))
	var woody_news: bool = not $FirstGreeting.visible and $FirstGreeting.woody_has_news(inventory)
	$Farm/FarmView.show_woody_marker(woody_news)
	$HUD/WoodyRoom.request_marker.visible = woody_news

func _update_shop_marker() -> void:
	var room = $HUD/ShopRoom
	var order = $FirstGreeting.shop_order
	var deliver_crop: bool = order.ready_to_deliver(inventory)
	room.request_marker.visible = room.visible and not $HUD/SeedShop.visible and (deliver_crop \
		or $FirstGreeting.can_offer_shop_order(inventory) or order.repair_payment_pending(inventory))

func _on_recipe_revealed() -> void:
	$RequestPayment/Timer.stop()
	$RequestPayment/Receipt.hide()
	$HUD/LevelChime.play()

func _finish_first_greeting() -> void:
	$Farm/Headman/Visit.mission_given(ResidentVisit.Report.AT_FARM)
	_close_headman_conversation()
	_settle_request_rewards(false)
	_save_game()

func _close_headman_conversation() -> void:
	var visitor: ResidentVisit = $Farm/Headman/Visit
	if $FirstGreeting.shop_order.hoe_delivered and visitor.place == ResidentVisit.Place.FARM and grid.headman_lot.has_area() and $Farm/Headman.position.distance_to(grid.headman_door) < grid.tile_size * 2:
		visitor.wait_at_home()
	var waiting_at_home: bool = $FirstGreeting.feast == Greeting.Feast.ACTIVE or $FirstGreeting.kimjang == Greeting.Kimjang.ACTIVE \
		or $FirstGreeting.shop_order.hoe_lesson_open()
	if _headman_waiting_in_yard():
		if visitor.place != ResidentVisit.Place.FARM:
			_wait_in_headman_yard()
	elif waiting_at_home and visitor.place == ResidentVisit.Place.FARM and grid.headman_lot.has_area():
		visitor.mission_given(ResidentVisit.Report.AT_HOME)
		_update_headman_marker()
	$Farm/Player.finish_dialogue()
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

func _new_models(generation := 0) -> void:
	var layout: Resource = settings.world_layout
	match generation:
		1: layout = preload("res://config/legacy_world_layout.tres")
		2: layout = preload("res://config/world_layout_v2.tres")
		3: layout = preload("res://config/world_layout_v3.tres")
		4: layout = preload("res://config/world_layout_v4.tres")
		5: layout = preload("res://config/world_layout_v5.tres")
		6: layout = preload("res://config/world_layout_v6.tres")
		7: layout = preload("res://config/world_layout_v7.tres")
	grid = FarmGrid.new(Vector2i(settings.farm_width, settings.farm_height), settings.tile_size, settings.bed_size, settings.inventory_settings, settings.world_seed, layout)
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
		if data.has("first_greeting") and (not data.first_greeting is int or data.first_greeting < Greeting.Phase.DONE or data.first_greeting > Greeting.Phase.SEED_GIFT):
			if path == save_path:
				damaged_primary = true
			continue
		if not data.get("feast_held", false) is bool:
			if path == save_path:
				damaged_primary = true
			continue
		var feast: Variant = data.get("feast_request", Greeting.Feast.NOT_OFFERED)
		if not feast is int or feast not in Greeting.Feast.values():
			if path == save_path:
				damaged_primary = true
			continue
		var kimjang: Variant = data.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
		if not kimjang is int or kimjang not in Greeting.Kimjang.values() or (kimjang != Greeting.Kimjang.NOT_OFFERED and feast != Greeting.Feast.DELIVERED):
			if path == save_path:
				damaged_primary = true
			continue
		var shop_intro: Variant = data.get("shop_intro", Greeting.ShopIntro.NOT_STARTED)
		if not shop_intro is int or shop_intro not in Greeting.ShopIntro.values():
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("shop_order_season"):
			var season: Variant = data.shop_order_season
			var selected: bool = shop_intro >= Greeting.ShopIntro.OFFER
			if not data.has("shop_intro") or not season is String or (selected and not Greeting.ShopOrder.BY_SEASON.has(season)) or (not selected and season != ""):
				if path == save_path:
					damaged_primary = true
				continue
		if data.has("fertilizer_lesson"):
			var lesson: Variant = data.fertilizer_lesson
			var delivered: bool = feast == Greeting.Feast.DELIVERED
			var started_lesson: bool = lesson is int and lesson > Greeting.Lesson.NONE
			if not lesson is int or lesson not in Greeting.Lesson.values() or started_lesson != delivered:
				if path == save_path:
					damaged_primary = true
				continue
		var hoe_harvests: Variant = data.get("shop_hoe_harvests", -1)
		var followup_seen: Variant = data.get("shop_hoe_followup_seen", false)
		var hoe_produce: Variant = data.get("shop_hoe_produce", {})
		if (not hoe_harvests is int or hoe_harvests < -1 or hoe_harvests > Greeting.ShopOrder.HOE_GOAL
				or not followup_seen is bool or (followup_seen and hoe_harvests < 0)
				or not hoe_produce is Dictionary or hoe_produce.keys().any(func(id: Variant) -> bool: return not id is String)
				or hoe_produce.values().any(func(count: Variant) -> bool: return not count is int or count < 1)):
			if path == save_path:
				damaged_primary = true
			continue
		var wood_request: Variant = data.get("shop_wood_request", Greeting.ShopOrder.Wood.NONE)
		if not wood_request is int or wood_request not in Greeting.ShopOrder.Wood.values():
			if path == save_path:
				damaged_primary = true
			continue
		var woody_lesson: Variant = data.get("woody_lesson", Greeting.Woody.NONE)
		var woody_remarked: Variant = data.get("woody_repair_remarked", false)
		if not woody_lesson is int or woody_lesson not in Greeting.Woody.values() or not woody_remarked is bool:
			if path == save_path:
				damaged_primary = true
			continue
		var remarks: Variant = data.get("headman_remarks", [])
		if not remarks is Array or remarks.any(func(id: Variant) -> bool: return not id is String):
			if path == save_path:
				damaged_primary = true
			continue
		var name_value: Variant = data.get("player_name", "")
		var draft: Variant = data.get("name_draft", "")
		if not name_value is String or not draft is String or (data.get("first_greeting", 0) > Greeting.Phase.NAME and name_value.strip_edges().is_empty()):
			if path == save_path:
				damaged_primary = true
			continue
		var world: Variant = data.farm.get("world")
		_new_models(int(world.generation) if world is Dictionary and world.get("generation") is int else 0)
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
		if not migrated or not inventory.restore_snapshot(data.inventory) or not $Farm/Forage.validate_snapshot(data.forage, inventory.catalog, grid):
			if path == save_path:
				damaged_primary = true
			continue
		var occupied := {}
		if not data.farm.get("headman_door") is Vector2i:
			occupied[grid.cell_at(data.position)] = true
		for entry: Dictionary in data.forage.active:
			occupied[Vector2i(entry.cell[0], entry.cell[1])] = true
		if not data.farm.has("cabin_origin"):
			occupied[grid.cell_at(data.position)] = true
		if not grid.restore_snapshot(data.farm, inventory.catalog, occupied, grid.cell_at(data.position)):
			if path == save_path:
				damaged_primary = true
			continue
		grid = preload("res://game/village_layout_upgrade.gd").apply(grid, settings, data, inventory.catalog)
		if not data.inventory.progression.has("levels"):
			Save.restore_action_evidence(inventory.progression, grid, data.farm, data.forage)
		inventory.restore_stored_harvest(grid.chests)
		var progress = inventory.progression
		if feast == Greeting.Feast.DELIVERED or not data.has("fertilizer_lesson"):
			progress.learn_recipe(Greeting.FERTILIZER_RECIPE)
		if grid.bench_bounds.has_area() and progress.history.count("place", grid.BENCH_ITEM) == 0:
			progress.record_action("place", grid.BENCH_ITEM)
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
	var data := {"played": calendar.played_seconds, "position": $Farm/Player.standing_position,
		"facing": $Farm/Player.standing_facing, "inventory": inventory.snapshot(),
		"farm": grid.snapshot(), "forage": $Farm/Forage.snapshot(),
		"npc_positions": $StructurePlacement/Residents.snapshot()}
	if village_feast.active:
		data.position = village_feast.return_foot
		data.facing = village_feast.return_facing
	if $FirstGreeting.feast_held:
		data["feast_held"] = true
	if _couple_dialogue.met:
		data["couple_met"] = true
	var headman_visit: ResidentVisit = $Farm/Headman/Visit
	if headman_visit.place != ResidentVisit.Place.FARM:
		data["resident_visits"] = {"Headman": headman_visit.snapshot()}
	if $FirstGreeting.feast != Greeting.Feast.NOT_OFFERED:
		data["feast_request"] = $FirstGreeting.feast
	data["shop_intro"] = $FirstGreeting.shop_intro
	data["shop_order_season"] = $FirstGreeting.shop_order.season
	if $FirstGreeting.shop_order.declined:
		data["shop_order_declined"] = true
	if $FirstGreeting.shop_order.hoe_harvests >= 0:
		data["shop_hoe_harvests"] = $FirstGreeting.shop_order.hoe_harvests
		data["shop_hoe_followup_seen"] = $FirstGreeting.shop_order.hoe_delivered
	if $FirstGreeting.shop_order.wood != Greeting.ShopOrder.Wood.NONE:
		data["shop_wood_request"] = $FirstGreeting.shop_order.wood
	data["fertilizer_lesson"] = $FirstGreeting.lesson
	data["headman_remarks"] = $FirstGreeting.headman_remarks.duplicate()
	if $FirstGreeting.kimjang != Greeting.Kimjang.NOT_OFFERED:
		data["kimjang_request"] = $FirstGreeting.kimjang
	if $FirstGreeting.woody != Greeting.Woody.NONE:
		data["woody_lesson"] = $FirstGreeting.woody
	if $FirstGreeting.woody_repair_remarked:
		data["woody_repair_remarked"] = true
	if not $FirstGreeting.player_name.is_empty():
		data["player_name"] = $FirstGreeting.player_name
	if $FirstGreeting.phase == Greeting.Phase.NAME and not $FirstGreeting.name_field.text.is_empty():
		data["name_draft"] = $FirstGreeting.name_field.text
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
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		preload("res://features/ui/locale_fonts.gd").apply(TranslationServer.get_locale())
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
	var world_visible: bool = not ($HUD/CoupleRoom.visible or $HUD/CabinRoom.visible or $HUD/WoodyRoom.visible or $HUD/ShopRoom.visible or $HUD/Storage.visible or $HUD/SeedShop.visible or $HUD/Workbench.visible)
	$HUD/ShopRoom/RequestCorner.visible = not $HUD/SeedShop.visible
	$HUD/Inventory.visible = world_visible
	$HUD/Controls.visible = world_visible and not ($HUD/Inventory.panel.visible or $HUD/Inventory.skills_panel.visible)
	_update_world_feedback()

func _world_feedback_visible() -> bool:
	return $HUD.visible and $HUD/Controls.visible and not $HUD/Controls/Popup.visible

func _refresh_work_hint() -> void:
	var field: Control = $HUD/Inventory/FieldHUD
	var hint: Label = $HUD/WorkStatus
	hint.global_position = (field.global_position + Vector2(8, 8)).round()
	hint.visible = _world_feedback_visible() and not editor.visible and not active_request.is_visible_in_tree()

func _update_placement_overlay() -> void:
	var moving: bool = editor.is_visible_in_tree() and editor.step == editor.Step.MOVE
	var active: bool = _world_feedback_visible() and (moving or $HUD/Inventory/%PlacementPanel.is_visible_in_tree())
	$Farm/PlacementGround/Grid.visible = active
	$HUD/Inventory/%PlacementOverlay.visible = active

func _clear_placement_feedback() -> void:
	$HUD/Inventory/%PlacementPanel.hide()
	_update_placement_overlay()
	$Farm/FarmView.show_fence_preview($Farm/FarmView.NO_FENCE, false)

func _update_world_feedback() -> void:
	var in_field := _world_feedback_visible()
	if not in_field and editor.visible:
		editor.close()
	$HUD/Inventory/FieldHUD/RequestCorner.visible = in_field and not editor.visible
	$HUD/Inventory/%FieldShortcuts.visible = in_field and not editor.visible
	$HUD/Inventory/%QuickSlotFrame.visible = not editor.visible and not ($HUD/Inventory.panel.visible or $HUD/Inventory.skills_panel.visible)
	$StructurePlacement.set_field_visible(in_field)
	$HUD/Calendar.visible = in_field
	$HUD/Position.visible = in_field
	_refresh_work_hint()
	if not in_field:
		$HUD/Notice/Timer.stop()
		$HUD/Notice.hide()
		$HUD/LevelChime.stop()

func _toggle_editor() -> void:
	if not _world_feedback_visible() or $Farm/Player.interaction_blocked:
		return
	if editor.visible:
		editor.close()
	else:
		editor.open()

func _input(event: InputEvent) -> void:
	if event.is_echo() or not is_node_ready() or not _world_feedback_visible():
		return
	if editor.visible and editor.selected_shortcut(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("edit_structures"):
		_toggle_editor()
	elif editor.visible and event.is_action_pressed("cancel_work"):
		editor.cancel_step()
	elif editor.visible and event.is_action_pressed("rotate_placement"):
		editor.rotate()
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if village_feast.active:
		village_feast.interact(event)
		get_viewport().set_input_as_handled()
		return
	var player = $Farm/Player
	if not _world_feedback_visible() or player.menu_or_dialogue_open or event.is_echo():
		return
	if event.is_action_pressed("use_tool") and (player.is_seated or player.can_sit_on_bench()):
		if player.is_seated:
			player.stand_from_bench()
		else:
			player.sit_on_bench()
		get_viewport().set_input_as_handled()
		return
	if player.is_seated:
		return
	var work = player.get_node("Tilling")
	var talk_to: StringName = player.placement.resident_in_talk_range() if event.is_action_pressed("use_tool") else &""
	var talk: bool = not talk_to.is_empty()
	if work.is_working() or (player.is_moving and not talk):
		return
	var clicked: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var confirm_placement: bool = event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and (editor.visible or player.placement.active())
	if not clicked and not confirm_placement and not event.is_action_pressed("use_tool"):
		if event is InputEventMouseMotion:
			work.update_target()
		return
	if editor.visible:
		if confirm_placement and editor.step == editor.Step.SELECTED:
			editor.close()
		else:
			editor.field_use()
		get_viewport().set_input_as_handled()
		return
	if not clicked and not confirm_placement and not talk and work.try_pull_weed():
		get_viewport().set_input_as_handled()
		return
	work.update_target()
	if confirm_placement and work.field_action != &"place":
		return
	match talk_to if talk else work.field_action:
		&"place": player.placement.confirm()
		&"storage": $Farm/Chests.interact(work.selected_cell)
		&"bench": $HUD/Workbench.open()
		&"cabin", &"woody_home", &"couple_home":
			var room = {&"cabin": $HUD/CabinRoom, &"woody_home": $HUD/WoodyRoom, &"couple_home": $HUD/CoupleRoom}[work.field_action]
			player.greeting_open = true
			$HouseEntry.play(room.enter, room.explore)
		&"shop": _enter_shop()
		&"headman": _open_headman_conversation(false)
		&"woody": _open_woody_conversation()
		&"couple": _open_couple_conversation()
		&"headman_home":
			player.greeting_open = true
			$HouseEntry.play(_open_headman_conversation.bind(true))
		&"work": work.try_start(clicked)
	get_viewport().set_input_as_handled()

func _exit_cabin(room: Control) -> void:
	$HouseEntry.play(_return_from_cabin.bind(room), $Farm/Player.finish_dialogue)

func _return_from_cabin(room: Control) -> void:
	# 실내에서는 별도 캐릭터를 움직이므로 바깥 캐릭터는 들어왔던 안전한 문 앞에 있다.
	$Farm/Player.facing = Vector2i.DOWN
	$Farm/Player/Tilling.clear_mouse_target()
	$Farm/Player.refresh_visual()
	room.hide()

func _enter_shop() -> void:
	var player = $Farm/Player
	if player.interaction_blocked or $StructurePlacement.shopkeeper_away or $HouseEntry.mask.visible:
		return
	player.greeting_open = true
	$Farm/FarmView.set_shop_door_open(1.0)
	$HouseEntry.play(_arrive_inside_shop, _finish_entering_shop)

func _arrive_inside_shop() -> void:
	$ShopDoorBell.play()
	$HUD/ShopRoom.enter()

func _finish_entering_shop() -> void:
	$Farm/FarmView.set_shop_door_open(0.0)
	$HUD/ShopRoom.explore()

func _talk_at_shop_counter() -> void:
	_clear_resident_ambient()
	$HUD/ShopRoom.face_host()
	$HUD/SeedShop._enter($FirstGreeting.player_name, grid.season_id, $FirstGreeting.can_offer_shop_order(inventory))

func _resume_shop_visit() -> void:
	if $HUD/ShopRoom.visible:
		$HUD/ShopRoom.explore()

func _exit_shop() -> void:
	$HouseEntry.play(_return_from_shop, _finish_leaving_shop)

func _finish_leaving_shop() -> void:
	$Farm/FarmView.set_shop_door_open(0.0)
	$Farm/Player.finish_dialogue()
	_save_game()

func _return_from_shop() -> void:
	var player = $Farm/Player
	player.position = grid.shop_door + Vector2.DOWN * grid.tile_size * 0.35
	player.facing = Vector2i.DOWN
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	$Farm/FarmView.set_shop_door_open(1.0)
	$ShopDoorBell.play()
	$HUD/ShopRoom.hide()

func _open_headman_conversation(at_home: bool) -> void:
	_clear_resident_ambient()
	$FirstGreeting.update_festival_weather(weather != null and weather.shelters_residents)
	$Farm/Player.greeting_open = true
	$HUD.hide()
	$FirstGreeting.visit($Farm/Headman, inventory, at_home)
	_update_world_feedback()

func _open_woody_conversation() -> void:
	_clear_resident_ambient()
	var player = $Farm/Player
	if $HUD/WoodyRoom.visible:
		$HUD/WoodyRoom.face_host()
	else:
		$Farm/FarmView/Woody.start_talking(player)
		player.greeting_open = true
		var direction: Vector2 = grid.woody_foot - player.position
		player.facing = Vector2i(signf(direction.x), 0) if absf(direction.x) > absf(direction.y) else Vector2i(0, signf(direction.y))
		player.refresh_visual()
		$HUD.hide()
	$FirstGreeting.talk_to_woody(inventory)
	_update_headman_marker()
	_update_world_feedback()

func _close_woody_conversation() -> void:
	var speaker = $HUD/WoodyRoom.host if $HUD/WoodyRoom.visible else $Farm/FarmView/Woody
	speaker.stop_talking()
	_update_woody_location()
	if $HUD/WoodyRoom.visible:
		$HUD/WoodyRoom.explore()
	else:
		$Farm/Player.finish_dialogue()
		$HUD.show()
	_update_farm_hud()
	_update_headman_marker()
	_save_game()

func _exit_headman_house() -> void:
	$HouseEntry.play(_return_to_door)
	await $HouseEntry.finished
	$Farm/Player.finish_dialogue()
	# 이장님이 이미 이야기한 성과를 남겨 다음 방문에 되풀이하지 않는다.
	_save_game()

func _return_to_door() -> void:
	$FirstGreeting.leave_house()
	$Farm/Player.facing = Vector2i.DOWN
	$Farm/Player/Tilling.clear_mouse_target()
	$Farm/Player.refresh_visual()
	$HUD.show()
	_update_farm_hud()

func _open_couple_conversation() -> void:
	var room = $HUD/CoupleRoom
	var indoors: bool = room.visible
	var player = $Farm/Player
	if _couple_chat_open or $FirstGreeting.visible:
		return
	if indoors:
		if not room.host.visible or not room.is_physics_processing():
			return
		room.start_conversation()
	else:
		if not player.placement.can_talk_to_couple():
			return
		player.greeting_open = true
		var toward: Vector2 = grid.couple_home.foot - player.position
		player.facing = Vector2i(signf(toward.x), 0) if absf(toward.x) > absf(toward.y) else Vector2i(0, signf(toward.y))
		player.refresh_visual()
		$Farm/FarmView.set_couple_talking(true)
		$HUD.hide()
	_couple_chat_open = true
	_clear_couple_ambient()
	var story := _couple_dialogue.next_greeting(indoors)
	var speaker: String = story[0]
	var partner := CoupleDialogue.EUNJU if speaker == CoupleDialogue.SEONGHO else CoupleDialogue.SEONGHO
	$FirstGreeting.guest_dialogue(speaker, CoupleDialogue.PORTRAIT, PackedStringArray(story[1]), _close_couple_conversation, partner if not _couple_dialogue.met else "")
	_update_world_feedback()

func _close_couple_conversation() -> void:
	_couple_chat_open = false
	if $HUD/CoupleRoom.visible:
		$HUD/CoupleRoom.finish_conversation()
	else:
		$Farm/FarmView.set_couple_talking(false)
		$Farm/Player.finish_dialogue()
		$HUD.show()
	_update_farm_hud()
	if not _couple_dialogue.met:
		_couple_dialogue.met = true
		_save_game()

func _clear_couple_ambient() -> void:
	$HUD/CoupleAmbient.hide()
	_couple_ambient_story = []
	_couple_ambient_line = -1
	_couple_ambient_wait = 6.0

func _update_couple_ambient(delta: float) -> void:
	var room = $HUD/CoupleRoom
	var player = $Farm/Player
	var home = grid.couple_home
	var indoors: bool = room.visible
	var blocked: bool = not indoors and home.waiting_for_player
	var nearby: bool = room.host.visible and room.couple.is_playing() and room.guest.position.distance_to(room.host.position) <= 105.0 if indoors else (
		_world_feedback_visible() and not player.interaction_blocked and not editor.visible and $Farm/FarmView.visible
		and home.outside() and (blocked or (not home.sheltered and home.facing == &"seated"))
		and player.position.distance_to(home.foot) <= 3.5 * grid.tile_size)
	if not nearby or _couple_chat_open or $FirstGreeting.visible or $HouseEntry.mask.visible:
		_clear_couple_ambient()
		_couple_ambient_blocked = false
		return
	if indoors != _couple_ambient_indoors or blocked != _couple_ambient_blocked:
		_clear_couple_ambient()
		_couple_ambient_indoors = indoors
		_couple_ambient_blocked = blocked
		if blocked:
			_couple_ambient_wait = 0.75
	var bubble: Control = $HUD/CoupleAmbient
	_couple_ambient_wait -= delta
	if _couple_ambient_wait <= 0.0:
		if _couple_ambient_story.is_empty():
			_couple_ambient_story = _couple_dialogue.next_waiting_story(calendar.season_id) if blocked else _couple_dialogue.next_ambient_story(indoors, calendar.season_id)
		_couple_ambient_line += 1
		if _couple_ambient_line >= _couple_ambient_story[1].size():
			_clear_couple_ambient()
			_couple_ambient_wait = INF if blocked else 14.0
			return
		_couple_ambient_wait = _show_ambient_line(bubble, _couple_ambient_story[1][_couple_ambient_line])
	if not bubble.visible:
		return
	var starts_on_left: bool = _couple_ambient_story[0] == CoupleDialogue.SEONGHO
	var on_left := starts_on_left == (_couple_ambient_line % 2 == 0)
	var anchor: Vector2
	if indoors:
		anchor = room.couple.get_global_transform_with_canvas() * Vector2(-12 if on_left else 12, -42)
	else:
		var foot: Vector2 = home.resident_feet()[0 if on_left else 1]
		anchor = $Farm.get_global_transform_with_canvas() * (foot + Vector2.UP * 40 * home.pixel)
	_position_ambient(bubble, anchor)

func _clear_resident_ambient() -> void:
	if _resident_bubble:
		_resident_bubble.hide()
	_resident_bubble = null
	_resident_ambient_wait = 2.5

func _update_resident_ambient(delta: float) -> void:
	var interior = $FirstGreeting/Interior
	var shop = $HUD/ShopRoom
	var room = $HUD/WoodyRoom
	var player = $Farm/Player
	var elder = $Farm/Headman
	if $HouseEntry.mask.visible or $HUD/CoupleAmbient.visible or $HUD/SeedShop.visible:
		_clear_resident_ambient()
		return
	if $FirstGreeting.visible:
		if not $FirstGreeting/Dialogue.visible and _near_room_host(interior):
			_advance_resident_line(delta, &"headman", $FirstGreeting/AmbientBubble, interior.request_marker,
				Greeting.HEADMAN_ROOM_LINES, Greeting.AMBIENT_SEASONS)
			return
	elif shop.visible:
		if _near_room_host(shop):
			_advance_resident_line(delta, &"shop", shop.get_node("AmbientBubble"), shop.request_marker,
				shop.AMBIENT_LINES, shop.AMBIENT_SEASONS)
			return
	elif room.visible:
		if _near_room_host(room):
			var lines := Greeting.WOODY_REST_LINES if weather != null and weather.calms_residents else Greeting.WOODY_ROOM_LINES
			_advance_resident_line(delta, &"woody", $HUD/ResidentAmbient, room.request_marker, lines)
			return
	elif _world_feedback_visible() and not player.interaction_blocked and not editor.visible and $Farm/FarmView.visible:
		var reach: float = 3.5 * grid.tile_size
		if elder.visible and $Farm/Headman/Visit.place == ResidentVisit.Place.FARM and player.position.distance_to(elder.position) <= reach:
			_advance_resident_line(delta, &"headman", $HUD/ResidentAmbient, $Farm/Headman/RequestMarker,
				Greeting.HEADMAN_YARD_LINES, Greeting.AMBIENT_SEASONS)
			return
		if grid.woody_lot.has_area() and not grid.woody_indoors and player.position.distance_to(grid.woody_foot) <= reach:
			_advance_resident_line(delta, &"woody", $HUD/ResidentAmbient, $Farm/FarmView/Woody/RequestMarker, Greeting.WOODY_YARD_LINES)
			return
	_clear_resident_ambient()

func _near_room_host(room) -> bool:
	return room.is_physics_processing() and room.host.is_visible_in_tree() and room.guest.position.distance_to(room.host.position) <= 105.0

func _advance_resident_line(delta: float, speaker: StringName, bubble: Control, marker: Sprite2D, lines: Array, seasons := {}) -> void:
	if bubble != _resident_bubble or lines != _resident_lines:
		_clear_resident_ambient()
		_resident_bubble = bubble
		_resident_lines = lines
	_resident_ambient_wait -= delta
	if _resident_ambient_wait <= 0.0:
		if bubble.visible:
			bubble.hide()
			_resident_ambient_wait = 14.0
			return
		var choices := lines.duplicate()
		if seasons.has(calendar.season_id):
			choices.append(seasons[calendar.season_id])
		choices.erase(_resident_last_lines.get(speaker, ""))
		var line: String = choices.pick_random()
		_resident_last_lines[speaker] = line
		_resident_ambient_wait = _show_ambient_line(bubble, line)
	if bubble.visible:
		var anchor := marker.get_global_transform_with_canvas().origin
		if marker.visible:
			anchor.y -= marker.texture.get_height() * marker.get_global_transform_with_canvas().get_scale().y * 0.5
		_position_ambient(bubble, anchor)

func _show_ambient_line(bubble: Control, text: String) -> float:
	var label: Label = bubble.get_node("Line")
	label.language = DialogueWrap.language()
	label.text = text
	var line := tr(label.text)
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var width := maxf(48.0, DialogueWrap.balanced_width(line, font, font_size, 208.0) + 1.0)
	var lines := DialogueWrap.line_count(line, font, font_size, width)
	var spacing := label.get_theme_constant("line_spacing")
	bubble.size = Vector2(width + 23.0, ceilf(lines * (font.get_height(font_size) + spacing) - spacing) + 16.0)
	bubble.show()
	return clampf(1.6 + line.length() * 0.05, 2.6, 5.0)

func _position_ambient(bubble: Control, anchor: Vector2) -> void:
	var viewport_width := get_viewport_rect().size.x
	var bubble_left := clampf(anchor.x - bubble.size.x * 0.5, 4, maxf(4, viewport_width - bubble.size.x - 4))
	bubble.position = Vector2(bubble_left, maxf(4, anchor.y - bubble.size.y - 8)).round()
	var tail: TextureRect = bubble.get_node("Tail")
	# 화면 가장자리에서 본체만 밀려도 원본 꼬리 끝은 화자 위에 둔다.
	var tail_anchor := roundf(anchor.x - bubble.position.x)
	tail.flip_h = tail_anchor > bubble.size.x - tail.size.x
	var tip := tail.size.x - 3.0 if tail.flip_h else 3.0
	tail.position.x = tail_anchor - tip

func _set_starting_zoom() -> void:
	var tile: float = grid.tile_size
	# 시작 밭과 주변 잔디가 들어오던 구도를 설치한 울타리 수와 관계없이 유지한다.
	var farm_frame := (Vector2(grid.bed_rect.size) + Vector2(2.0, 2.6)) * tile

	var available := (get_viewport_rect().size - Vector2(32, 114)).max(Vector2.ONE)
	var fit := available / farm_frame
	$Farm/Camera2D.zoom = Vector2.ONE * minf(4.0, minf(fit.x, fit.y))

func _follow_player() -> void:
	var camera: Camera2D = $Farm/Camera2D
	# 걸음이나 작업 프레임에 따라 흔들리지 않도록 발에서 반 칸 위의 몸통을 따라간다.
	var center: Vector2 = $Farm/Player.position + Vector2.UP * grid.tile_size * 0.5
	if $FirstGreeting.visible:
		center = $Farm/Player.position + Vector2.LEFT * 0.6 * grid.tile_size
		if $FirstGreeting.talking_to_woody:
			center = $Farm/Player.position.lerp(grid.woody_foot, 0.5) + Vector2.UP * grid.tile_size * 0.5
		center += (get_viewport_rect().get_center() - $FirstGreeting.actors_focus) / camera.zoom
		if $FirstGreeting.phase == Greeting.Phase.APPROACH:
			var actor: Node2D = $Farm/Headman
			var remaining := actor.position.distance_to(Greeting.headman_foot(grid))
			center = center.lerp(actor.position + Vector2.UP * grid.tile_size, smoothstep(0, 3 * grid.tile_size, remaining))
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
		if grid.size == grid.home.size and not grid.farm_meadow.has_area():
			$Farm/FarmView.queue_redraw()

func _present_village_feast() -> void:
	var headman = $Farm/Headman
	var visit = $Farm/Headman/Visit
	if village_feast.active:
		$HUD.hide()
		_update_world_feedback()
		_pre_feast_headman_visible = headman.visible
		_pre_feast_headman_walking = visit.is_physics_processing()
		visit.set_physics_process(false)
		headman.hide()
	else:
		headman.visible = _pre_feast_headman_visible
		visit.set_physics_process(_pre_feast_headman_walking)
		$HUD.show()
		_update_world_feedback()

func _finish_village_feast() -> void:
	$Farm/FarmView.set_residents_sheltered(grid.woody_indoors)
	$Farm/FarmView.show_couple()
	$HUD/SeedShop.feast_held = true
	_couple_dialogue.met = true
	_update_headman_marker()
	_save_game()
	_show_notice(tr(village_feast.SEED_AWARD) % [tr(inventory.catalog[village_feast.next_seed()].display_name), village_feast.SEED_GIFT])

func _process(delta: float) -> void:
	if village_feast.active:
		_clear_resident_ambient()
		_clear_couple_ambient()
		$Farm/FarmView.set_residents_sheltered(grid.woody_indoors or not grid.feast_feet.is_empty())
		$Farm/FarmView.show_couple()
		_follow_player()
		return
	var work_in_progress: bool = $Farm/Player/Tilling.is_working()
	if _world_feedback_visible() and not editor.visible and not work_in_progress \
			and village_feast.try_start(weather):
		return
	var previous_day := calendar.elapsed_days
	var previous_checkpoint := floori(calendar.played_seconds / Save.INTERVAL)
	calendar.advance(delta)
	if calendar.elapsed_days != previous_day:
		$NewDayJingle.play()
		$HUD/Calendar.present(calendar)
		_update_weather()
	if not _couple_chat_open:
		var today := fposmod(calendar.played_seconds, calendar.DAY_SECONDS)
		var visit_square: bool = grid.couple_home.wants_village_bench(calendar.elapsed_days, today, weather != null and weather.id == &"clear")
		grid.couple_home.advance(delta, Vector2.INF if $HUD/CoupleRoom.visible else $Farm/Player.position, grid, visit_square)
	$HUD/CoupleRoom.set_couple_present(grid.couple_home.indoors, weather != null and weather.calms_residents)
	$Farm/FarmView.show_couple()
	grid.advance_growth(delta)
	$Farm/FieldSparrow.advance(grid, $Farm/Player.position, delta, $Farm/Player.interaction_blocked or not _world_feedback_visible())
	grid.advance_tree_cooldowns(delta)
	_follow_player()
	_update_couple_ambient(delta)
	_update_resident_ambient(delta)
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.displayed_foot, $Farm/Player.input_direction())
		$Farm/WorldStream.advance_regrowth(delta, grid.cell_at($Farm/Player.standing_position))
	var work = $Farm/Player/Tilling
	work.update_target()
	var cell: Vector2i = work.selected_cell
	$HUD/Position.text = ""
	if grid.is_farmland(cell):
		var soil_state := tr("미경작 · 마른 흙") if grid.can_till(cell) else (tr("경작 · 젖은 흙") if grid.is_watered(cell) else tr("경작 · 마른 흙"))
		$HUD/Position.text = soil_state
		if grid.is_fertilized(cell):
			$HUD/Position.text += tr(" · 비료 완료")
		var crop: Resource = grid.planted_crop(cell)
		if crop != null:
			var status: String = tr(crop.STAGE_NAMES[grid.growth_stage(cell)]) if grid.is_watered(cell) else tr("물 필요")
			if grid.harvest_count(cell) > 0 and grid.is_watered(cell) and not grid.can_harvest(cell):
				status = tr("재성장 중")
			$HUD/Position.text += "\n%s · %s" % [tr(crop.rare_display_name) if grid.is_rare(cell) else tr(crop.display_name), status]
	var player = $Farm/Player
	var placement: Node = player.placement
	var prompt := ""
	var nearby: StringName = placement.resident_in_talk_range()
	match nearby if not nearby.is_empty() else work.field_action:
		&"storage":
			prompt = tr("클릭 / Space · 나무 상자 열기") if grid.chests.has(cell) else tr("클릭 / Space · 나뭇가지 100개 풀기")
		&"bench": prompt = tr("클릭 / Space · 제작대 열기")
		&"cabin": prompt = tr("클릭 / Space · 텐트 들어가기")
		&"couple_home": prompt = tr("클릭 / Space · 부부의 집 들어가기")
		&"woody_home": prompt = tr("클릭 / Space · 우디의 목공소 들어가기")
		&"shop": prompt = tr("클릭 / Space · 농장 상점 들어가기")
		&"headman_home": prompt = tr("클릭 / Space · 이장님 댁 들어가기")
		&"headman":
			var aimed: bool = work.field_action == &"headman"
			if $FirstGreeting.feast == Greeting.Feast.ACTIVE and $FirstGreeting.is_request_ready(inventory):
				prompt = (tr("클릭 / Space · 시금치 %d포기 건네기") if aimed else tr("Space · 시금치 %d포기 건네기")) % Greeting.feast_quantity
			else:
				prompt = tr("클릭 / Space · 이장님과 대화") if aimed else tr("Space · 이장님과 대화")
		&"woody":
			prompt = tr("클릭 / Space · 우디와 대화") if work.field_action == &"woody" else tr("Space · 우디와 대화")
		&"couple":
			prompt = tr("클릭 / Space · 부부와 대화") if work.field_action == &"couple" else tr("Space · 부부와 대화")
		&"work":
			if not work.shows_blocked_tree():
				prompt = work.action_hint()
	if player.is_seated:
		prompt = tr("Space · 일어나기")
	elif player.can_sit_on_bench():
		prompt = tr("Space · 벤치에 앉기")
	var guiding: bool = placement.active() and not player.interaction_blocked and work.field_action != &"storage"
	$HUD/Inventory/%PlacementPanel.present(inventory.selected_item() if guiding else null)
	_update_placement_overlay()
	$HUD/Position.visible = _world_feedback_visible() and not editor.visible and not guiding
	var fence_cell: Vector2i = work.NO_CELL
	if guiding and inventory.selected_id() == grid.FENCE_ITEM and placement.can_preview():
		var target: Vector2i = work.work_cell if work.is_working() else player.placement.target_cell()
		fence_cell = target
	$Farm/FarmView.show_fence_preview(fence_cell, fence_cell != work.NO_CELL and grid.fence_placement_error(player.occupied_cell(), fence_cell).is_empty())
	$HUD/WorkStatus.text = prompt
	if previous_checkpoint != floori(calendar.played_seconds / Save.INTERVAL):
		_save_game()

func _update_weather(settle_couple := false) -> void:
	weather = WEATHER_FORECAST.weather_on(calendar.elapsed_days, calendar.season_id)
	$FirstGreeting.update_festival_weather(weather != null and weather.shelters_residents)
	$Farm/Weather.present(weather)
	$HUD/Calendar.show_weather(weather)
	var sheltered: bool = weather != null and weather.shelters_residents
	if grid.couple_home.sheltered and not sheltered:
		_couple_dialogue.after_rain = true
	elif sheltered:
		_couple_dialogue.after_rain = false
	grid.couple_home.set_weather(sheltered, settle_couple)
	$HUD/CoupleRoom.set_couple_present(grid.couple_home.indoors, weather != null and weather.calms_residents)
	$Farm/FarmView.show_couple()
	grid.set_raining(weather != null and weather.waters_farmland)
	_update_woody_location()

func _update_woody_location() -> void:
	var room = $HUD/WoodyRoom
	# 대화하는 중 날씨가 바뀌면 이야기를 마친 뒤 자리를 옮긴다.
	grid.woody_indoors = room.visible if $FirstGreeting.talking_to_woody else (weather != null and weather.shelters_residents)
	$Farm/FarmView.set_residents_sheltered(grid.woody_indoors)
	room.set_woody_present(grid.woody_indoors)

func _show_level(_id: String, _level: int) -> void:
	if _world_feedback_visible():
		$HUD/LevelChime.play()
