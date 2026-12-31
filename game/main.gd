extends Node2D

const ForageItem := preload("res://config/forage_item.gd")
const Stamina := preload("res://features/player/stamina.gd")
const FarmGrid = preload("res://features/farm/farm_grid.gd")
const GroundShadow := preload("res://features/farm/ground_shadow.gd")
const Inventory = preload("res://features/inventory/inventory.gd")
const ResidentVisit := preload("res://features/greeting/resident_visit.gd")
const Greeting := preload("res://features/greeting/first_greeting.gd")
const PoppyVisit := preload("res://features/greeting/poppy_visit.gd")
@onready var poppy: PoppyVisit = $Farm/PoppyVisit
const CoupleDialogue := preload("res://features/greeting/couple_dialogue.gd")
const RESIDENT_VISIT_GAP := 30.0
# 첫 수확 후 가게 주인의 준비 시간(10초)을 포함하되 다음 방문까지 이어지지 않는다.
const VISIT_ACTIVITY_SECONDS := 15.0
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const SEASON_MUSIC := {
	"spring": preload("res://assets/audio/sunlit_furrows.mp3"),
	"summer": preload("res://assets/audio/morning_on_the_porch.mp3"),
	"autumn": preload("res://assets/audio/sunlight_on_the_furrows_autumn.mp3"),
	"winter": preload("res://assets/audio/fireside_carol.mp3"),
}
const DEFAULT_MUSIC := preload("res://assets/audio/sunlight_on_the_furrows.mp3")
const EVENING_MUSIC := preload("res://assets/audio/velvet_night_in_the_valley.mp3")
const CRICKETS_DB := -34.0
const MORNING_BIRDS_DB := -22.0
const AMBIENCE_FADE_SECONDS := 3.0
const BOARD_MUSIC_DB := -4.0
var _shop_inventory_open := false
var _board_music_gain := 1.0
var _board_music_fade: Tween
const HEADMAN_MUSIC := preload("res://assets/audio/sunlight_on_the_floorboards.mp3")
const WOODY_MUSIC := preload("res://assets/audio/the_carpenter_s_bench.mp3")
const WEATHER_FORECAST := preload("res://config/weather/forecast.tres")

@export var settings: Resource = preload("res://config/default_settings.tres")
var festivals := preload("res://features/festivals/spring_festivals.gd").new()
var common_site := preload("res://features/festivals/common_field_site.gd").new()
var spring_sites := preload("res://features/festivals/spring_sites.gd").new()
var calendar := preload("res://game/game_calendar.gd").new()
# 출력 장치가 없는 실행에서는 배경음악처럼 반복 환경음도 시작하지 않는다.
var outdoor_audio_enabled := AudioServer.get_driver_name() != "Dummy"
@onready var _music_gain: float = $SeasonMusic.volume_linear
@onready var _indoor_rooms: Array[Control] = [
	$FirstGreeting/Interior, $HUD/CabinRoom, $HUD/ShopRoom,
	$HUD/WoodyRoom, $HUD/CoupleRoom, $HUD/GrandmotherRoom,
]
var requests := preload("res://features/shop/request_board.gd").new()
const Save := preload("res://game/game_save.gd")
var save_path := Save.DEFAULT_PATH
var legacy_calendar_path := Save.LEGACY_PATH
var _save := Save.new()
var _web_session := OS.has_feature("web")
var _save_enabled := false
var _startup_notice := ""
@onready var editor = $HUD/Inventory/%StructureEditor
@onready var farm_hint = $HUD/Inventory/%QuickSlotFrame/FirstFarmHint
@onready var active_request = $HUD/Inventory/%ActiveRequest
@onready var request_panels := [active_request, $FirstGreeting/RoomRequestCorner/ActiveRequest, $HUD/ShopRoom/RequestCorner/ActiveRequest]
var grid: RefCounted
var inventory: RefCounted
var _near_fire := false
var housing_ui := preload("res://features/cabin/home_contract.gd").new()
var tent := preload("res://features/cabin/tent_furniture.gd").new()
var weather: Resource
const ResidentLife := preload("res://features/greeting/resident_life.gd")
var life := ResidentLife.new()
var field_view := preload("res://features/progression/life_view.gd").new()
var affinity := preload("res://features/greeting/affinity.gd").new()
var _shop_feedback: Sprite2D
var _couple_dialogue := CoupleDialogue.new()
var _sundeok_talking := false
var _couple_chat_open := false
var _dinner_in_progress := false
var _visit_gap_remaining := 0.0
var _visit_activity_remaining := 0.0
var _intro_save_elapsed := 0.0
var _resident_ambient_wait := 2.5
var _resident_last_lines := {}
var _resident_lines: Array = []
var _resident_bubble: Control
var _remark_actor: Node
var _grandma_motion: Node
var _couple_ambient_story: Array = []
var _couple_ambient_line := -1
var _couple_ambient_wait := 6.0
var _couple_ambient_indoors := false
var _couple_ambient_blocked := false
const OPENING_SECONDS := 2.1
var _opening_time := OPENING_SECONDS
var _playing_zoom := Vector2.ONE
var _hall_intro := false
const HALL_HEADMAN_OFFSET := Vector2.LEFT * 1.125
var _guide_camera_weight := 0.0

func _enter_tree() -> void:
	preload("res://features/ui/locale_fonts.gd").apply(TranslationServer.get_locale())

