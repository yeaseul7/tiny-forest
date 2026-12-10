extends PanelContainer

signal fold_requested(folded: bool)

const Greeting := preload("res://features/greeting/first_greeting.gd")
const FarmGrid := preload("res://features/farm/farm_grid.gd")

var _greeting: Greeting
var _inventory: RefCounted
var _has_shop: bool
var _grid: FarmGrid

func set_folded(folded: bool) -> void:
	$Content.visible = not folded
	$Summary.visible = folded
	$FoldIndicator.text = "▼" if folded else "▲"

func covers_pointer(event: InputEvent) -> bool:
	return event is InputEventMouse and is_visible_in_tree() and get_global_rect().has_point(event.position)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			fold_requested.emit($Content.visible)

func configure(greeting: Greeting, inventory: RefCounted, grid: FarmGrid) -> void:
	_greeting = greeting
	_inventory = inventory
	_has_shop = grid.shop_bounds.has_area()
	_grid = grid
	greeting.shop_page_changed.connect(_refresh)
	greeting.shop_visit_finished.connect(_refresh)
	greeting.shop_order.hoe_lesson_changed.connect(_refresh)
	greeting.shop_order.wood_request_changed.connect(_refresh)
	greeting.finished.connect(_refresh)
	greeting.feast_changed.connect(_refresh)
	greeting.kimjang_changed.connect(_refresh)
	greeting.lesson_changed.connect(_refresh)
	greeting.woody_changed.connect(_refresh)
	grid.workbench_placed.connect(_refresh)
	inventory.changed.connect(_refresh)
	inventory.progression.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var request := _greeting.shop_order
	var ordered := request.active(_inventory)
	# 호미 수업은 이장님 의뢰지만 상점 첫 주문 다음 단계라 같은 줄에 이어 보여 준다.
	var hoe_offer := request.can_offer_hoe_lesson(_inventory)
	var hoe := hoe_offer or request.hoe_lesson_open()
	var wood := request.wood_active(_inventory)
	var show_shop_task := ordered or hoe or wood
	var visiting_farm := _greeting.shopkeeper_visiting_farm()
	var next_at_counter := request.can_accept_at_counter(_inventory)
	var visit_shopkeeper := _has_shop and (visiting_farm or next_at_counter)
	$Content/VisitTitle.visible = visit_shopkeeper
	$Content/Visit.visible = visit_shopkeeper
	if visit_shopkeeper:
		$Content/VisitTitle.text = tr("농장에 온 손님") if visiting_farm else tr("다음 의뢰")
		$Content/Visit.present_task(tr("%s 찾아가기") % tr("상점 주인"), false)
	var woody_task := _woody_task()
	$Content/WoodyTitle.visible = not woody_task.is_empty()
	$Content/Woody.visible = not woody_task.is_empty()
	if not woody_task.is_empty():
		$Content/WoodyTitle.text = tr("우디 만나기") if _greeting.woody == Greeting.Woody.INTRODUCED else tr("우디의 목공 요령")
		$Content/Woody.present_task(woody_task, false)
	$Content/OrderTitle.visible = show_shop_task
	$Content/Order.visible = show_shop_task
	if ordered:
		var crop: Resource = _inventory.catalog[request.seed_id()].crop
		$Content/OrderTitle.text = tr("상점의 첫 주문")
		var amount := request.count_items(request.basket(_inventory))
		$Content/Order.present_task(tr("상점에 %s 배달") % tr(crop.display_name) + "  %d/%d" % [amount, request.QUANTITY], false)
	elif wood:
		$Content/OrderTitle.text = tr("상점 작업대 수리")
		$Content/Order.present_task(_wood_task(request), false)
	elif hoe_offer:
		$Content/OrderTitle.text = tr("농장에 온 손님")
		$Content/Order.present_task(tr("%s 찾아가기") % tr("이장님"), false)
	elif hoe:
		$Content/OrderTitle.text = tr("이장님의 호미 수업")
		var task := tr("호미로 작물 수확하기 %d/%d") % [request.hoe_harvests, request.HOE_GOAL]
		if request.hoe_harvests == request.HOE_GOAL:
			task = _greeting.hoe_delivery_task()
		$Content/Order.present_task(task, false)
	$Content/Title.show()
	$Content/Action.show()
	if _greeting.feast == Greeting.Feast.ACTIVE:
		$Content/Title.text = tr("이장님의 저녁 반찬")
		$Content/Prepare.present_task(tr("내 밭 시금치 %d포기 챙기기") % Greeting.feast_quantity, _greeting.is_request_ready(_inventory))
		$Content/Prepare.show()
		$Content/Action.present_task(tr("이장님 댁에 시금치 전달") if _greeting.has_house else tr("이장님께 시금치 전달"), false)
	elif _greeting.kimjang == Greeting.Kimjang.ACTIVE:
		$Content/Title.text = tr("김장 준비")
		$Content/Prepare.present_task(tr("내 밭 쪽파 %d단 챙기기") % Greeting.KIMJANG_QUANTITY, _greeting.can_report_request(_inventory))
		$Content/Prepare.show()
		$Content/Action.present_task(tr("이장님 댁에 쪽파 전달") if _greeting.has_house else tr("이장님께 쪽파 전달"), false)
	elif _greeting.lesson == Greeting.Lesson.INVITED:
		$Content/Title.text = tr("이장님의 농사 비법")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("%s 찾아가기") % tr("이장님"), false)
	elif _greeting.lesson == Greeting.Lesson.ASSIGNED:
		$Content/Title.text = tr("이장님의 농사 비법")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("소똥 비료 1개 만들기"), false)
	elif _greeting.awaiting_workbench_report(_inventory):
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.present_task(tr("목조 제작대 설치하기"), true)
		$Content/Prepare.show()
		$Content/Action.present_task(tr("%s 찾아가기") % tr("이장님"), false)
	elif _greeting.can_offer_kimjang(_inventory):
		$Content/Title.text = tr("김장 준비")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("%s 찾아가기") % tr("이장님"), false)
	elif _greeting.has_pending_workbench_request(_inventory):
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대 설치하기"), false)
	else:
		$Content/Title.hide()
		$Content/Prepare.hide()
		$Content/Action.hide()
	var count := 0
	for heading: Label in [$Content/Title, $Content/OrderTitle, $Content/VisitTitle, $Content/WoodyTitle]:
		if heading.visible:
			count += 1
	$Summary.text = tr("미션 (%d)") % count
	visible = count > 0

