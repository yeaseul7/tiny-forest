extends Node2D

const FarmGrid = preload("res://features/farm/farm_grid.gd")
const Inventory = preload("res://features/inventory/inventory.gd")
const ResidentVisit := preload("res://features/greeting/resident_visit.gd")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const SEASON_MUSIC := {
	"spring": preload("res://assets/audio/sunday_morning_in_the_garden.mp3"),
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
@onready var editor = $HUD/Inventory/%StructureEditor
@onready var active_request = $HUD/Inventory/%ActiveRequest
@onready var request_panels := [active_request, $FirstGreeting/RoomRequestCorner/ActiveRequest, $HUD/ShopRoom/RequestCorner/ActiveRequest]
var grid: RefCounted
var inventory: RefCounted
var shop_visit: ResidentVisit
var _shop_approach_retry := 0.0
var weather: Resource

func _enter_tree() -> void:
	preload("res://features/ui/locale_fonts.gd").apply(TranslationServer.get_locale())

func _ready() -> void:
	var saved := _load_game() if get_tree().current_scene == self else {}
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
	_update_weather()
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
	$Farm/Player/Tilling.wood_collected.connect($Farm/FarmView.show_wood_pickup)
	$Farm/Player.tree_grip_changed.connect($Farm/FarmView.show_tree_grip)
	$Farm/Player/Tilling.axe_struck.connect($Farm/FarmView.show_axe_hit)
	$Farm/Player/Tilling.chop_blocked.connect($Farm/FarmView.show_blocked_tree_hint)
	$Farm/Player/Tilling.tillable_changed.connect($Farm/FarmView.show_tillable_cells)
	$Farm/Player/Tilling.rare_harvested.connect($Farm/FarmView.show_rare_harvest)
	$Farm/Player/Tilling.harvest_collected.connect($FirstGreeting.shop_order.record_harvest)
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
	var keeper: Sprite2D = $Farm/FarmView.shopkeeper
	if keeper != null:
		shop_visit = ResidentVisit.new()
		shop_visit.name = "Visit"
		shop_visit.walk_tiles_per_second = 2.4
		shop_visit.stride_tiles = 1.4
		shop_visit.ease_distance_tiles = 0.8
		shop_visit.greeting_radius_tiles = 1.25
		keeper.add_child(shop_visit)
		var lane := PackedVector2Array()
		var farm_gate := Greeting.meeting_foot(grid)
		var fork: Vector2 = grid.village_paths.village_fork(grid)
		if fork.is_finite():
			var bend: Vector2 = grid.village_paths.junction_at((farm_gate.y + fork.y) * 0.5)
			if bend.is_finite():
				lane.append(bend)
			lane.append(fork)
			var shop_path: PackedVector2Array = grid.village_paths.shop
			for i in range(shop_path.size() - 2, 1, -1):
				lane.append(shop_path[i])
		shop_visit.configure(keeper, $StructurePlacement/Residents, grid.shop_door, farm_gate + Vector2.RIGHT * grid.tile_size, lane)
		shop_visit.door_changed.connect($Farm/FarmView.set_shop_door_open)
		var shop_journey: Dictionary = journeys.Shopkeeper if journeys.get("Shopkeeper") is Dictionary else {}
		var stage: int = saved.get("shop_intro", Greeting.ShopIntro.NOT_STARTED)
		var on_visit: bool = (stage >= Greeting.ShopIntro.EXPECTED and stage < Greeting.ShopIntro.DONE) or saved.get("shop_wood_request") == Greeting.ShopOrder.Wood.EXPECTED
		var returning: bool = stage == Greeting.ShopIntro.DONE and shop_journey.get("place") == ResidentVisit.Place.TO_HOME
		if saved.has("shop_order_season") and (on_visit or returning):
			shop_visit.restore_place(resident_feet.get("Shopkeeper", shop_visit.meeting), shop_journey)
		else:
			shop_visit.wait_at_home()
		shop_visit.arrived.connect(_shopkeeper_arrived)
	$StructurePlacement.preview_cleared.connect(_clear_placement_feedback)
	$HUD/Storage.configure($Farm/Player, inventory, $Farm/Chests)
	$HUD/Storage.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory/%Skills.request_reward_amounts = $FirstGreeting.request_reward_amounts
	$HUD/Inventory/%Skills.received_goals = $FirstGreeting.growth_goal_states
	$HUD/Inventory/%Skills.goal_captions = $FirstGreeting.growth_goal_captions
	$FirstGreeting.finished.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.feast_changed.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.kimjang_changed.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.lesson_changed.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.shop_visit_finished.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.shop_order.hoe_lesson_changed.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.shop_order.wood_request_changed.connect($HUD/Inventory._refresh_skills)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	editor.configure($Farm/Player)
	editor.mode_changed.connect(_update_world_feedback)
	editor.committed.connect(_save_game)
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
	$HUD/SeedShop.wood_accepted.connect(_save_game)
	$HUD/ShopRoom.set_repaired($FirstGreeting.shop_order.wood_delivered(inventory))
	$HUD/SeedShop.order_filled.connect(_on_shop_order_filled)
	$HUD/CabinRoom.exit_requested.connect(_exit_cabin.bind($HUD/CabinRoom))
	$HUD/CabinRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/WoodyRoom.exit_requested.connect(_exit_cabin.bind($HUD/WoodyRoom))
	$HUD/WoodyRoom.talk_requested.connect(_open_woody_conversation)
	$HUD/WoodyRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/ShopRoom.talk_requested.connect(_talk_at_shop_counter)
	$HUD/ShopRoom.exit_requested.connect(_exit_shop)
	$HUD/ShopRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/SeedShop.conversation_closed.connect(_resume_shop_visit)
	$HUD/SeedShop.visibility_changed.connect(_update_farm_hud)
	$FirstGreeting.shop_order.hoe_lesson_changed.connect(_update_headman_marker)
	$HUD/Controls/Popup.visibility_changed.connect(_update_world_feedback)
	$HUD/Controls.save_and_exit_requested.connect(_save_and_exit)
	var fresh_farm := _save_enabled and saved.is_empty() and not FileAccess.file_exists(legacy_calendar_path)
	var intro: int = saved.get("first_greeting", Greeting.Phase.APPROACH if fresh_farm else Greeting.Phase.DONE)
	$FirstGreeting.player_name = saved.get("player_name", "")
	$FirstGreeting.has_house = grid.headman_lot.has_area()
	$FirstGreeting.has_woody = grid.woody_lot.has_area()
	$FirstGreeting.woody = saved.get("woody_lesson", Greeting.Woody.NONE)
	$FirstGreeting.woody_repair_remarked = saved.get("woody_repair_remarked", false)
	$FirstGreeting.woody_changed.connect(_save_game)
	$FirstGreeting.woody_changed.connect($HUD/Inventory._refresh_skills)
	$FirstGreeting.woody_visit_finished.connect(_close_woody_conversation)
	$FirstGreeting.feast = saved.get("feast_request", Greeting.Feast.NOT_OFFERED)
	$FirstGreeting.kimjang = saved.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
	if saved.has("shop_order_season"):
		$FirstGreeting.shop_order.season = saved.shop_order_season
		$FirstGreeting.shop_intro = saved.shop_intro
		$FirstGreeting.shop_order.accepted = $FirstGreeting.shop_intro == Greeting.ShopIntro.DONE
	$FirstGreeting.shop_order.hoe_harvests = saved.get("shop_hoe_harvests", -1)
	# 이전 저장의 '상점 주인에게 사용감 전하기' 완료는 이장님께 전달한 것으로 읽는다.
	$FirstGreeting.shop_order.hoe_delivered = saved.get("shop_hoe_followup_seen", false)
	if saved.get("shop_hoe_produce") is Dictionary:
		# 품목 목록에서 빠진 수확물 기록은 버린다.
		for id: String in saved.shop_hoe_produce:
			if inventory.catalog.has(id):
				$FirstGreeting.shop_order.hoe_produce[id] = saved.shop_hoe_produce[id]
	else:
		$FirstGreeting.shop_order.hoe_produce_tracked = saved.get("shop_hoe_harvests", -1) < 0
	$FirstGreeting.shop_order.wood = saved.get("shop_wood_request", Greeting.ShopOrder.Wood.NONE)
	$FirstGreeting.shop_order.repair_remarked = saved.get("shop_repair_remarked", false)
	if $FirstGreeting.shop_order.wood_delivered(inventory):
		$FirstGreeting.shop_order.wood = Greeting.ShopOrder.Wood.ACCEPTED
	$FirstGreeting.shop_order.hoe_lesson_changed.connect(_on_hoe_lesson_changed)
	$FirstGreeting.shop_page_changed.connect(_save_game)
	$FirstGreeting.shop_gift_given.connect(_show_shop_gift)
	$FirstGreeting.shop_visit_finished.connect(_close_shopkeeper_conversation)
	# 과거에 시금치를 이미 건넨 농장은 덩굴 설명부터 새 부탁을 받을 수 있다.
	$FirstGreeting.lesson = saved.get("fertilizer_lesson", Greeting.Lesson.VINE if $FirstGreeting.feast == Greeting.Feast.DELIVERED else Greeting.Lesson.NONE)
	if saved.has("headman_remarks"):
		$FirstGreeting.headman_remarks.assign(saved.headman_remarks)
	elif not saved.is_empty():
		# 성과 반응이 생기기 전의 저장은 이미 이룬 성과를 이야기한 것으로 보고 평소 대화부터 시작한다.
		$FirstGreeting.headman_remarks = $FirstGreeting.achieved_remarks(inventory)
	$FirstGreeting.feast_changed.connect(_settle_request_rewards.bind(false))
	$FirstGreeting.feast_changed.connect(_save_game)
	$FirstGreeting.kimjang_changed.connect(_settle_request_rewards.bind(false))
	$FirstGreeting.kimjang_changed.connect(_save_game)
	$FirstGreeting.lesson_changed.connect(_save_game)
	$FirstGreeting.lesson_changed.connect(_update_headman_marker)
	$FirstGreeting.recipe_revealed.connect(_on_recipe_revealed)
	$HUD/Workbench.job.finished.connect($FirstGreeting.workbench_crafted.bind(inventory.progression))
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
	if intro >= Greeting.Phase.APPROACH and intro <= Greeting.Phase.ASK_WORKBENCH:
		$FirstGreeting.name_field.text = saved.get("name_draft", "")
		$FirstGreeting.name_confirmed.connect(_save_game, CONNECT_ONE_SHOT)
		$HUD.hide()
		$FirstGreeting.finished.connect(_finish_first_greeting, CONNECT_ONE_SHOT)
		$FirstGreeting.begin($Farm/Player, $Farm/Headman, intro, journey)
		_update_world_feedback()
	elif get_tree().current_scene == self:
		if $FirstGreeting.feast == Greeting.Feast.NOT_OFFERED or not grid.headman_lot.has_area():
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
		elif $FirstGreeting.shop_order.can_offer_hoe_lesson(inventory):
			# 호미 수업을 하러 나온 이장님은 다시 열어도 밭에서 기다린다.
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
		elif journey.get("place") == ResidentVisit.Place.TO_HOME:
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
			visitor.mission_given(ResidentVisit.Report.AT_HOME)
			visitor.restore_journey(journey)
		else:
			visitor.wait_at_home()
	for panel in request_panels:
		panel.configure($FirstGreeting, inventory, grid)
		panel.fold_requested.connect(_set_requests_folded)
	grid.workbench_placed.connect(_settle_request_rewards)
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
		$Farm/WorldStream.configure(grid, $Farm/FarmView)
	$Farm/Forage.configure(grid, $Farm/FarmView, $Farm/WorldStream, $Farm/Player, inventory.catalog, saved.get("forage", {}))
	$Farm/FarmView.refresh_cover_obstacles()
	# 먼 곳에서 재개해도 농장 장식을 읽은 뒤에 첫 청크를 전환한다.
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.position, Vector2.ZERO)
	if not _startup_notice.is_empty():
		_show_notice(_startup_notice)
	_invite_shopkeeper()
	if shop_visit != null:
		$StructurePlacement.shopkeeper_away = _shopkeeper_visiting() or shop_visit.place == ResidentVisit.Place.TO_HOME
		$HUD/SeedShop.visited = $FirstGreeting.shop_intro == Greeting.ShopIntro.DONE
		_try_shopkeeper_greeting()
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
		# 설치·수확 신호를 보낸 작업까지 마친 뒤 지갑과 월드를 함께 저장한다.
		_save_game.call_deferred()