func _ready() -> void:
	var saved := {}
	var fresh_farm := false
	if get_tree().current_scene == self:
		if _web_session:
			# 웹은 기존 파일에 접근하지 않고 매번 첫 인사부터 시작한다.
			fresh_farm = true
		else:
			saved = _load_game()
			fresh_farm = _save_enabled and saved.is_empty() and not FileAccess.file_exists(legacy_calendar_path)
	$FirstGreeting.choice_made.connect(_record_choice)
	$FirstGreeting.couple_line.connect(_speak_couple.bind(false))
	$FirstGreeting/Dialogue.visibility_changed.connect(_on_dialogue_visibility)
	_couple_dialogue.met = saved.get("couple_met") == true
	var gap = saved.get("visit_gap_remaining", 0.0)
	if gap is float and is_finite(gap):
		_visit_gap_remaining = clampf(gap, 0.0, RESIDENT_VISIT_GAP)
	if saved.is_empty():
		tent = preload("res://features/cabin/tent_furniture.gd").new()
		_new_models()
	if fresh_farm:
		# 시작 소지품 중 이장님의 선물은 농장에서 한 가지씩 받는다.
		for id in Greeting.INTRO_GIFTS.values():
			inventory.remove_item(id, settings.inventory_settings.initial_quantities[id])
	grid.season_id = calendar.season_id
	inventory.season_id = calendar.season_id
	$HUD/Calendar.present(calendar)
	calendar.season_changed.connect($HUD/SeasonNotice.present)
	calendar.season_changed.connect(_update_season_music)
	# 식사처럼 시간 진행이 멈추는 장면에서도 입장과 퇴장 즉시 소리를 갱신한다.
	for room in _indoor_rooms:
		room.visibility_changed.connect(_update_outdoor_ambience)
	for room in [$FirstGreeting/Interior, $HUD/WoodyRoom]:
		room.visibility_changed.connect(func(): _update_season_music(calendar.season_id))
	_update_season_music(calendar.season_id)
	calendar.season_changed.connect(func(id: String):
		grid.season_id = id
		_update_headman_marker()
	)
	calendar.season_changed.connect(func(id: String): inventory.season_id = id)
	calendar.season_changed.connect($Farm/FarmView.set_season)
	calendar.season_changed.connect($HUD/SeedShop.refresh_seed_order)
	$Farm/FarmView.set_season(calendar.season_id)
	$Farm/PlacementGround/Grid.tile_size = grid.tile_size
	var placement_ground: Node2D = $Farm/PlacementGround
	$Farm/FarmView.configure(grid, placement_ground)
	$Farm/FarmView.set_term(calendar.TERMS[calendar.term_index])
	calendar.term_changed.connect($Farm/FarmView.set_term)
	calendar.term_changed.connect(func(_term: String): _sync_forage_term())
	inventory.term_index = calendar.term_index
	$Farm.add_child(field_view)
	field_view.configure(self)
	$Farm/Weather.bind(grid)
	grid.couple_home.expecting_guest = saved.get("dinner_pending") == true
	$FirstGreeting.dinner_gift_planned = grid.couple_home.expecting_guest and saved.get("dinner_gift_planned") == true and not affinity.answered("couple_gift")
	$HUD/CoupleRoom.table_vase.visible = affinity.answer_for("couple_gift") == "wildflower"
	_update_weather(not saved.get("farm", {}).has("couple_porch_time"))
	_update_daylight()
	var visit_time = saved.get("couple_visit", 0.0)
	if visit_time is float and visit_time > 0.0 and is_finite(visit_time) and _dinner_due():
		grid.couple_home.advance(minf(visit_time, calendar.DAY_SECONDS), Vector2.INF, grid, false, true)
		$Farm/FarmView.show_couple()
	$Farm/Sprinklers.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art, placement_ground)
	$Farm/Chests.configure(grid, $Farm/Player, inventory, placement_ground)
	$Farm/FieldSparrow.configure(grid)
	$Farm/FarmView.visibility_changed.connect(func(): $Farm/Chests.set_loaded($Farm/FarmView.visible))
	$Farm/Chests.notice.connect(_show_notice)
	$Farm/Workbench.configure(grid, $Farm/Player, inventory, $Farm/FarmView.art, $HUD/PlacementReason, placement_ground)
	$HUD/Notice/Timer.timeout.connect($HUD/Notice.hide)
	$Farm/Player/CropInHand.lift_changed.connect($Farm/FarmView.pose_harvest)
	$Farm/Player/HeldItem/WaterSplash.crop_bend.connect($Farm/FarmView.pose_watered_crop)
	$Farm/Player.weed_grip_changed.connect($Farm/FarmView.pose_weed)
	$Farm/Player.door_entered.connect(_enter_door)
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
	farm_hint.restore(saved, inventory.progression.history)
	inventory.progression.history.recorded.connect(_on_field_action)
	$Farm/Player/Tilling.field_work_completed.connect(func(action: String, cell: Vector2i):
		if $FirstGreeting.phase == Greeting.Phase.DONE:
			farm_hint.completed(action, grid.planted_crop(cell) != null and grid.is_watered(cell))
	)
	$Farm/Player/Tilling.seed_planted.connect($PlantingSound.play.bind(0.0))
	$Farm/Player/Tilling.wood_collected.connect($Farm/FarmView.show_wood_pickup)
	$Farm/Player.tree_grip_changed.connect($Farm/FarmView.show_tree_grip)
	$Farm/Player/Tilling.axe_struck.connect($Farm/FarmView.show_axe_hit)
	$Farm/Player/Tilling.chop_blocked.connect($Farm/FarmView.show_blocked_tree_hint)
	$Farm/Player/Tilling.chop_blocked.connect($ChopBlockedSound.play.bind(0.0).unbind(1))
	$Farm/Player/Tilling.tillable_changed.connect($Farm/FarmView.show_tillable_cells)
	$Farm/Player/Tilling.rare_harvested.connect($Farm/FarmView.show_rare_harvest)
	$Farm/Player/Tilling.preview_changed.connect($Farm/FarmView.show_work_target)
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/FarmView.show_world_focus)
	$Farm/Player/Tilling.world_focus_changed.connect($Farm/ClickFocus.show_target.bind(grid))
	$Farm/Player.configure(grid, settings.tiles_per_second, grid.size / 2, settings.bare_hands)
	if not saved.is_empty():
		$Farm/Player.position = saved.position
		$Farm/Player.facing = saved.facing
	$Farm/Player.stamina.restore(saved.get("stamina", Stamina.MAXIMUM))
	$HUD/Stamina.bind($Farm/Player.stamina)
	$Farm/Player.bind_inventory(inventory, settings.bare_hands)
	$StructurePlacement.bind_inventory(inventory)
	var resident_feet: Dictionary = saved.npc_positions if saved.get("npc_positions") is Dictionary else {}
	var journeys: Dictionary = saved.resident_visits if saved.get("resident_visits") is Dictionary else {}
	if $Farm/FarmView.shopkeeper != null:
		$Farm/FarmView.shopkeeper.hide()
	$StructurePlacement.preview_cleared.connect(_clear_placement_feedback)
	$HUD/Cooking.configure($Farm/Player, inventory)
	$HUD/Cooking.visibility_changed.connect(_update_farm_hud)
	$HUD/Cooking.changed.connect(_save_game)
	$HUD/Cooking.notice.connect(_show_notice)
	$HUD/Cooking.collected.connect(play_pickup)
	$HUD/Storage.configure($Farm/Player, inventory, $Farm/Chests)
	tent.capacity = settings.inventory_settings.chest_slots
	$HUD/CabinRoom.configure(tent, inventory, $HUD/Storage, grid.house)
	$HUD/CabinRoom.furniture_changed.connect(_save_game)
	$HUD/CabinRoom.kitchen_requested.connect(func(): $HUD/Cooking.open(grid.house.STOVE, true))
	$HUD/Cooking.visibility_changed.connect(func():
		if not $HUD/Cooking.visible and $HUD/CabinRoom.visible:
			$HUD/CabinRoom.explore()
			$HUD/CabinRoom._refresh_toolbar()
	)
	housing_ui.name = "HomeContract"
	$HUD.add_child(housing_ui)
	housing_ui.visibility_changed.connect(func(): $AffinityFeedback.visible = not housing_ui.visible)
	housing_ui.closed.connect(_close_plans)
	housing_ui.talk_requested.connect(_open_woody_conversation)
	housing_ui.signed.connect(_begin_house)
	$HUD/WoodyRoom.build_requested.connect(_open_plans)
	$HUD/WoodyRoom.shop_requested.connect(_open_workshop)
	$HUD/SeedShop.workshop_closed.connect($HUD/WoodyRoom.explore)
	$HUD/SeedShop.plans_requested.connect(_open_plans)
	$HUD/WoodyRoom.blueprint.visible = affinity.answered("house_offer") and not grid.house.started()
	$Farm/FarmView.show_construction(grid.house.phase(calendar.elapsed_days))
	$HUD/Storage.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.configure(inventory, $Farm/Player)
	farm_hint.configure($HUD/Inventory, grid, $HUD/Workbench)
	editor.configure($Farm/Player)
	editor.mode_changed.connect(_update_world_feedback)
	editor.committed.connect(_save_game)
	editor.committed.connect($Farm/FarmView.schedule_cover_refresh.bind(true))
	$HUD/Inventory/%EditButton.pressed.connect(_toggle_editor)
	$HUD/Inventory/FieldHUD.item_rect_changed.connect(_layout_profile)
	_layout_profile()
	$HUD/Inventory.panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Inventory.skills_panel.visibility_changed.connect(_update_farm_hud)
	$HUD/Workbench.configure(inventory, $Farm/Player)
	$HUD/Workbench.visibility_changed.connect(_update_farm_hud)
	inventory.progression.level_up.connect(_show_level)

	$HUD/SeedShop.configure(inventory, $Farm/Player, $FirstGreeting.shop_order, calendar)
	$HUD/SeedShop.first_order_accepted.connect(_on_first_order_accepted)
	$HUD/SeedShop.first_order_declined.connect(func(): _record_choice("first_order", "decline"))
	$HUD/SeedShop.sale_settled.connect(_save_game)
	$HUD/SeedShop.bargain_replied.connect(_on_bargain_replied)
	$HUD/SeedShop.order_filled.connect(_on_shop_order_filled)
	$HUD/CabinRoom.exit_requested.connect(_exit_cabin.bind($HUD/CabinRoom))
	$HUD/CabinRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/GrandmotherRoom.talk_requested.connect(_meet_sundeok)
	$HUD/GrandmotherRoom.exit_requested.connect(_exit_cabin.bind($HUD/GrandmotherRoom))
	$HUD/GrandmotherRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/CoupleRoom.exit_requested.connect(_exit_cabin.bind($HUD/CoupleRoom))
	$HUD/CoupleRoom.talk_requested.connect(_meet_couple)
	$HUD/CoupleRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/WoodyRoom.exit_requested.connect(_exit_cabin.bind($HUD/WoodyRoom))
	$HUD/WoodyRoom.talk_requested.connect(_meet_woody)
	$HUD/WoodyRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/ShopRoom.talk_requested.connect(_meet_shopkeeper)
	$HUD/ShopRoom.inventory_requested.connect(_open_shop_inventory)
	festivals.setup(calendar, inventory)
	add_child(spring_sites)
	spring_sites.setup(self, festivals)
	$SpringPanel.setup(self, festivals, spring_sites)
	$HUD/ShopRoom.festival_use = _use_shop_festival
	$HUD/ShopRoom.board_requested.connect(_open_request_board)
	$HUD/ShopRoom/Layout/BoardSign.pressed.connect(_open_request_board)
	life.setup(affinity, calendar, inventory, saved.get("resident_life", {}))
	life.affection.connect(_show_affinity)
	$FirstGreeting.life = life
	$HUD/SeedShop.life = life
	$HUD/SeedShop.visited = affinity.answered("new_regular") or requests.unlocked() or affinity.days("shopkeeper", "talk") > 0
	grid.meal_stage_changed.connect(life.meal_ready)
	requests.delivered.connect(_on_board_delivery)
	poppy.marked.connect(life.news.bind("sundeok.mark"))
	poppy.strolled.connect(life.news.bind("sundeok.walk"))
	$RequestBoard.configure(requests, $HUD/SeedShop)
	$RequestBoard.visibility_changed.connect(_on_board_visibility_changed)
	$RequestBoard.committed.connect(_save_game)
	requests.changed.connect(_update_headman_marker)
	inventory.request_rewards_changed.connect(_refresh_board)
	inventory.progression.level_up.connect(_refresh_board.unbind(2))
	_refresh_board()
	$HUD/ShopRoom.exit_requested.connect(_exit_shop)
	$HUD/ShopRoom.visibility_changed.connect(_update_farm_hud)
	$HUD/SeedShop.conversation_closed.connect(_resume_shop_visit)
	$HUD/SeedShop.visibility_changed.connect(_update_shop_marker)
	$HUD/ShopRoom.visibility_changed.connect(_update_shop_marker)
	$FirstGreeting.shop_page_changed.connect(_update_shop_marker)
	$HUD/SeedShop.visibility_changed.connect(_update_farm_hud)
	$HUD/Controls/Popup.visibility_changed.connect(_update_world_feedback)
	if _web_session:
		$HUD/Controls.show_web_notice()
	else:
		$HUD/Controls.save_and_exit_requested.connect(_save_and_exit)
		$HUD/Controls.save_and_title_requested.connect(_save_and_exit.bind(true))
	var intro: int = saved.get("first_greeting", Greeting.Phase.APPROACH if fresh_farm else Greeting.Phase.DONE)
	$FirstGreeting.met_at_tent = affinity.answered("small_home")
	# 답변은 대화 중에 저장된다. 귀가 중인 방문까지 끝나야 주문을 열 수 있다.
	$FirstGreeting.shopkeeper_returned = affinity.answered("new_regular") and not saved.has("new_regular")
	$Farm/SmallHome.answered.connect(_on_tent_answer)
	$Farm/SmallHome.finished.connect(_finish_small_home)
	$Farm/NewRegular.setup($Farm/FarmView.shopkeeper, $StructurePlacement/Residents, $FirstGreeting)
	$Farm/NewRegular.started.connect(_begin_new_regular)
	$Farm/NewRegular.answered.connect(_answer_new_regular)
	$Farm/NewRegular.finished.connect(_finish_new_regular)
	$Farm/NewRegular.door_changed.connect($Farm/FarmView.set_shop_door_open)
	$Farm/NewRegular.arrived.connect(_regular_arrived)
	$FirstGreeting.player_name = saved.get("player_name", "")
	$FirstGreeting.has_house = grid.headman_lot.has_area()
	$FirstGreeting.has_woody = grid.woody_lot.has_area()
	$FirstGreeting.farm_grid = grid
	$FirstGreeting.woody = saved.get("woody_lesson", Greeting.Woody.NONE)
	var guest = $Farm/SmallHome/Woody.duplicate()
	# 복제본도 _ready에서 걷기와 대기 자세를 만든다. 원본의 런타임 자세가 겹치지 않게 한다.
	for child in guest.get_children():
		if child.owner == null:
			child.free()
	guest.name = "WoodyGuest"
	guest.scale = Vector2.ONE * 0.5 * grid.tile_size / 32.0
	$Farm.add_child(guest)
	# 방문용 우디를 복제한 후 야외에서 쓰는 본체에만 그림자를 연결한다.
	for resident in [$Farm/Headman/Art/Body, $Farm/SmallHome/Woody, guest]:
		resident.enable_sun_shadow()
	GroundShadow.cast_sun($Farm/SmallHome/Build, true)
	GroundShadow.cast_sun($Farm/Sundeok, true)
	$FirstGreeting.visits.setup($Farm/Player, $FirstGreeting, guest, affinity, saved.get("woody_visits", {}))
	$FirstGreeting.visits.started.connect(_start_woody_visit)
	$FirstGreeting.visits.finished.connect(_finish_woody_visit)
	$FirstGreeting.woody_changed.connect(_save_game)
	$FirstGreeting.woody_visit_finished.connect(_close_woody_conversation)
	$FirstGreeting.kimjang = saved.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
	if saved.has("shop_intro"):
		$FirstGreeting.shop_intro = saved.shop_intro
		$FirstGreeting.shop_order.accepted = $FirstGreeting.shop_intro == Greeting.ShopIntro.DONE
		$FirstGreeting.shop_order.declined = not $FirstGreeting.shop_order.accepted and saved.get("shop_order_declined") == true
	# 구버전에서 목재를 건넸지만 아직 사례를 받지 못한 경우만 정산한다.
	if saved.get("shop_wood_request") == 4 and inventory.paid_request_amount("shop_wood_order") == 0:
		var amount := preload("res://config/request_rewards.gd").delivery_price(inventory.catalog.wood.sell_price * 5)
		inventory.credit_request_rewards({"shop_wood_order": amount} as Dictionary[String, int])
	$FirstGreeting.shop_page_changed.connect(_save_game)
	# 옛 비료 수업까지 진행한 저장의 우디 만남 기록을 보존한다.
	if saved.get("fertilizer_lesson", 0) != Greeting.Lesson.NONE and $FirstGreeting.woody == Greeting.Woody.NONE:
		$FirstGreeting.woody = Greeting.Woody.INTRODUCED
	if saved.has("headman_remarks"):
		$FirstGreeting.headman_remarks.assign(saved.headman_remarks)
	elif not saved.is_empty():
		# 성과 반응이 생기기 전의 저장은 이미 이룬 성과를 이야기한 것으로 보고 평소 대화부터 시작한다.
		$FirstGreeting.headman_remarks = $FirstGreeting.achieved_remarks(inventory)
	$FirstGreeting.kimjang_changed.connect(_on_kimjang_changed)
	$FirstGreeting.visit_finished.connect(_close_headman_conversation)
	$FirstGreeting/Interior.talk_requested.connect(_meet_headman.bind(true))
	$FirstGreeting/Interior.exit_requested.connect(_exit_headman_house)
	$HouseEntry.finished.connect($FirstGreeting.finish_house_transition)
	var visitor: ResidentVisit = $Farm/Headman/Visit
	var meeting := Greeting.headman_foot(grid)
	# 예전 저장에서 밭 입구에서 시작한 인사는 그 자리에서 이어간다.
	_hall_intro = intro != Greeting.Phase.DONE and intro < Greeting.Phase.GUIDE and grid.village_hall.lot.has_area() and (
			fresh_farm or grid.village_hall.yard.has_point($Farm/Player.position))
	_update_sundeok_location(true)
	if _hall_intro:
		meeting = Greeting.hall_foot(grid) + HALL_HEADMAN_OFFSET * grid.tile_size
		if fresh_farm:
			_opening_time = 0.0
	var door: Vector2 = grid.headman_door if grid.headman_lot.has_area() else meeting + Vector2.LEFT * grid.tile_size * 3
	$Farm/Headman.threshold_travel = 6.0 * grid.headman_house_scale
	visitor.configure($Farm/Headman, $StructurePlacement/Residents, door, meeting, grid.village_paths.headman)
	$Farm/Headman.scale = Vector2.ONE * grid.tile_size / 32.0
	visitor.arrived.connect($FirstGreeting.visitor_arrived)
	visitor.arrived.connect(func(_place): _update_headman_marker())
	visitor.door_changed.connect($Farm/FarmView.set_headman_door_open)
	var journey: Dictionary = journeys.Headman if journeys.get("Headman") is Dictionary else {}
	if intro != Greeting.Phase.DONE:
		$FirstGreeting.name_field.text = saved.get("name_draft", "")
		$FirstGreeting.gift_settings = settings.inventory_settings
		$FirstGreeting.gift_received.connect(_give_intro_gift)
		$FirstGreeting.intro_answered.connect(_save_game)
		$HUD.hide()
		$FirstGreeting.finished.connect(_finish_first_greeting, CONNECT_ONE_SHOT)
		if intro >= Greeting.Phase.FARM or intro in [Greeting.Phase.WORKBENCH_GIFT, Greeting.Phase.SEED_GIFT, Greeting.Phase.FIRST_CROP]:
			if resident_feet.has("Headman"):
				journey = {"foot": resident_feet.Headman}
		$FirstGreeting.begin($Farm/Player, $Farm/Headman, intro, journey, _hall_intro)
		_update_world_feedback()
	elif get_tree().current_scene == self:
		if not grid.headman_lot.has_area() or (journey.is_empty() and $FirstGreeting.woody == Greeting.Woody.NONE):
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
		elif journey.get("place") == ResidentVisit.Place.TO_HOME:
			visitor.wait_at_field(resident_feet.get("Headman", meeting))
			visitor.mission_given(ResidentVisit.Report.AT_HOME)
			visitor.restore_journey(journey)
		else:
			visitor.wait_at_home()
	poppy.setup(grid, calendar, $FirstGreeting, $StructurePlacement/Residents, affinity, saved.get("poppy", {}))
	poppy.started.connect(_start_poppy)
	poppy.finished.connect(_finish_poppy)
	poppy.speech.connect(_poppy_speech)
	poppy.gift_given.connect(_save_game)
	poppy.completed.connect(_complete_poppy)
	for panel in request_panels:
		panel.configure($FirstGreeting, inventory, grid)
		panel.track_board(requests)
		panel.track_poppy(poppy)
		panel.fold_requested.connect(_set_requests_folded)
	inventory.changed.connect(_settle_request_rewards)
	grid.workbench_placed.connect(_update_headman_marker)
	inventory.changed.connect(_update_headman_marker)
	$FirstGreeting.kimjang_changed.connect(_update_headman_marker)
	$FirstGreeting.woody_changed.connect(_update_headman_marker)
	inventory.progression.changed.connect(_update_headman_marker)
	$FirstGreeting.visibility_changed.connect(_update_headman_marker)
	$FirstGreeting/Dialogue.visibility_changed.connect(_update_headman_marker)
	_update_headman_marker()
	_set_starting_zoom()
	if intro != Greeting.Phase.DONE and grid.cabin_lot.has_area() and grid.woody_lot.has_area():
		$Farm/FarmView/StarterCabin.hide()
	elif saved.has("small_home"):
		_begin_small_home(saved.small_home)
	elif intro == Greeting.Phase.DONE and (saved.has("new_regular") or not $FirstGreeting.shop_order.accepted):
		$Farm/NewRegular.restore_event(saved.get("new_regular", {}), affinity.answer_for("new_regular"))
		$StructurePlacement.shopkeeper_away = $Farm/NewRegular.active() or $Farm/NewRegular.place == ResidentVisit.Place.TO_HOME
	get_viewport().size_changed.connect(_follow_player)
	_follow_player()
	if grid.size != grid.home.size:
		var reserved := {}
		if not saved.is_empty():
			reserved[grid.cell_at(saved.position)] = true
			for entry in saved.forage.active:
				reserved[Vector2i(entry.cell[0], entry.cell[1])] = true
		$Farm/WorldStream.configure(grid, $Farm/FarmView, reserved)
	_sync_forage_term()
	requests.changed.connect(_sync_forage_term)
	$Farm/Forage.configure(grid, $Farm/FarmView, $Farm/WorldStream, $Farm/Player, inventory.catalog, saved.get("forage", {}))
	$Farm.add_child(common_site)
	common_site.setup(self)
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