# 우디를 찾아가기 → 손도끼 만들기 → 작은 나무 베기 중 지금 할 일. 요령을 다 들으면 비운다.
func _woody_task() -> String:
	if not _greeting.has_woody:
		return ""
	var hatchet := Greeting.has_hatchet(_inventory)
	var chopped := Greeting.has_chopped(_inventory)
	match _greeting.woody:
		Greeting.Woody.INTRODUCED:
			# 처음 찾아가는 길이므로 누구인지와 어디 사는지를 함께 적는다.
			return tr("목수 우디 찾아가기") + "\n" + tr("%s 목공소") % tr(Greeting.woody_place(_grid))
		Greeting.Woody.MET:
			if chopped:
				return tr("우디에게 목재 보여 주기")
			return tr("우디에게 손도끼 보여 주기") if hatchet else tr("손도끼 제작")
		Greeting.Woody.AXE:
			return tr("우디에게 목재 보여 주기") if chopped else tr("손도끼로 나무 베기")
	return ""

# 손도끼 만들기 → 목재 모으기 → 가게에 가져가기 중 지금 할 일 하나를 보여 준다.
func _wood_task(request: RefCounted) -> String:
	var count: int = request.wood_in_bag(_inventory)
	if count == request.WOOD_GOAL:
		return tr("상점에 목재 가져가기")
	if count == 0 and not request.has_chopping_tool(_inventory):
		return tr("손도끼 제작")
	return tr("나무를 베어 목재 모으기 %d/%d") % [count, request.WOOD_GOAL]

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_greeting):
		_refresh()