func _on_shop_order_filled(amount_paid: int) -> void:
	$HUD/ShopRoom.set_repaired($FirstGreeting.shop_order.wood_delivered(inventory))
	_send_headman_for_hoe()
	_save_game()
	_show_request_payment(amount_paid)

func _on_hoe_lesson_changed() -> void:
	_invite_shopkeeper()
	_save_game()

func _show_request_payment(amount_paid: int) -> void:
	$RequestPayment/Receipt/Amount.text = tr("의뢰 보상 +%d원") % amount_paid
	$RequestPayment/Receipt.show()
	$RequestPayment/Timer.start()

## 상점 첫 주문을 납품하면 이장님이 호미 수업을 하러 집에서 밭으로 나온다.
func _send_headman_for_hoe() -> void:
	var visitor: ResidentVisit = $Farm/Headman/Visit
	if $FirstGreeting.shop_order.can_offer_hoe_lesson(inventory) and visitor.place == ResidentVisit.Place.HOME and not $FirstGreeting/Interior.visible:
		visitor.come_to_farm()
		_update_headman_marker()

func _update_headman_marker() -> void:
	var ready: bool = not $FirstGreeting.visible and $FirstGreeting.is_request_ready(inventory)
	var place: int = $Farm/Headman/Visit.place
	$Farm/Headman/RequestMarker.visible = ready and place == ResidentVisit.Place.FARM
	var room = $FirstGreeting/Interior
	room.request_marker.visible = room.visible and not $FirstGreeting/Dialogue.visible and ($FirstGreeting.can_report_request(inventory) or $FirstGreeting.lesson == Greeting.Lesson.INVITED)
	var woody_news: bool = not $FirstGreeting.visible and $FirstGreeting.woody_has_news(inventory)
	$Farm/FarmView.show_woody_marker(woody_news)
	$HUD/WoodyRoom.request_marker.visible = woody_news