func _on_kimjang_changed() -> void:
	if $FirstGreeting.kimjang == Greeting.Kimjang.DELIVERED:
		life.news("headman.kimjang")
		_show_affinity(affinity.complete_delivery("kimjang"))
	_settle_request_rewards(false)
	_save_game()

func _on_bargain_replied(answer: String, first_delivery: bool) -> void:
	# 첫 납품 직후 바로 답해도 납품 하트와 답변 효과가 겹치지 않게 한다.
	if is_instance_valid(_shop_feedback):
		_shop_feedback.queue_free()
	life.reply(answer)
	_show_affinity(affinity.reply_to_bargain(answer, calendar.elapsed_days, first_delivery))
	_save_game()

func _on_shop_order_filled(amount_paid: int) -> void:
	if amount_paid <= 0:
		return
	life.news("shopkeeper.first")
	_show_affinity(affinity.complete_delivery("first_order"))
	_save_game()
	_show_request_payment(amount_paid)

func _show_request_payment(amount_paid: int) -> void:
	$RequestPayment/RewardSound.play()
	$RequestPayment/Receipt/Amount.text = tr("이벤트 보상 +%d원") % amount_paid
	$RequestPayment/Receipt.show()
	$RequestPayment/Timer.start()


func _record_choice(event: String, answer: String) -> void:
	var changes := affinity.choose(event, answer)
	if event == "house_offer":
		$HUD/WoodyRoom.blueprint.show()
	if event in ["arrival_reason", "farm_impression"]:
		# 프롤로그는 호감도 연출 없이 답변과 대화 단계를 함께 저장한다.
		return
	_show_affinity(changes)
	# 수락 시에는 목표와 함께 저장한다.
	if answer == "decline" or event in ["couple_dinner", "block_reply", "fire_reply", "poppy", "house_offer", "house_done"]:
		_save_game()

func _show_affinity(changes: Dictionary) -> void:
	for resident in changes:
		var change: int = changes[resident]
		var anchor: CanvasItem
		match resident:
			"sundeok":
				if $HUD/GrandmotherRoom.visible:
					$AffinityFeedback.react($HUD/GrandmotherRoom.host, Vector2(0, -38), change)
					continue
				anchor = $Farm/Sundeok/SpeechAnchor
			"headman":
				anchor = $FirstGreeting/Interior.request_marker if $FirstGreeting/Interior.visible else $Farm/Headman/RequestMarker
			"woody":
				if $FirstGreeting.visits.active():
					$AffinityFeedback.react($FirstGreeting.visits.actor, Vector2(0, -90), change)
					continue
				anchor = $HUD/WoodyRoom.request_marker if $HUD/WoodyRoom.visible else $Farm/FarmView/Woody/RequestMarker
			"shopkeeper":
				var shop = $HUD/SeedShop
				if shop.page in [shop.Page.BARGAIN_REPLY, shop.Page.BARGAIN_FEEDBACK]:
					var portrait: Control = shop.get_node("%Portrait")
					_shop_feedback = $AffinityFeedback.react(portrait, Vector2(portrait.size.x * 0.5, 0), change)
					continue
				anchor = $HUD/ShopRoom.request_marker
			"seongho", "eunju":
				var left: bool = resident == "seongho"
				if $HUD/CoupleRoom.visible:
					$AffinityFeedback.react($HUD/CoupleRoom.couple, Vector2(-12 if left else 12, -42), change)
				elif grid.couple_home.outside() and not $HUD/ShopRoom.visible:
					var home = grid.couple_home
					var foot: Vector2 = home.resident_feet()[0 if left else 1]
					$AffinityFeedback.react($Farm, foot + Vector2.UP * 40 * home.pixel, change)
				continue
			_:
				continue
		$AffinityFeedback.react(anchor, Vector2.ZERO, change)

func _on_first_order_accepted(answer: String) -> void:
	_record_choice("first_order", answer)
	$FirstGreeting.shop_intro = Greeting.ShopIntro.DONE
	$FirstGreeting.shop_page_changed.emit()

func _update_headman_marker() -> void:
	_update_shop_marker()
	var board_ready := requests.ready_for(["headman"]) >= 0
	var ready: bool = not $FirstGreeting.visible and (board_ready or $FirstGreeting.is_request_ready(inventory))
	var place: int = $Farm/Headman/Visit.place
	$Farm/Headman/RequestMarker.visible = ready and place == ResidentVisit.Place.FARM
	var room = $FirstGreeting/Interior
	room.request_marker.visible = room.visible and not $FirstGreeting/Dialogue.visible and (board_ready or $FirstGreeting.can_report_request(inventory))
	var woody_news: bool = not $FirstGreeting.visible and (requests.ready_for(["woody"]) >= 0 or $FirstGreeting.woody_has_news(inventory))
	$Farm/FarmView.show_woody_marker(woody_news)
	$HUD/WoodyRoom.request_marker.visible = woody_news

func _update_shop_marker() -> void:
	var room = $HUD/ShopRoom
	var order = $FirstGreeting.shop_order
	var deliver_crop: bool = order.ready_to_deliver(inventory) or requests.ready_for(["shop"]) >= 0
	room.request_marker.visible = room.visible and not $HUD/SeedShop.visible and (deliver_crop \
		or $FirstGreeting.can_offer_shop_order(inventory))

func _give_intro_gift(id: String) -> void:
	# 구버전의 진행 중 저장에는 두 선물이 이미 들어 있다.
	var initial: Resource = settings.inventory_settings
	var missing: int = initial.initial_quantities[id] - inventory.quantity(id)
	if missing > 0:
		inventory.grant_reward(id, missing)
		inventory.assign_slot(initial.initial_slots.find(id), id)

func _finish_first_greeting() -> void:
	if grid.headman_lot.has_area():
		$Farm/Headman/Visit.mission_given(ResidentVisit.Report.AT_HOME)
	if grid.cabin_lot.has_area() and grid.woody_lot.has_area() and not affinity.answered("small_home"):
		_begin_small_home({})
		_save_game()
	else:
		_finish_small_home()

func _begin_small_home(saved: Dictionary) -> void:
	$HUD.hide()
	$Farm/FarmView/Woody.hide()
	$Farm/SmallHome.begin($FirstGreeting, $Farm/Player, $Farm/FarmView/StarterCabin, saved, affinity.answer_for("small_home"))

func _on_tent_answer(answer: String) -> void:
	var changes := affinity.choose("small_home", answer)
	$FirstGreeting.met_at_tent = true
	$AffinityFeedback.react($Farm/SmallHome/Woody, Vector2(0, -90), changes.get("woody", 0))
	_save_game()

func _begin_new_regular() -> void:
	$StructurePlacement.shopkeeper_away = true
	_clear_resident_ambient()
	_clear_couple_ambient()
	$HUD.hide()
	_update_world_feedback()

func _answer_new_regular(answer: String) -> void:
	var changes := affinity.choose("new_regular", answer)
	$AffinityFeedback.react($Farm/FarmView.shopkeeper, Vector2(0, -72), changes.get("shopkeeper", 0))
	_save_game()

func _finish_new_regular() -> void:
	$Farm/Player.finish_dialogue()
	$HUD.show()
	_update_farm_hud()
	_save_game()

func _regular_arrived(place: int) -> void:
	if place == ResidentVisit.Place.HOME:
		_visit_gap_remaining = RESIDENT_VISIT_GAP
		$StructurePlacement.shopkeeper_away = false
		$FirstGreeting.shopkeeper_returned = true
		$FirstGreeting.shop_page_changed.emit()

func _start_woody_visit() -> void:
	_clear_resident_ambient()
	_clear_couple_ambient()
	$Farm/FarmView/Woody.hide()
	$HUD.hide()
	_update_world_feedback()

func _finish_woody_visit() -> void:
	$Farm/Camera2D.zoom = _playing_zoom
	_visit_gap_remaining = RESIDENT_VISIT_GAP
	_update_woody_location()
	$Farm/Player.finish_dialogue()
	$HUD.show()
	_update_farm_hud()
	_update_headman_marker()
	_save_game()