func _on_recipe_revealed() -> void:
	$RequestPayment/Timer.stop()
	$RequestPayment/Receipt.hide()
	$HUD/LevelChime.play()

func _show_shop_gift(icon: Texture2D, amount: int, waiting: bool) -> void:
	$Farm/FarmView.show_item_pickup($Farm/Player/WorkIndicator.global_position, icon, waiting, amount)

func _finish_first_greeting() -> void:
	$Farm/Headman/Visit.mission_given(ResidentVisit.Report.AT_FARM)
	_close_headman_conversation()
	_settle_request_rewards(false)
	_save_game()

func _close_headman_conversation() -> void:
	var visitor: ResidentVisit = $Farm/Headman/Visit
	var waiting_at_home: bool = $FirstGreeting.feast == Greeting.Feast.ACTIVE or $FirstGreeting.kimjang == Greeting.Kimjang.ACTIVE \
		or $FirstGreeting.shop_order.hoe_lesson_open()
	if waiting_at_home and visitor.place == ResidentVisit.Place.FARM and grid.headman_lot.has_area():
		visitor.mission_given(ResidentVisit.Report.AT_HOME)
		_update_headman_marker()
	$Farm/Player.finish_dialogue()
	$HUD.show()
	_update_farm_hud()
	# 이장님 댁이 없는 농장은 밭에서 비료 제작법을 들은 대화가 끝날 때 출발한다.
	_invite_shopkeeper()
	_save_game()