func _finish_small_home() -> void:
	if $FirstGreeting.met_at_tent:
		_visit_gap_remaining = RESIDENT_VISIT_GAP
		$FirstGreeting.visits.after_tent()
	if affinity.answered("small_home") and not affinity.answered("new_regular"):
		$Farm/NewRegular.schedule()
	if grid.woody_lot.has_area():
		$Farm/FarmView/Woody.visible = not grid.woody_indoors
	$Farm/Camera2D.zoom = _playing_zoom
	_settle_request_rewards(false)
	_close_headman_conversation()

func _close_headman_conversation() -> void:
	var visitor: ResidentVisit = $Farm/Headman/Visit
	if visitor.place == ResidentVisit.Place.FARM and grid.headman_lot.has_area():
		visitor.mission_given(ResidentVisit.Report.AT_HOME)
		_update_headman_marker()
	$Farm/Player.finish_dialogue()
	$HUD.show()
	_update_farm_hud()
	_save_game()

func _on_board_visibility_changed() -> void:
	var opened: bool = $RequestBoard.visible
	$HUD/ShopRoom.set_board_open(opened)
	$SeasonMusic.process_mode = Node.PROCESS_MODE_ALWAYS if opened else Node.PROCESS_MODE_INHERIT
	if _board_music_fade:
		_board_music_fade.kill()
	_board_music_fade = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var target := db_to_linear(BOARD_MUSIC_DB) if opened else 1.0
	_board_music_fade.tween_method(_set_board_music_gain, _board_music_gain, target, 0.2)

func _set_board_music_gain(gain: float) -> void:
	_board_music_gain = gain
	_update_season_music(calendar.season_id)

func _update_season_music(season_id: String) -> void:
	var music: AudioStreamPlayer = $SeasonMusic
	var track: AudioStream = SEASON_MUSIC.get(season_id, DEFAULT_MUSIC)
	var gain := _music_gain * _board_music_gain
	if $FirstGreeting/Interior.is_visible_in_tree():
		track = HEADMAN_MUSIC
	elif $HUD/WoodyRoom.is_visible_in_tree():
		track = WOODY_MUSIC
	else:
		var time := calendar.seconds_today
		if time >= calendar.EVENING_START:
			track = EVENING_MUSIC
		var edge := minf(absf(time - calendar.EVENING_START), calendar.DAY_SECONDS - time)
		gain *= smoothstep(0.0, AMBIENCE_FADE_SECONDS, edge)
	if music.volume_linear != gain:
		music.volume_linear = gain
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
	requests.setup(inventory, grid, calendar)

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
		if data.has("new_regular") and not $Farm/NewRegular.valid_state(data.new_regular, data.get("affinity")):
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("small_home") and not $Farm/SmallHome.valid_snapshot(data.small_home):
			if path == save_path:
				damaged_primary = true
			continue
		var energy: Variant = data.get("stamina", Stamina.MAXIMUM)
		if not (energy is int or energy is float) or not is_finite(energy) or energy < 0 or energy > Stamina.MAXIMUM:
			if path == save_path:
				damaged_primary = true
			continue
		if not data.get("farm") is Dictionary or not data.get("inventory") is Dictionary or not data.get("forage") is Dictionary:
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("first_greeting") and (not data.first_greeting is int or data.first_greeting < Greeting.Phase.DONE or data.first_greeting > Greeting.Phase.HOE_GIFT):
			if path == save_path:
				damaged_primary = true
			continue
		var feast: Variant = data.get("feast_request", Greeting.Feast.NOT_OFFERED)
		if not feast is int or feast not in Greeting.Feast.values():
			if path == save_path:
				damaged_primary = true
			continue
		var relationships: Variant = data.get("affinity", {})
		var met_at_tent: bool = relationships is Dictionary and relationships.get("answers") is Dictionary and relationships.answers.has("small_home")
		var kimjang: Variant = data.get("kimjang_request", Greeting.Kimjang.NOT_OFFERED)
		if not kimjang is int or kimjang not in Greeting.Kimjang.values() or (kimjang != Greeting.Kimjang.NOT_OFFERED and data.get("woody_lesson", 0) == Greeting.Woody.NONE and data.get("fertilizer_lesson", 0) == Greeting.Lesson.NONE and feast != Greeting.Feast.DELIVERED and not met_at_tent):
			if path == save_path:
				damaged_primary = true
			continue
		var shop_intro: Variant = data.get("shop_intro", Greeting.ShopIntro.NOT_STARTED)
		if not shop_intro is int or shop_intro not in Greeting.ShopIntro.values():
			if path == save_path:
				damaged_primary = true
			continue
		# 예전 주문의 계절은 저장 검증에만 쓰고, 미정산 주문은 시금치로 이어 간다.
		if data.has("shop_order_season"):
			var season: Variant = data.shop_order_season
			var selected: bool = shop_intro >= Greeting.ShopIntro.OFFER
			var valid_season: bool = season is String and (
				Inventory.Seasons.SEASONS.any(func(entry): return entry.id == season) if selected else season == "")
			if not data.has("shop_intro") or not valid_season:
				if path == save_path:
					damaged_primary = true
				continue
		if data.has("fertilizer_lesson"):
			var lesson: Variant = data.fertilizer_lesson
			var delivered: bool = feast == Greeting.Feast.DELIVERED
			var started_lesson: bool = lesson is int and lesson > Greeting.Lesson.NONE
			if not lesson is int or lesson not in Greeting.Lesson.values() or (data.has("feast_request") and started_lesson != delivered):
				if path == save_path:
					damaged_primary = true
				continue
		if data.has("woody_visits") and not Greeting.Visits.valid(data.woody_visits):
			if path == save_path:
				damaged_primary = true
			continue
		var woody_lesson: Variant = data.get("woody_lesson", Greeting.Woody.NONE)
		if not woody_lesson is int or woody_lesson not in Greeting.Woody.values():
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
		var intro: int = data.get("first_greeting", Greeting.Phase.DONE)
		var needs_name := intro > Greeting.Phase.NAME and intro != Greeting.Phase.ARRIVAL
		if not name_value is String or not draft is String or (needs_name and name_value.strip_edges().is_empty()):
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
		if grid.bench_bounds.has_area() and progress.history.count("place", grid.BENCH_ITEM) == 0:
			progress.history.record("place", grid.BENCH_ITEM, "legacy")
		if not data.farm.has("first_harvest"):
			grid.events.first_harvest = inventory.progression.history.count("harvest") > 0
		if not data.farm.has("strawberry_planted"):
			var history = inventory.progression.history
			grid.events.strawberry_planted = grid.events.strawberry_planted or history.count("plant", "strawberry") > 0 or history.count("harvest", "strawberry") > 0
		var old_boundary: Variant = data.farm.get("boundary")
		if not old_boundary is Dictionary or not old_boundary.has("posts"):
			grid.clear_legacy_post_conflicts(data.position, data.forage.active)
		var saved_day := floori(data.played / calendar.DAY_SECONDS)
		if grid.house.contract_day > saved_day or (grid.house.finished and grid.house.phase(saved_day) < grid.house.DAYS):
			damaged_primary = damaged_primary or path == save_path
			continue
		grid.house.finished = grid.house.phase(saved_day) == grid.house.DAYS
		tent.upgraded = grid.house.finished
		if not tent.restore(data.get("tent_furniture", []), inventory, settings.inventory_settings.chest_slots) \
				or not ResidentLife.valid(data.get("resident_life", {}), saved_day) \
				or not festivals.restore(data.get("spring_festivals", {}), saved_day) \
				or not affinity.restore(data.get("affinity", {}), saved_day) \
				or not grid.common_field.restore(data.get("common_field", {}), saved_day, affinity):
			if path == save_path:
				damaged_primary = true
			continue
		if data.has("poppy") and not PoppyVisit.valid(data.poppy, saved_day, relationships):
			if path == save_path:
				damaged_primary = true
			continue
		requests.setup(inventory, grid, calendar)
		if data.has("request_board") and not requests.restore(data.request_board, saved_day):
			if path == save_path:
				damaged_primary = true
			continue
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
	var data := {"tent_furniture": tent.snapshot(), "hint_version": 2, "farm_hints": farm_hint.seen, "field_hints": farm_hint.field_seen, "pending_hints": farm_hint.pending,
		"played": calendar.played_seconds, "stamina": $Farm/Player.stamina.current, "position": $Farm/Player.standing_position,
		"facing": $Farm/Player.standing_facing, "inventory": inventory.snapshot(),
		"farm": grid.snapshot(), "forage": $Farm/Forage.snapshot(),
		"npc_positions": $StructurePlacement/Residents.snapshot()}
	if $Farm/SmallHome.active():
		data["small_home"] = $Farm/SmallHome.snapshot()
	elif $Farm/NewRegular.step != $Farm/NewRegular.Step.OFF:
		data["new_regular"] = $Farm/NewRegular.event_state()
	if _visit_gap_remaining > 0.0:
		data["visit_gap_remaining"] = _visit_gap_remaining
	if grid.couple_home.expecting_guest:
		data["dinner_pending"] = true
		if $FirstGreeting.dinner_gift_planned:
			data["dinner_gift_planned"] = true
	if _couple_dialogue.met:
		data["couple_met"] = true
	elif grid.couple_home.visit_progress() > 0.0:
		data["couple_visit"] = grid.couple_home.visit_progress()
	var headman_visit: ResidentVisit = $Farm/Headman/Visit
	if headman_visit.place != ResidentVisit.Place.FARM or $FirstGreeting.phase == Greeting.Phase.GUIDE:
		data["resident_visits"] = {"Headman": headman_visit.snapshot()}
	data["shop_intro"] = $FirstGreeting.shop_intro
	if requests.day >= 0:
		data["request_board"] = requests.snapshot()
	if $FirstGreeting.shop_order.declined:
		data["shop_order_declined"] = true
	if grid.common_field.started:
		data["common_field"] = grid.common_field.snapshot()
	data["affinity"] = affinity.snapshot()
	data["resident_life"] = life.snapshot()
	data["spring_festivals"] = festivals.snapshot()
	if poppy.last_day >= 0:
		data["poppy"] = poppy.snapshot()
	if $FirstGreeting.met_at_tent or $FirstGreeting.woody >= Greeting.Woody.MET:
		data["woody_visits"] = $FirstGreeting.visits.snapshot()
	data["headman_remarks"] = $FirstGreeting.headman_remarks.duplicate()
	if $FirstGreeting.kimjang != Greeting.Kimjang.NOT_OFFERED:
		data["kimjang_request"] = $FirstGreeting.kimjang
	if $FirstGreeting.woody != Greeting.Woody.NONE:
		data["woody_lesson"] = $FirstGreeting.woody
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

func _save_and_exit(to_title := false) -> void:
	if _save_game():
		# 씬을 정리할 때 같은 저장본으로 백업까지 회전시키지 않는다.
		_save_enabled = false
		if to_title:
			var tree := get_tree()
			var title = load("res://game/title.tscn").instantiate()
			title.save_path = save_path
			title.legacy_calendar_path = legacy_calendar_path
			title.get_node("Controls").settings_path = $HUD/Controls.settings_path
			$HUD/Controls.close_help()
			if tree.change_scene_to_node(title) != OK:
				title.free()
				_save_enabled = true
		else:
			$AudioShutdown.request_quit()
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

func _show_notice(text: String) -> void:
	if not _world_feedback_visible():
		return
	$HUD/Notice.text = text
	$HUD/Notice.show()
	$HUD/Notice/Timer.start()

func _update_farm_hud() -> void:
	var bag = $HUD/Inventory
	if _shop_inventory_open and not (bag.panel.visible or bag.skills_panel.visible):
		_shop_inventory_open = false
		if $HUD/ShopRoom.visible:
			$HUD/ShopRoom.explore()
	var world_visible: bool = not (housing_ui.visible or $HUD/GrandmotherRoom.visible or $HUD/CoupleRoom.visible or $HUD/CabinRoom.visible or $HUD/WoodyRoom.visible or $HUD/ShopRoom.visible or $HUD/Cooking.visible or $HUD/Storage.visible or $HUD/SeedShop.visible or $HUD/Workbench.visible)
	$HUD/ShopRoom/RequestCorner.visible = not $HUD/SeedShop.visible
	bag.visible = world_visible or bag.choosing_gift() or _shop_inventory_open
	$HUD/Inventory/FieldHUD.visible = not (_shop_inventory_open or bag.choosing_gift())
	$HUD/Controls.visible = world_visible and not ($HUD/Inventory.panel.visible or $HUD/Inventory.skills_panel.visible)
	_update_world_feedback()

func _world_feedback_visible() -> bool:
	return $HUD.visible and $HUD/Controls.visible and not $HUD/Controls/Popup.visible

func _layout_profile() -> void:
	var field: Control = $HUD/Inventory/FieldHUD
	$HUD/Stamina.scale = field.scale
	$HUD/Stamina.global_position = (field.global_position + Vector2(8, 8) * field.scale).round()
	field.get_node("RequestCorner").offset_top = 8 + $HUD/Stamina.size.y + 4

func _update_placement_overlay(first_bench := false) -> void:
	var moving: bool = editor.is_visible_in_tree() and editor.step == editor.Step.MOVE
	var active: bool = _world_feedback_visible() and (moving or $HUD/Inventory/%PlacementPanel.is_visible_in_tree())
	$Farm/PlacementGround/Grid.visible = active
	$Farm/PlacementGround/Grid.modulate.a = 0.22 if moving else 1.0
	$HUD/Inventory/%PlacementOverlay.visible = active and not moving
	var hint: Label = $HUD/Inventory/%PlacementOverlay/WorkbenchHint
	hint.visible = active and first_bench
	if hint.visible:
		# 첫 납품 의뢰를 받은 뒤에 설치해도 왼쪽 의뢰 목록을 가리지 않는다.
		var width: float = hint.get_parent().size.x
		var left := (width - 336) * 0.5
		if active_request.is_visible_in_tree():
			left = maxf(left, active_request.get_parent().get_rect().end.x + 6)
		hint.position.x = floorf(left)
		hint.size = Vector2(minf(336, width - left - 8), 0)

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
	$HUD/Stamina.visible = in_field or $HUD/CabinRoom.visible
	$HUD/Position.visible = in_field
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
	if event.is_action_pressed("cancel_work") and field_view.release():
		get_viewport().set_input_as_handled()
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

func _use_shop_festival(event: InputEvent) -> bool:
	if $HouseEntry.mask.visible or $HUD/SeedShop.visible or $RequestBoard.visible or get_tree().paused:
		return false
	if not spring_sites.shop_hit(event, $HUD/ShopRoom.guest.position):
		return false
	$SpringPanel.open("shop")
	return true

func _unhandled_input(event: InputEvent) -> void:
	var player = $Farm/Player
	if not _world_feedback_visible() or player.menu_or_dialogue_open or event.is_echo():
		return
	if editor.visible and editor.step == editor.Step.MOVE and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		editor.rotate()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and (event.keycode == KEY_E or event.physical_keycode == KEY_E) and field_view.use(event.shift_pressed):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("rest_on_ground") and not editor.visible:
		if player.on_ground:
			player.stand_up()
		elif not player.sit_on_ground():
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("rest_by_fire") and not editor.visible:
		if player.by_fire:
			player.stand_up()
		elif player.sit_by_fire():
			_show_notice(tr("모닥불 옆에서 휴식 중 · Space로 일어나기"))
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_tool") and (player.is_seated or player.can_sit_on_bench()):
		if player.is_seated:
			player.stand_up()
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
			editor.field_use(clicked)
		get_viewport().set_input_as_handled()
		return
	if not player.is_moving and not player.interaction_blocked and not player.placement.active() and not $HouseEntry.mask.visible:
		if not confirm_placement and common_site.interact(event):
			get_viewport().set_input_as_handled()
			return
		var festival_target := spring_sites.field_target(event, player.position, talk_to)
		if not festival_target.is_empty():
			$SpringPanel.open(festival_target)
			get_viewport().set_input_as_handled()
			return
	if not clicked and not confirm_placement and not talk and (field_view.collect_kiln() or work.try_pull_weed()):
		get_viewport().set_input_as_handled()
		return
	work.update_target()
	if confirm_placement and work.field_action != &"place":
		return
	match talk_to if talk else work.field_action:
		&"place": player.placement.confirm()
		&"storage":
			var cell: Vector2i = work.selected_cell
			if inventory.selected_id().is_empty() and (grid.campfires.get(cell, 0.0) > 0.0 or grid.meals.has(cell)):
				$HUD/Cooking.open(cell)
			else:
				$Farm/Chests.interact(cell)
		&"bench": $HUD/Workbench.open()
		&"cabin", &"woody_home", &"couple_home", &"grandmother_home", &"shop", &"headman_home":
			_enter_door(work.field_action)
		&"headman": _meet_headman(false)
		&"woody": _meet_woody()
		&"couple": _meet_couple()
		&"sundeok": _meet_sundeok()
		&"work": work.try_start()
	get_viewport().set_input_as_handled()

func _enter_door(door: StringName) -> void:
	var player = $Farm/Player
	if not _world_feedback_visible() or player.interaction_blocked or editor.visible or $HouseEntry.mask.visible:
		return
	if door == &"shop":
		_enter_shop()
		return
	player.greeting_open = true
	if door == &"headman_home":
		$HouseEntry.play(_open_headman_conversation.bind(true), Callable(), true)
	elif door == &"couple_home" and _can_start_dinner():
		_begin_dinner_visit()
	else:
		var room = {&"cabin": $HUD/CabinRoom, &"woody_home": $HUD/WoodyRoom, &"couple_home": $HUD/CoupleRoom, &"grandmother_home": $HUD/GrandmotherRoom}[door]
		$HouseEntry.play(room.enter, room.explore, _uses_resident_door(room))

func _uses_resident_door(room: Control) -> bool:
	return room == $HUD/WoodyRoom or room == $HUD/CoupleRoom

func _exit_cabin(room: Control) -> void:
	$HouseEntry.play(_return_from_cabin.bind(room), $Farm/Player.finish_dialogue, _uses_resident_door(room))

func _return_from_cabin(room: Control) -> void:
	if room == $HUD/CabinRoom:
		tent.upgraded = grid.house.finished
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

func _sync_forage_term() -> void:
	inventory.term_index = calendar.term_index
	# 개편 전 수락한 의뢰에 한해 기한까지 부족한 품목 한 자리를 보장한다.
	var orders: Array[String] = []
	for card in requests.cards:
		if card.get("until", 0) <= calendar.elapsed_days:
			continue
		var item: Resource = inventory.catalog[card.id]
		if item is ForageItem and not item.season.is_empty() and item.count_for_term(calendar.term_index) == 0 and requests.available(card) < card.qty:
			orders.append(card.id)
	$Farm/Forage.set_term(calendar.term_index, orders)

func _refresh_board() -> void:
	$HUD/ShopRoom/Layout/BoardSign.visible = requests.unlocked()
	requests.refresh()

func _open_shop_inventory() -> void:
	if $HouseEntry.mask.visible or $HUD/SeedShop.visible or $RequestBoard.visible:
		return
	_shop_inventory_open = true
	$HUD/ShopRoom.stop_walking()
	$HUD/Inventory.set_inventory_open(true)
	_update_farm_hud()

func _open_request_board() -> void:
	if $HUD/ShopRoom.is_visible_in_tree() and $HUD/ShopRoom.is_physics_processing() and not $HouseEntry.mask.visible:
		_clear_resident_ambient()
		$RequestBoard.open()

func _meet_shopkeeper() -> void:
	$RequestBoard.meet(["shop"], _talk_at_shop_counter)

func _open_workshop() -> void:
	_clear_resident_ambient()
	$HUD/WoodyRoom.stop_walking()
	$HUD/SeedShop.open_workshop(affinity.answered("house_offer") and not grid.house.started())

func _meet_woody() -> void:
	$RequestBoard.meet(["woody"], _woody_menu)

func _woody_menu() -> void:
	if affinity.answered("house_offer") and not grid.house.started():
		_open_plans(true)
	elif grid.woody_building:
		_start_woody_visit()
		$Farm/FarmView/Woody.show()
		$Farm/Player.greeting_open = true
		var line := "기초부터 튼튼하게 다져야지." if grid.house.contract_day == calendar.elapsed_days else "내일이면 들어가 살 수 있어."
		$FirstGreeting.guest_dialogue("우디", $FirstGreeting.woody_portrait(Greeting.WoodyMood.HAPPY), PackedStringArray([line]), _finish_woody_visit)
	else:
		_open_woody_conversation()

func _open_plans(with_talk := false) -> void:
	if not affinity.answered("house_offer") or grid.house.started() or housing_ui.visible:
		return
	_clear_resident_ambient()
	$Farm/Player.greeting_open = true
	$HUD/WoodyRoom.stop_walking()
	housing_ui.open($Farm/Player, $Farm/FarmView.art, calendar, $FirstGreeting.ui_scale, with_talk)
	_update_farm_hud()

func _close_plans() -> void:
	if $HUD/WoodyRoom.visible:
		$HUD/WoodyRoom.explore()
	else:
		$Farm/Player.finish_dialogue()
	_update_farm_hud()

func _begin_house() -> void:
	$HUD/WoodyRoom.blueprint.hide()
	$Farm/FarmView.show_construction(0)
	_save_game()

func _house_visit() -> String:
	if not grid.cabin_lot.has_area() or not grid.woody_lot.has_area() or not _can_start_visit():
		return ""
	if $Farm/Player.position.distance_to(grid.cabin_door) > grid.tile_size * 6:
		return ""
	if grid.house.finished and not affinity.answered("house_done"):
		return "house_done"
	if not affinity.answered("house_offer") and not grid.house.started() and calendar.elapsed_days >= 6 and inventory.sale_income >= 1000 and requests.unlocked():
		if not calendar.evening_or_night and (weather == null or weather.id in [&"clear", &"rain"]):
			return "house_offer"
	return ""

func _advance_house(delta: float) -> void:
	if not grid.house.started():
		return
	if grid.house.finished:
		grid.house.kitchen.advance_campfires(delta)
		return
	var phase: int = grid.house.phase(calendar.elapsed_days)
	if phase == grid.house.DAYS:
		grid.house.finished = true
		# 실내에서 날짜가 바뀌면 퇴실까지 현재 배치 좌표와 휴식 자세를 유지한다.
		if not $HUD/CabinRoom.visible:
			tent.upgraded = true
		grid.cabin_moved.emit()
		$Farm/FarmView.show_construction(phase)
		_save_game()
	elif phase == 1:
		$Farm/FarmView.show_construction(phase)
	var shift := not calendar.evening_or_night
	var working: bool = shift and not grid.house.finished and not grid.woody_indoors and (weather == null or weather.id == &"clear")
	if grid.woody_building != working and not $FirstGreeting.talking_to_woody:
		grid.woody_building = working
		if working:
			$Farm/FarmView/Woody.equip_hammer($Farm/SmallHome)
		$Farm/FarmView.set_builder(working)

func _meet_couple() -> void:
	if _can_start_dinner():
		_open_couple_conversation()
	else:
		$RequestBoard.meet(["eunju", "seongho"], _open_couple_conversation)

func _meet_headman(at_home: bool) -> void:
	$RequestBoard.meet(["headman"], _open_headman_conversation.bind(at_home))

func _talk_at_shop_counter() -> void:
	_clear_resident_ambient()
	$HUD/ShopRoom.face_host()
	$HUD/SeedShop._enter($FirstGreeting.player_name, $FirstGreeting.can_offer_shop_order(inventory))

func _resume_shop_visit() -> void:
	$HUD/ShopRoom.host.stop_talking()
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
	$Farm/Player.greeting_open = true
	$HUD.hide()
	var board_ready := at_home and requests.ready_for(["headman"]) >= 0
	$FirstGreeting.visit($Farm/Headman, inventory, at_home, board_ready)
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
	$HouseEntry.play(_return_to_door, Callable(), true)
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

func _start_poppy() -> void:
	farm_hint.dismiss()
	_clear_couple_ambient()
	_clear_resident_ambient()
	$HUD/GrandmotherRoom.set_present(false)
	$HUD.hide()
	_update_world_feedback()