func _invite_shopkeeper() -> void:
	var greeting = $FirstGreeting
	if shop_visit == null:
		return
	# 다시 찾아가 비료 제작법을 배운 뒤 이장님과 헤어지면 상점 주인이 처음 찾아온다.
	var first_visit: bool = greeting.feast == Greeting.Feast.DELIVERED and greeting.lesson in Greeting.VISITED_LESSONS and greeting.shop_intro == Greeting.ShopIntro.NOT_STARTED and not greeting.visible
	if first_visit:
		greeting.shop_intro = Greeting.ShopIntro.EXPECTED
	# 호미 수확을 마치면 작업대 수리용 목재를 부탁하러 다시 찾아온다.
	elif greeting.shop_intro != Greeting.ShopIntro.DONE or not greeting.shop_order.expect_wood_request():
		return
	$StructurePlacement.shopkeeper_away = true
	shop_visit.come_to_farm()
	if first_visit:
		greeting.shop_page_changed.emit()

func _shopkeeper_arrived(place: int) -> void:
	if place == ResidentVisit.Place.HOME:
		$StructurePlacement.shopkeeper_away = false

func _try_shopkeeper_greeting(delta := 0.0) -> void:
	var greeting = $FirstGreeting
	if not _shopkeeper_visiting() or greeting.visible:
		return
	var player = $Farm/Player
	if not _world_feedback_visible() or player.interaction_blocked or editor.visible or player.get_node("Tilling").is_working() or player.placement.active():
		return
	var keeper: Node2D = shop_visit.get_parent()
	if not keeper.is_visible_in_tree() or keeper.position.distance_to(shop_visit.meeting) > grid.tile_size * 6:
		return
	if player.position.distance_to(keeper.position) > grid.tile_size * shop_visit.greeting_radius_tiles or not grid.walk_to(player.position, keeper.position).is_equal_approx(keeper.position):
		_shop_approach_retry = maxf(0.0, _shop_approach_retry - delta)
		if _shop_approach_retry == 0.0 and player.position.distance_to(shop_visit.meeting) <= grid.tile_size * 5:
			_shop_approach_retry = 1.0
			shop_visit.approach_farmer(player.position)
		return
	if shop_visit.place == ResidentVisit.Place.TO_FARM:
		shop_visit.wait_at_field(keeper.position)
	if shop_visit.place != ResidentVisit.Place.FARM:
		return
	player.greeting_open = true
	var direction: Vector2 = keeper.position - player.position
	player.facing = Vector2i(signf(direction.x), 0) if absf(direction.x) > absf(direction.y) else Vector2i(0, signf(direction.y))
	keeper.walk(0.0, -direction)
	player.refresh_visual()
	$HUD.hide()
	greeting.greet_from_shop(inventory, grid)
	_update_world_feedback()