func _poppy_speech(line: String) -> void:
	if line.is_empty():
		$PoppyLines/Bubble.hide()
	else:
		_show_ambient_line($PoppyLines/Bubble, line)

func _finish_poppy(was_event: bool) -> void:
	_update_dog_location(true)
	if not was_event:
		return
	life.news("pair.poppy")
	if poppy.fence_count() >= PoppyVisit.GOAL:
		life.news("sundeok.fence")
	_visit_gap_remaining = RESIDENT_VISIT_GAP
	_update_sundeok_location(true)
	$Farm/Player.finish_dialogue()
	$HUD.show()
	_update_farm_hud()
	_save_game()

func _complete_poppy() -> void:
	life.news("sundeok.fence")
	_show_notice(tr("뽀삐야! 안돼! · 울타리 설치 완료"))
	_save_game.call_deferred()

func _update_sundeok_location(initial := false) -> void:
	if _sundeok_talking:
		return
	var grandma = $Farm/Sundeok
	var room = $HUD/GrandmotherRoom
	var indoors: bool = grid.grandmother_home.lot.has_area() and grandma.stays_home(
		calendar.elapsed_days, weather.id if weather else &"clear", settings.world_seed)
	if not initial and room.host.visible == indoors:
		return
	_clear_resident_ambient()
	if indoors:
		$StructurePlacement/Residents.withdraw(grandma)
	else:
		grandma.settle(grid, $StructurePlacement/Residents)
	room.set_present(indoors)

func _on_board_delivery(host: String, item: String) -> void:
	$RequestPayment/RewardSound.play()
	$RequestBoard.receipt_line = life.deliver(host, item)

func _meet_sundeok() -> void:
	if not _sundeok_talking and not $FirstGreeting.visible:
		$RequestBoard.meet(["sundeok"], _open_sundeok_conversation)

func _open_sundeok_conversation() -> void:
	var room = $HUD/GrandmotherRoom
	if $FirstGreeting.visible or _sundeok_talking:
		return
	var grandma = $Farm/Sundeok
	if room.visible:
		if not room.host.visible:
			return
		room.face_host()
		var speech = preload("res://features/greeting/speech_motion.gd")
		_grandma_motion = speech.begin(room.host, speech.Kind.GRANDMA)
	else:
		if not $StructurePlacement.can_talk_to_sundeok():
			return
		$Farm/Player.greeting_open = true
		$Farm/Player.face_guide(grandma.position)
		grandma.face_farmer($Farm/Player.position)
		$HUD.hide()
	_sundeok_talking = true
	_clear_resident_ambient()
	var line := life.talk("sundeok", room.visible, grid.raining, $Farm/Player.stamina.current <= Stamina.MAXIMUM * 0.2)
	$FirstGreeting.guest_dialogue(grandma.SPEAKER, grandma.PORTRAIT, PackedStringArray(grandma.LINES if line.is_empty() else [line]), _close_sundeok_conversation)
	_update_world_feedback()

func _close_sundeok_conversation() -> void:
	if _grandma_motion != null:
		_grandma_motion.finish()
		_grandma_motion = null
	_sundeok_talking = false
	if $HUD/GrandmotherRoom.visible:
		$HUD/GrandmotherRoom.explore()
	else:
		$Farm/Sundeok.finish_talking()
		$Farm/Player.finish_dialogue()
		$HUD.show()
	_update_sundeok_location()
	_update_farm_hud()
	_save_game()

func _dinner_due() -> bool:
	return not _couple_dialogue.met and calendar.elapsed_days == 0 and calendar.period >= calendar.Period.AFTERNOON

func _can_start_dinner() -> bool:
	return grid.couple_home.expecting_guest and calendar.evening_or_night

func _on_field_action(action: String, _item: String, _detail: String, _amount: int) -> void:
	if action in ["till", "plant", "water", "fertilize", "harvest", "uproot", "expand",
			"gather", "weed_pull", "shake", "chop", "split", "place", "recover", "place_fence", "collect_fence"]:
		_visit_activity_remaining = VISIT_ACTIVITY_SECONDS

func _can_start_visit(resuming := false) -> bool:
	if _visit_gap_remaining > 0.0 or $Farm/NewRegular.step == $Farm/NewRegular.Step.RETURN:
		return false
	return resuming or (_visit_activity_remaining > 0.0 and not $Farm/Player.is_seated)

func _advance_couple(delta: float, free_to_talk: bool, gap_before: float) -> void:
	var home = grid.couple_home
	var player = $Farm/Player
	var today := calendar.seconds_today
	var visit_square: bool = home.wants_village_bench(calendar.elapsed_days, calendar.period, weather != null and weather.id == &"clear")
	var visit_farm: bool = _dinner_due() and $FirstGreeting.phase == Greeting.Phase.DONE
	var can_visit := _can_start_visit(affinity.answered("couple_dinner"))
	# 이미 농장에 온 부부는 다른 방문이 끝날 때까지 입구에서 기다린다.
	if visit_farm and home.visit_progress() == 0.0:
		visit_farm = can_visit
		if visit_farm:
			delta = minf(delta - gap_before, today - calendar.AFTERNOON_START)
			if delta <= 0.0:
				return
	home.advance(delta, Vector2.INF if $HUD/CoupleRoom.visible else player.position, grid, visit_square, visit_farm)
	if not visit_farm or not free_to_talk or not home.at_farm_gate() or not can_visit:
		return
	var distance: Vector2 = (player.position - home.foot).abs() / grid.tile_size
	if distance.x <= 4.5 and distance.y <= 2.5:
		$Farm/FarmView.show_couple()
		_open_couple_conversation(true)

func _open_couple_conversation(at_gate := false) -> void:
	var room = $HUD/CoupleRoom
	var indoors: bool = room.visible
	var player = $Farm/Player
	if _couple_chat_open or $FirstGreeting.visible:
		return
	if indoors:
		if not room.host.visible or not room.is_physics_processing():
			return
		if _can_start_dinner():
			room.stop_walking()
			_begin_dinner_visit()
			return
		room.start_conversation()
	else:
		if not at_gate and not player.placement.can_talk_to_couple():
			return
		player.greeting_open = true
		var toward: Vector2 = grid.couple_home.foot - player.position
		player.facing = Vector2i(signf(toward.x), 0) if absf(toward.x) > absf(toward.y) else Vector2i(0, signf(toward.y))
		player.refresh_visual()
		$Farm/FarmView.set_couple_talking(true, -toward)
		$HUD.hide()
	_couple_chat_open = true
	_clear_couple_ambient()
	_clear_resident_ambient()
	# 낮에 먼저 인사를 나눠도 식사 초대는 남겨 둔다. 놓친 초대는 다음 만남에 이어 간다.
	if indoors and grid.couple_home.expecting_guest:
		$FirstGreeting.guest_dialogue(CoupleDialogue.EUNJU, CoupleDialogue.EUNJU_PORTRAIT,
			PackedStringArray([CoupleDialogue.PREPARING_DINNER]), _close_couple_conversation)
	elif not _couple_dialogue.met and (at_gate or calendar.elapsed_days > 0 or affinity.answered("couple_dinner")):
		$FirstGreeting.ask_couple_dinner(affinity.answer_for("couple_dinner"), _finish_dinner_invitation.bind(at_gate))
	else:
		var story := _couple_dialogue.next_greeting(indoors)
		var line := life.talk("seongho" if story[0] == CoupleDialogue.SEONGHO else "eunju", indoors) if _couple_dialogue.met else ""
		$FirstGreeting.guest_dialogue(story[0], CoupleDialogue.PORTRAIT, PackedStringArray(story[1] if line.is_empty() else [line]), _close_couple_conversation)
	_update_world_feedback()

func _finish_dinner_invitation(at_gate: bool) -> void:
	if at_gate:
		_visit_gap_remaining = RESIDENT_VISIT_GAP
	if affinity.answer_for("couple_dinner") == "decline":
		_complete_couple_meeting()
		return
	grid.couple_home.expecting_guest = true
	_couple_dialogue.met = true
	$Farm/FarmView.set_couple_talking(false)
	$FirstGreeting.ask_gift_plan(_wait_for_dinner)

func _wait_for_dinner(bring_gift: bool) -> void:
	$FirstGreeting.dinner_gift_planned = bring_gift
	_close_couple_conversation()
	_save_game()
	_show_notice(tr("저녁이나 밤에 부부의 집에서 식사해요. 선물은 자유예요."))

func _begin_dinner_visit() -> void:
	_dinner_in_progress = true
	_couple_chat_open = true
	_clear_couple_ambient()
	_clear_resident_ambient()
	$HouseEntry.play(_enter_dinner, _welcome_to_dinner, not $HUD/CoupleRoom.visible)

func _enter_dinner() -> void:
	grid.couple_home.prepare_dinner()
	$Farm/FarmView.show_couple()
	$HUD/CoupleRoom.begin_dinner($FirstGreeting.ui_scale)

func _welcome_to_dinner() -> void:
	# 전달 직후 저장을 불러온 경우 같은 물건을 다시 요구하지 않는다.
	if affinity.answered("couple_gift"):
		_react_to_gift()
	else:
		$FirstGreeting.ask_dinner_gift(_choose_dinner_gift)

func _choose_dinner_gift(open_bag: bool) -> void:
	if open_bag:
		$HUD/Inventory.pick_gift(_couple_dialogue.gift_items(inventory), _give_dinner_gift)
	else:
		_give_dinner_gift("none")

func _give_dinner_gift(id: String) -> void:
	if not _dinner_in_progress or affinity.answered("couple_gift"):
		return
	var gift := _couple_dialogue.give(inventory, id)
	if gift.is_empty():
		_welcome_to_dinner()
		return
	$FirstGreeting.dinner_gift_planned = false
	if gift in ["crop", "rare_crop"]:
		life.news("pair.gift")
	_record_choice("couple_gift", gift)
	_save_game()
	_react_to_gift()

func _react_to_gift() -> void:
	var gift := affinity.answer_for("couple_gift")
	$HUD/CoupleRoom.table_vase.visible = gift == "wildflower"
	$FirstGreeting.guest_dialogue(CoupleDialogue.EUNJU, CoupleDialogue.PORTRAIT,
		PackedStringArray(CoupleDialogue.GIFT_REPLIES.get(gift, CoupleDialogue.GIFT_REPLIES.none)), _share_dinner, CoupleDialogue.SEONGHO, true)

func _share_dinner() -> void:
	$HUD/CoupleRoom.sit_for_dinner()
	$FirstGreeting.guest_dialogue(CoupleDialogue.EUNJU, CoupleDialogue.PORTRAIT,
		PackedStringArray(CoupleDialogue.DINNER), _give_lunch, CoupleDialogue.SEONGHO, true)

func _give_lunch() -> void:
	if not grid.couple_home.expecting_guest:
		return
	grid.couple_home.expecting_guest = false
	var stamina = $Farm/Player.stamina
	stamina.restore(stamina.current + 20)
	var waiting: int = inventory.grant_reward("lunchbox", 1)
	_save_game()
	$FirstGreeting.show_lunch(inventory.catalog.lunchbox, waiting > 0, _leave_dinner)

func _leave_dinner() -> void:
	$HouseEntry.play(_return_from_dinner, _finish_dinner_visit, true)

func _finish_dinner_visit() -> void:
	_complete_couple_meeting()
	if inventory.quantity("lunchbox") > 0:
		_show_notice(tr("가방에서 도시락을 먹으면 체력을 %d 회복해요.") % inventory.catalog.lunchbox.stamina_gain)

func _return_from_dinner() -> void:
	$HUD/CoupleRoom.end_dinner()
	$HUD/CoupleRoom.set_couple_present(grid.couple_home.indoors, weather != null and weather.calms_residents)
	$Farm/FarmView.show_couple()
	_follow_player()

func _complete_couple_meeting() -> void:
	_couple_dialogue.met = true
	_dinner_in_progress = false
	_close_couple_conversation()

func _close_couple_conversation() -> void:
	_couple_chat_open = false
	if $HUD/CoupleRoom.visible:
		$HUD/CoupleRoom.finish_conversation()
	else:
		$Farm/FarmView.set_couple_talking(false)
		$Farm/Player.finish_dialogue()
		$HUD.show()
	_update_farm_hud()
	_save_game()

func _speak_couple(left: bool, ambient: bool) -> void:
	if $HUD/CoupleRoom.visible:
		$HUD/CoupleRoom.couple.speak(left, ambient)
	else:
		$Farm/FarmView.couple_speech(left, ambient)

func _on_dialogue_visibility() -> void:
	if not $FirstGreeting/Dialogue.visible:
		$Farm/FarmView.finish_couple_speech(false)
		$HUD/CoupleRoom.finish_couple_speech(false)

func _clear_couple_ambient() -> void:
	if $HUD/CoupleAmbient.visible:
		$Farm/FarmView.finish_couple_speech(true)
		$HUD/CoupleRoom.finish_couple_speech(true)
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
	var new_line := _couple_ambient_wait <= 0.0
	if new_line:
		if _couple_ambient_story.is_empty():
			if not blocked and _couple_dialogue.met and not _couple_dialogue.after_rain:
				_couple_ambient_story = life.couple_story()
				if _couple_ambient_story.is_empty():
					for id in ["eunju", "seongho"]:
						var hello := festivals.announcement(id, festivals.indoors(weather))
						if hello.is_empty():
							hello = life.greet(id)
						if not hello.is_empty():
							_couple_ambient_story = [CoupleDialogue.EUNJU if id == "eunju" else CoupleDialogue.SEONGHO, [hello]]
							break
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
	if new_line:
		_speak_couple(on_left, true)
	var anchor: Vector2
	if indoors:
		anchor = room.couple.get_global_transform_with_canvas() * Vector2(-12 if on_left else 12, -42)
	else:
		var foot: Vector2 = home.resident_feet()[0 if on_left else 1]
		anchor = $Farm.get_global_transform_with_canvas() * (foot + Vector2.UP * 40 * home.pixel)
	_position_ambient(bubble, anchor)

func _finish_remark() -> void:
	if is_instance_valid(_remark_actor):
		_remark_actor.finish_remark()
	_remark_actor = null

func _clear_resident_ambient() -> void:
	_finish_remark()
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
			_advance_resident_line(delta, &"headman", $FirstGreeting/AmbientBubble, interior.host, interior.request_marker,
				Greeting.HEADMAN_ROOM_LINES, Greeting.AMBIENT_SEASONS)
			return
	elif shop.visible:
		if _near_room_host(shop):
			_advance_resident_line(delta, &"shop", shop.get_node("AmbientBubble"), shop.host, shop.request_marker,
				shop.AMBIENT_LINES, shop.AMBIENT_SEASONS)
			return
	elif room.visible:
		if _near_room_host(room):
			var lines := Greeting.WOODY_REST_LINES if weather != null and weather.calms_residents else Greeting.WOODY_ROOM_LINES
			_advance_resident_line(delta, &"woody", $HUD/ResidentAmbient, room.host, room.request_marker, lines)
			return
	elif _world_feedback_visible() and not player.interaction_blocked and not editor.visible and $Farm/FarmView.visible:
		var reach: float = 3.5 * grid.tile_size
		if elder.visible and $Farm/Headman/Visit.place == ResidentVisit.Place.FARM and player.position.distance_to(elder.position) <= reach:
			_advance_resident_line(delta, &"headman", $HUD/ResidentAmbient, elder.get_node("Art/Body"), $Farm/Headman/RequestMarker,
				Greeting.HEADMAN_YARD_LINES, Greeting.AMBIENT_SEASONS)
			return
		var grandma = $Farm/Sundeok
		if grandma.is_visible_in_tree() and player.position.distance_to(grandma.position) <= reach:
			var seated: bool = grandma.activity == grandma.Activity.GREENS
			_advance_resident_line(delta, &"sundeok_greens" if seated else &"sundeok_yard",
				$HUD/ResidentAmbient, grandma, grandma.get_node("SpeechAnchor"), grandma.ambient_lines())
			return
		if grid.woody_lot.has_area() and not grid.woody_indoors and player.position.distance_to(grid.woody_foot) <= reach:
			_advance_resident_line(delta, &"woody", $HUD/ResidentAmbient, $Farm/FarmView/Woody, $Farm/FarmView/Woody/RequestMarker, Greeting.WOODY_YARD_LINES)
			return
	_clear_resident_ambient()

func _near_room_host(room) -> bool:
	return room.is_physics_processing() and room.host.is_visible_in_tree() and room.guest.position.distance_to(room.host.position) <= 105.0

func _advance_resident_line(delta: float, speaker: StringName, bubble: Control, actor: Node2D, marker: Node2D, lines: Array, seasons := {}) -> void:
	if bubble != _resident_bubble or lines != _resident_lines:
		_clear_resident_ambient()
		_resident_bubble = bubble
		_resident_lines = lines
	_resident_ambient_wait -= delta
	if _resident_ambient_wait <= 0.0:
		if bubble.visible:
			bubble.hide()
			_finish_remark()
			_resident_ambient_wait = 14.0
			return
		var choices := lines.duplicate()
		if seasons.has(calendar.season_id):
			choices.append(seasons[calendar.season_id])
		choices.erase(_resident_last_lines.get(speaker, ""))
		var id := "sundeok" if String(speaker).begins_with("sundeok") else ("shopkeeper" if speaker == &"shop" else String(speaker))
		var line := festivals.announcement(id, festivals.indoors(weather))
		if line.is_empty():
			line = life.greet(id)
		if line.is_empty():
			line = life.seasonal_remark(id)
		if line.is_empty():
			line = choices.pick_random()
		_resident_last_lines[speaker] = line
		_resident_ambient_wait = _show_ambient_line(bubble, line)
		_remark_actor = actor
		_remark_actor.start_remark()
	if bubble.visible:
		var anchor := marker.get_global_transform_with_canvas().origin
		if marker is Sprite2D and marker.visible:
			anchor.y -= marker.texture.get_height() * marker.get_global_transform_with_canvas().get_scale().y * 0.5
		_position_ambient(bubble, anchor)

func _show_ambient_line(bubble: Control, text: String) -> float:
	var label: Label = bubble.get_node("Line")
	label.language = DialogueWrap.language()
	var line := tr(text)
	if line.contains("%s"):
		var farmer: String = $FirstGreeting.player_name
		line = line % (tr("농부") if farmer.is_empty() or farmer.length() > 8 else farmer)
	label.text = line if text.contains("%s") else text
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
	_playing_zoom = Vector2.ONE * minf(4.0, minf(fit.x, fit.y))
	$Farm/Camera2D.zoom = _playing_zoom

func _follow_player() -> void:
	var camera: Camera2D = $Farm/Camera2D
	var opening := smoothstep(0.0, OPENING_SECONDS, _opening_time)
	if _hall_intro:
		camera.zoom = _playing_zoom * lerpf(0.54, 1.0, opening)
	# 걸음이나 작업 프레임에 따라 흔들리지 않도록 발에서 반 칸 위의 몸통을 따라간다.
	var center: Vector2 = $Farm/Player.position + Vector2.UP * grid.tile_size * 0.5
	if poppy.active():
		center = poppy.focus()
		if $FirstGreeting.visible:
			center += (get_viewport_rect().get_center() - $FirstGreeting.actors_focus) / camera.zoom
	elif $Farm/SmallHome.active():
		var weight: float = $Farm/SmallHome.camera_weight()
		camera.zoom = _playing_zoom.lerp(_playing_zoom.min(Vector2.ONE * 2.35), weight)
		center = center.lerp($Farm/SmallHome.focus + Vector2.DOWN * 14, weight)
	elif $FirstGreeting.visits.active():
		center = $Farm/Player.position.lerp($FirstGreeting.visits.actor.position, 0.5)
		if $FirstGreeting.visits.visiting_house:
			camera.zoom = _playing_zoom.min(Vector2.ONE * 1.35)
			center = center.lerp(grid.cabin_door + Vector2.UP * grid.tile_size * 0.55, 0.68)
		if $FirstGreeting.visible:
			center += (get_viewport_rect().get_center() - $FirstGreeting.actors_focus) / camera.zoom
	elif $Farm/NewRegular.active():
		center = $Farm/NewRegular.focus() + Vector2.UP * grid.tile_size * 0.45
		if $FirstGreeting.visible:
			center += (get_viewport_rect().get_center() - $FirstGreeting.actors_focus) / camera.zoom
	elif $FirstGreeting.phase == Greeting.Phase.GUIDE:
		# 농부 머리 위 1.5칸부터 이장님이 기다리는 3칸 앞까지 고정된 구도로 담는다.
		var area: Rect2 = $FirstGreeting.guide_area
		var fit := maxf(0.5, area.size.y / (4.5 * grid.tile_size))
		# 회관 대화가 끝나도 농부가 직접 걷기 전에는 화면을 그대로 둔다.
		# 멈추거나 되돌아갈 때 시점이 저절로 움직이지 않도록 가장 멀리 간 거리만 쓴다.
		var foot: Vector2 = $Farm/Player.position
		var distance := foot.distance_to(Greeting.hall_foot(grid))
		_guide_camera_weight = maxf(_guide_camera_weight, smoothstep(0.0, 2.0 * grid.tile_size, distance))
		camera.zoom = _playing_zoom.lerp(_playing_zoom.min(Vector2.ONE * fit), _guide_camera_weight)
		var start := HALL_HEADMAN_OFFSET * 0.5 + Vector2.DOWN * 0.45
		var focus: Vector2 = $FirstGreeting.actors_focus.lerp(area.get_center(), _guide_camera_weight)
		center = foot + start.lerp(Vector2.DOWN * 0.75, _guide_camera_weight) * grid.tile_size
		center += (get_viewport_rect().get_center() - focus) / camera.zoom
	elif $FirstGreeting.visible:
		if $FirstGreeting.phase == Greeting.Phase.FARM:
			camera.zoom = _playing_zoom
		center = $Farm/Player.position + Vector2.LEFT * 0.6 * grid.tile_size
		if $FirstGreeting.phase not in [Greeting.Phase.DONE, Greeting.Phase.APPROACH]:
			center = $Farm/Player.position.lerp($Farm/Headman.position, 0.5)
			center.y += grid.tile_size * 0.45
		if _couple_chat_open and grid.couple_home.at_farm_gate():
			center = $Farm/Player.position.lerp(grid.couple_home.foot, 0.5) + Vector2.UP * grid.tile_size * 0.5
			# 대화창이 밭 안쪽에 선 플레이어나 입구의 부부를 가리지 않도록 한다.
			center.y += $FirstGreeting.actors_focus.y * 0.28 / camera.zoom.y
		if $FirstGreeting.talking_to_woody:
			center = $Farm/Player.position.lerp(grid.woody_foot, 0.5) + Vector2.UP * grid.tile_size * 0.5
		center += (get_viewport_rect().get_center() - $FirstGreeting.actors_focus) / camera.zoom
		if $FirstGreeting.phase == Greeting.Phase.LOOK:
			var t: float = $FirstGreeting.look_time / Greeting.LOOK_SECONDS
			var view := smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(0.6, 1.0, t))
			center = center.lerp(grid.cell_center(grid.bed_rect.get_center()), view)
		elif _hall_intro:
			var wide_center: Vector2 = grid.village_hall.door + Vector2.UP * grid.tile_size * 0.75
			center = wide_center.lerp(center, opening)
		elif $FirstGreeting.phase == Greeting.Phase.APPROACH:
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