## 사장님이 첫 인사나 목재 부탁을 위해 농장에 나와 있는 동안이다.
func _shopkeeper_visiting() -> bool:
	return $FirstGreeting.shopkeeper_visiting_farm()

func _close_shopkeeper_conversation() -> void:
	shop_visit.mission_given(ResidentVisit.Report.AT_HOME)
	$HUD/SeedShop.visited = true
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
		if data.has("first_greeting") and (not data.first_greeting is int or data.first_greeting < Greeting.Phase.DONE or data.first_greeting > Greeting.Phase.ASK_WORKBENCH):
			if path == save_path:
				damaged_primary = true
			continue
		var feast: Variant = data.get("feast_request", Greeting.Feast.NOT_OFFERED)
		if not feast is int or feast not in Greeting.Feast.values():
			if path == save_path:
				damaged_primary = true
			continue
		var kimjang: Variant = data.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
		if not kimjang is int or kimjang not in Greeting.Kimjang.values() or (kimjang != Greeting.Kimjang.NOT_OFFERED and data.get("fertilizer_lesson") != Greeting.Lesson.COMPLETE):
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
				or not followup_seen is bool or (followup_seen and hoe_harvests != Greeting.ShopOrder.HOE_GOAL)
				or not hoe_produce is Dictionary or hoe_produce.keys().any(func(id: Variant) -> bool: return not id is String)
				or hoe_produce.values().any(func(count: Variant) -> bool: return not count is int or count < 1)):
			if path == save_path:
				damaged_primary = true
			continue
		var wood_request: Variant = data.get("shop_wood_request", Greeting.ShopOrder.Wood.NONE)
		if not wood_request is int or wood_request not in Greeting.ShopOrder.Wood.values() or (wood_request == Greeting.ShopOrder.Wood.EXPECTED and hoe_harvests != Greeting.ShopOrder.HOE_GOAL):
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
		var repair_remarked: Variant = data.get("shop_repair_remarked", false)
		if not remarks is Array or remarks.any(func(id: Variant) -> bool: return not id is String) or not repair_remarked is bool:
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
		if not data.inventory.progression.has("levels"):
			Save.restore_action_evidence(inventory.progression, grid, data.farm, data.forage)
		inventory.restore_stored_harvest(grid.chests)
		# 이전 저장에 남은 설치·전달·제작·수확 결과로 의뢰 완료 기록을 복원한다.
		var progress = inventory.progression
		if not data.has("fertilizer_lesson"):
			# 이전 버전은 소똥 비료 제작법을 시작부터 제공했다.
			progress.learn_recipe(Greeting.FERTILIZER_RECIPE)
		if (grid.bench_bounds.has_area() or feast != Greeting.Feast.NOT_OFFERED) and progress.history.count("place", grid.BENCH_ITEM) == 0:
			progress.record_action("place", grid.BENCH_ITEM)
		if feast == Greeting.Feast.DELIVERED and progress.delivered_crop_quantity(Greeting.FEAST_CROP.id, "headman") == 0:
			# 옛 상추 의뢰의 완료를 인정하되 현재 보유한 시금치의 수확 기록은 건드리지 않는다.
			if progress.history.count("deliver", "lettuce", "headman") == 0:
				progress.history.record("deliver", "lettuce", "headman", 5)
			progress.complete_request("farming_deliver_lettuce", false)
		if data.get("fertilizer_lesson", Greeting.Lesson.VINE if feast == Greeting.Feast.DELIVERED else Greeting.Lesson.NONE) in Greeting.VISITED_LESSONS:
			# 찾아가기 의뢰 이전 저장도 제작법을 들었다면 완료로 인정한다.
			progress.complete_request(Greeting.VISIT_MISSION, false)
		if data.get("fertilizer_lesson") == Greeting.Lesson.COMPLETE:
			progress.complete_request(Greeting.FERTILIZER_MISSION, false)
		if inventory.paid_request_amount(Greeting.ShopOrder.RECEIPT) > 0:
			progress.complete_request(Greeting.ShopOrder.RECEIPT, false)
		# 호미 수업은 이장님께 전달해야 끝난다. 수확물 기록 이전 저장은 세 번째 수확에 이미 완료했었다.
		var hoe_legacy: bool = data.get("shop_hoe_harvests", -1) == Greeting.ShopOrder.HOE_GOAL and not data.has("shop_hoe_produce")
		if data.get("shop_hoe_followup_seen", false) or hoe_legacy:
			progress.complete_request(Greeting.ShopOrder.HOE_MISSION, false)
		if inventory.paid_request_amount(Greeting.ShopOrder.WOOD_MISSION) > 0:
			progress.complete_request(Greeting.ShopOrder.WOOD_MISSION, false)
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
	var journeys := {}
	for actor: Node2D in [$Farm/Headman, $Farm/FarmView.shopkeeper]:
		if actor != null:
			var visit: ResidentVisit = actor.get_node("Visit")
			if visit.place != ResidentVisit.Place.FARM:
				journeys[String(actor.name)] = visit.snapshot()
	if not journeys.is_empty():
		data["resident_visits"] = journeys
	if $FirstGreeting.feast != Greeting.Feast.NOT_OFFERED:
		data["feast_request"] = $FirstGreeting.feast
	data["shop_intro"] = $FirstGreeting.shop_intro
	data["shop_order_season"] = $FirstGreeting.shop_order.season
	if $FirstGreeting.shop_order.hoe_harvests >= 0:
		data["shop_hoe_harvests"] = $FirstGreeting.shop_order.hoe_harvests
		data["shop_hoe_followup_seen"] = $FirstGreeting.shop_order.hoe_delivered
		if $FirstGreeting.shop_order.hoe_produce_tracked:
			data["shop_hoe_produce"] = $FirstGreeting.shop_order.hoe_produce.duplicate()
	if $FirstGreeting.shop_order.wood != Greeting.ShopOrder.Wood.NONE:
		data["shop_wood_request"] = $FirstGreeting.shop_order.wood
	data["fertilizer_lesson"] = $FirstGreeting.lesson
	data["headman_remarks"] = $FirstGreeting.headman_remarks.duplicate()
	if $FirstGreeting.shop_order.repair_remarked:
		data["shop_repair_remarked"] = true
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
	var world_visible: bool = not ($HUD/CabinRoom.visible or $HUD/WoodyRoom.visible or $HUD/ShopRoom.visible or $HUD/Storage.visible or $HUD/SeedShop.visible or $HUD/Workbench.visible)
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
		&"cabin", &"woody_home":
			var room = $HUD/WoodyRoom if work.field_action == &"woody_home" else $HUD/CabinRoom
			player.greeting_open = true
			$HouseEntry.play(room.enter, room.explore)
		&"shop": _enter_shop()
		&"headman": _open_headman_conversation(false)
		&"woody": _open_woody_conversation()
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
	$HouseEntry.play($HUD/ShopRoom.enter, _finish_entering_shop)