func _process(delta: float) -> void:
	$Farm/FarmView.update_tree_visibility($Farm/Player.position, delta)
	if housing_ui.visible:
		return
	if poppy.active():
		poppy.advance(delta)
		_follow_player()
		if $PoppyLines/Bubble.visible:
			_position_ambient($PoppyLines/Bubble, poppy.dog_anchor())
		return
	if _dinner_in_progress or _couple_chat_open or $Farm/SmallHome.active() or $FirstGreeting.visits.active() or $Farm/NewRegular.active():
		farm_hint.dismiss()
	if _dinner_in_progress:
		return
	if _couple_chat_open and grid.couple_home.expecting_guest:
		grid.couple_home.advance(delta, $Farm/Player.position, grid)
		$Farm/FarmView.show_couple()
		_follow_player()
		return
	if _couple_chat_open and grid.couple_home.at_farm_gate():
		_follow_player()
		return
	if _hall_intro:
		_opening_time = minf(OPENING_SECONDS, _opening_time + delta)
		if $FirstGreeting.phase != Greeting.Phase.APPROACH:
			_opening_time = OPENING_SECONDS
			$Farm/Camera2D.zoom = _playing_zoom
			_hall_intro = false
	if $Farm/SmallHome.active():
		_follow_player()
		return
	var introducing: bool = $FirstGreeting.phase != Greeting.Phase.DONE
	# 자동 이동과 대화 입력은 새 방문의 계기가 되지 않는다. 재접속 시에도 새 행동을 기다린다.
	if introducing:
		_visit_activity_remaining = 0.0
	elif $Farm/Player.is_moving and not $Farm/Player.interaction_blocked:
		_visit_activity_remaining = VISIT_ACTIVITY_SECONDS
	else:
		_visit_activity_remaining = maxf(0.0, _visit_activity_remaining - delta)
	if not editor.visible and (introducing or not $Farm/Player.greeting_open):
		$Farm/Sundeok.advance(delta, introducing)
	var work_in_progress: bool = $Farm/Player/Tilling.is_working()
	var free_to_talk: bool = (_world_feedback_visible() and not editor.visible and not work_in_progress
		and not $Farm/Player.interaction_blocked and not $Farm/Player.is_moving
		and not $StructurePlacement.active() and not $HouseEntry.mask.visible)
	var visits = $FirstGreeting.visits
	if visits.active():
		visits.tick(delta, false, false)
		_follow_player()
		return
	# 개인별 대기와 공통 간격은 동시에 흐른다. 진행 중인 대화와 퇴장은 그대로 이어 간다.
	var gap_before := _visit_gap_remaining
	_visit_gap_remaining = maxf(0.0, gap_before - delta)
	$Farm/NewRegular.tick(delta, free_to_talk and farm_hint.seen == farm_hint.ALL, _can_start_visit())
	if $Farm/NewRegular.active():
		_follow_player()
		return
	if $FirstGreeting.phase == Greeting.Phase.DONE and ($FirstGreeting.met_at_tent or $FirstGreeting.woody >= Greeting.Woody.MET or requests.unlocked()):
		var fire_visit_time := calendar.period >= calendar.Period.AFTERNOON
		visits.house_topic = _house_visit()
		var woody_available: bool = free_to_talk and not _couple_chat_open \
			and (not grid.woody_indoors or visits.house_topic != "") and _can_start_visit(not visits.pending_reply.is_empty())
		visits.tick(delta, woody_available, fire_visit_time)
		if visits.active():
			_follow_player()
			return
	if poppy.walking():
		poppy.advance(delta)
	elif not introducing and grid.grandmother_home.lot.has_area():
		var continuing: bool = poppy.stage in [PoppyVisit.Stage.BITTEN, PoppyVisit.Stage.AT_FENCE, PoppyVisit.Stage.DONE]
		var available: bool = free_to_talk and _can_start_visit(continuing) and not $Farm/Player.is_seated \
			and not _couple_chat_open and not $FirstGreeting.visible
		if continuing or _visit_activity_remaining > 0.0:
			poppy.try_start(weather != null and weather.id == &"clear", available, delta)
		if poppy.active():
			_follow_player()
			_position_ambient($PoppyLines/Bubble, poppy.dog_anchor())
			return
	var previous_day := calendar.elapsed_days
	var previous_checkpoint := floori(calendar.played_seconds / Save.INTERVAL)
	# 첫 인사와 농장 안내 중에는 날짜를 넘기지 않고, 안내 진행 위치는 계속 자동 저장한다.
	if introducing:
		_intro_save_elapsed += delta
		if _intro_save_elapsed >= Save.INTERVAL:
			_intro_save_elapsed = fmod(_intro_save_elapsed, Save.INTERVAL)
			_save_game()
	else:
		calendar.advance(delta)
	_advance_house(delta)
	grid.field_life.refresh_day(grid, calendar.elapsed_days, inventory)
	grid.field_life.update_orchard(grid, inventory, $Farm/Player.occupied_cell())
	if _world_feedback_visible() and not grid.field_life.sites.is_empty():
		var income: int = grid.field_life.sell_ready(inventory, calendar.played_seconds)
		if income:
			_show_notice(tr("좌판 판매 · %d원") % income)
	$HUD/Calendar.show_time()
	$Farm/Player.advance_rest(delta, $HUD/CabinRoom.visible and $HUD/CabinRoom.is_resting())
	if calendar.elapsed_days != previous_day:
		poppy.stop_walk()
		_refresh_board()
		$Farm/Player.stamina.restore()
		$NewDayJingle.play()
		$HUD/Calendar.present(calendar)
		_update_weather()
	elif grid.grandmother_home.dog_in_kennel and not (weather != null and weather.shelters_residents):
		_update_dog_location()
	common_site.advance(delta)
	# 날짜가 바뀐 첫 프레임부터 새 날씨로 아침 환경음을 결정한다.
	_update_daylight(delta)
	if not _couple_chat_open:
		_advance_couple(delta, free_to_talk, gap_before)
	$HUD/CoupleRoom.set_couple_present(grid.couple_home.indoors, weather != null and weather.calms_residents)
	$Farm/FarmView.show_couple()
	grid.advance_growth(delta)
	grid.advance_campfires(delta)
	$Farm/Player.check_fire()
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
			if not grid.campfires.has(cell):
				prompt = tr("클릭 / Space · 나무 상자 열기") if grid.chests.has(cell) else tr("클릭 / Space · 나뭇가지 100개 풀기")
		&"bench": prompt = tr("클릭 / Space · 제작대 열기")
		&"cabin": prompt = tr("클릭 / Space · 집 들어가기") if grid.house.finished else tr("클릭 / Space · 텐트 들어가기")
		&"grandmother_home": prompt = tr("클릭 / Space · 할머니 댁 들어가기")
		&"couple_home": prompt = tr("클릭 / Space · 부부의 집 들어가기")
		&"woody_home": prompt = tr("클릭 / Space · 우디의 목공소 들어가기")
		&"shop": prompt = tr("클릭 / Space · 농장 상점 들어가기")
		&"headman_home": prompt = tr("클릭 / Space · 이장님 댁 들어가기")
		&"headman":
			var aimed: bool = work.field_action == &"headman"
			prompt = tr("클릭 / Space · 이장님과 대화") if aimed else tr("Space · 이장님과 대화")
		&"woody":
			prompt = tr("클릭 / Space · 우디와 대화") if work.field_action == &"woody" else tr("Space · 우디와 대화")
		&"sundeok":
			prompt = tr("클릭 / Space · 순덕 할머니와 대화") if work.field_action == &"sundeok" else tr("Space · 순덕 할머니와 대화")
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
	var needs_bench: bool = $FirstGreeting.needs_first_workbench(inventory)
	_update_placement_overlay(guiding and needs_bench and inventory.selected_id() == grid.BENCH_ITEM)
	$HUD/Position.visible = _world_feedback_visible() and not editor.visible and not guiding
	var fence_cell: Vector2i = work.NO_CELL
	if guiding and inventory.selected_id() == grid.FENCE_ITEM and placement.can_preview():
		var target: Vector2i = work.work_cell if work.is_working() else player.placement.target_cell()
		fence_cell = target
	$Farm/FarmView.show_fence_preview(fence_cell, fence_cell != work.NO_CELL and grid.fence_placement_error(player.occupied_cell(), fence_cell).is_empty())
	farm_hint.advance(delta, player, _world_feedback_visible() and not player.menu_or_dialogue_open and not guiding
		and not editor.visible and $FirstGreeting.phase == Greeting.Phase.DONE
		and field_view.facing_kiln().is_empty(),
		nearby.is_empty() and not player.is_seated and not player.can_sit_on_bench(),
		needs_bench)
	if not player.by_fire and $HUD/Notice.visible and $HUD/Notice.text == tr("모닥불 옆에서 휴식 중 · Space로 일어나기"):
		$HUD/Notice.hide()
	var near_fire: bool = player.by_fire or player.nearby_fire() != player.NO_FIRE
	if not near_fire:
		_near_fire = false
	elif player.by_fire:
		_near_fire = true
	elif not _near_fire and not $HUD/Notice.visible and _world_feedback_visible():
		_show_notice(tr("F · 모닥불 옆에 앉기"))
		_near_fire = true
	$HUD/WorkStatus.text = "" if spring_sites.field_focus(player.position, nearby) != null and not guiding and not player.is_seated else prompt
	if previous_checkpoint != floori(calendar.played_seconds / Save.INTERVAL):
		_save_game()

func _update_daylight(delta := 0.0) -> void:
	var hour := calendar.hour
	_update_season_music(calendar.season_id)
	_update_outdoor_ambience(delta)
	$Farm/Weather.set_hour(hour)
	$Farm/FarmView.set_window_light(hour)
	$Farm/Chests.firelight = smoothstep(18.0, 19.5, hour) * (1.0 - smoothstep(21.9, 22.0, hour))

func _update_outdoor_ambience(delta := 0.0) -> void:
	var indoors := false
	for room in _indoor_rooms:
		if room.visible:
			indoors = true
			break
	$Farm/Weather.set_indoors(indoors)
	var clear_outside: bool = outdoor_audio_enabled and not indoors and weather != null and weather.id == &"clear"
	if clear_outside and calendar.period == calendar.Period.MORNING:
		_update_morning_birds(delta)
	elif $MorningBirds.playing:
		$MorningBirds.stop()
	if clear_outside and calendar.period == calendar.Period.NIGHT:
		_update_night_crickets()
	elif $NightCrickets.playing:
		$NightCrickets.stop()

func _update_morning_birds(delta: float) -> void:
	var birds: AudioStreamPlayer = $MorningBirds
	if not birds.playing:
		birds.volume_linear = 0.0
		birds.play()
		return
	# 첫인사 동안 시계는 06시에 멈추므로 시작 음량은 실제 경과 시간으로 올린다.
	var gain := db_to_linear(MORNING_BIRDS_DB)
	var remaining := calendar.DAYLIGHT_START - calendar.seconds_today
	birds.volume_linear = minf(birds.volume_linear + gain * delta / AMBIENCE_FADE_SECONDS,
			gain * smoothstep(0.0, AMBIENCE_FADE_SECONDS, remaining))

func _update_night_crickets() -> void:
	var crickets: AudioStreamPlayer = $NightCrickets
	var edge_seconds := minf(calendar.seconds_today - calendar.NIGHT_START, calendar.DAY_SECONDS - calendar.seconds_today)
	crickets.volume_linear = db_to_linear(CRICKETS_DB) * smoothstep(0.0, AMBIENCE_FADE_SECONDS, edge_seconds)
	if not crickets.playing:
		crickets.play()

func _update_weather(settle_couple := false) -> void:
	weather = WEATHER_FORECAST.weather_on(calendar.elapsed_days, calendar.season_id)
	$Farm/Player.stamina.weather = weather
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
	_update_dog_location()
	if is_node_ready():
		_update_sundeok_location()

func _update_dog_location(returning := false) -> void:
	var home = grid.grandmother_home
	if home.dog_away:
		return
	var sheltered: bool = weather != null and weather.shelters_residents
	# 비가 그치거나 산책을 마쳐도 물그릇 옆이 비어야 마당으로 나온다.
	if not sheltered and (returning or home.dog_in_kennel):
		sheltered = grid.overlaps_actor($Farm/Player.position, PackedVector2Array([home.dog_foot]))
	if not returning and home.dog_in_kennel == sheltered:
		return
	home.dog_in_kennel = sheltered
	$Farm/FarmView.show_grandmother_dog()

func _update_woody_location() -> void:
	var room = $HUD/WoodyRoom
	# 대화하는 중 날씨가 바뀌면 이야기를 마친 뒤 자리를 옮긴다.
	grid.woody_indoors = room.visible if $FirstGreeting.talking_to_woody else (weather != null and weather.shelters_residents)
	$Farm/FarmView.set_residents_sheltered(grid.woody_indoors)
	room.set_woody_present(grid.woody_indoors)

func _show_level(_id: String, _level: int) -> void:
	farm_hint.queue_tip(farm_hint.Tip.SKILL)
	if _world_feedback_visible():
		$HUD/LevelChime.play()