func _finish_entering_shop() -> void:
	$Farm/FarmView.set_shop_door_open(0.0)
	$HUD/ShopRoom.explore()

func _talk_at_shop_counter() -> void:
	$HUD/ShopRoom.face_host()
	$HUD/SeedShop._enter($FirstGreeting.player_name)

func _resume_shop_visit() -> void:
	if $HUD/ShopRoom.visible:
		$HUD/ShopRoom.explore()

func _exit_shop() -> void:
	$HouseEntry.play(_return_from_shop, _finish_leaving_shop)

func _finish_leaving_shop() -> void:
	$Farm/FarmView.set_shop_door_open(0.0)
	$Farm/Player.finish_dialogue()
	# 수리한 작업대 자랑처럼 대화에서만 바뀐 기억도 남긴다.
	_save_game()

func _return_from_shop() -> void:
	var player = $Farm/Player
	player.position = grid.shop_door + Vector2.DOWN * grid.tile_size * 0.35
	player.facing = Vector2i.DOWN
	player.get_node("Tilling").clear_mouse_target()
	player.refresh_visual()
	$Farm/FarmView.set_shop_door_open(1.0)
	$HUD/ShopRoom.hide()

func _open_headman_conversation(at_home: bool) -> void:
	$Farm/Player.greeting_open = true
	$HUD.hide()
	$FirstGreeting.visit($Farm/Headman, inventory, at_home)
	_update_world_feedback()

func _open_woody_conversation() -> void:
	var player = $Farm/Player
	if $HUD/WoodyRoom.visible:
		$HUD/WoodyRoom.face_host()
	else:
		player.greeting_open = true
		var direction: Vector2 = grid.woody_foot - player.position
		player.facing = Vector2i(signf(direction.x), 0) if absf(direction.x) > absf(direction.y) else Vector2i(0, signf(direction.y))
		player.refresh_visual()
		$HUD.hide()
	$FirstGreeting.talk_to_woody(inventory)
	_update_headman_marker()
	_update_world_feedback()

func _close_woody_conversation() -> void:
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
	_invite_shopkeeper()
	# 이장님이 이미 이야기한 성과를 남겨 다음 방문에 되풀이하지 않는다.
	_save_game()

func _return_to_door() -> void:
	$FirstGreeting.leave_house()
	$Farm/Player.facing = Vector2i.DOWN
	$Farm/Player/Tilling.clear_mouse_target()
	$Farm/Player.refresh_visual()
	$HUD.show()
	_update_farm_hud()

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
		center = $Farm/Player.position + Vector2.LEFT * 0.6 * grid.tile_size
		if $FirstGreeting.talking_to_shopkeeper:
			center = $Farm/Player.position.lerp(shop_visit.get_parent().position, 0.5)
		elif $FirstGreeting.talking_to_woody:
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
		$Farm/FarmView.queue_redraw()

func _process(delta: float) -> void:
	if shop_visit != null:
		_try_shopkeeper_greeting(delta)
	var previous_day := calendar.elapsed_days
	var previous_checkpoint := floori(calendar.played_seconds / Save.INTERVAL)
	calendar.advance(delta)
	if calendar.elapsed_days != previous_day:
		$HUD/Calendar.present(calendar)
		_update_weather()
	grid.couple_home.advance(delta, $Farm/Player.position)
	$Farm/FarmView.show_couple()
	grid.advance_growth(delta)
	$Farm/FieldSparrow.advance(grid, $Farm/Player.position, delta, $Farm/Player.interaction_blocked or not _world_feedback_visible())
	grid.advance_tree_cooldowns(delta)
	_follow_player()
	if grid.size != grid.home.size:
		$Farm/WorldStream.update_focus($Farm/Player.displayed_foot, $Farm/Player.input_direction())
		$Farm/WorldStream.advance_regrowth(delta, grid.cell_at($Farm/Player.standing_position))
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
			$HUD/Position.text += "\n%s · %s" % [tr(crop.rare_display_name) if grid.is_rare(cell) else tr(crop.display_name), status]
	var player = $Farm/Player
	var placement: Node = player.placement
	var prompt := ""
	var nearby: StringName = placement.resident_in_talk_range()
	match nearby if not nearby.is_empty() else work.field_action:
		&"storage":
			prompt = tr("클릭 / Space · 나무 상자 열기") if grid.chests.has(cell) else tr("클릭 / Space · 나뭇가지 100개 풀기")
		&"bench": prompt = tr("클릭 / Space · 제작대 열기")
		&"cabin": prompt = tr("클릭 / Space · 내 집 들어가기")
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

func _update_weather() -> void:
	weather = WEATHER_FORECAST.weather_on(calendar.elapsed_days, calendar.season_id)
	$Farm/Weather.present(weather)
	$HUD/Calendar.show_weather(weather)
	grid.couple_home.sheltered = weather != null and weather.shelters_residents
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
