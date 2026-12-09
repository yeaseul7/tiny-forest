extends PanelContainer

const Greeting := preload("res://features/greeting/first_greeting.gd")
const FarmGrid := preload("res://features/farm/farm_grid.gd")

var _greeting: Greeting
var _inventory: RefCounted

func configure(greeting: Greeting, inventory: RefCounted, grid: FarmGrid) -> void:
	_greeting = greeting
	_inventory = inventory
	greeting.shop_visit_finished.connect(_refresh)
	greeting.shop_order.hoe_lesson_changed.connect(_refresh)
	greeting.shop_order.wood_request_changed.connect(_refresh)
	greeting.finished.connect(_refresh)
	greeting.feast_changed.connect(_refresh)
	greeting.kimjang_changed.connect(_refresh)
	greeting.lesson_changed.connect(_refresh)
	grid.workbench_placed.connect(_refresh)
	inventory.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var request := _greeting.shop_order
	var ordered := request.active(_inventory)
	var report := request.has_hoe_followup()
	var wood := request.wood_active(_inventory)
	var show_shop_task := ordered or request.practicing_with_hoe() or report or wood
	$Content/OrderTitle.visible = show_shop_task
	$Content/Order.visible = show_shop_task
	if ordered:
		var crop: Resource = _inventory.catalog[request.seed_id()].crop
		$Content/OrderTitle.text = tr("상점의 첫 주문")
		var amount := request.count_items(request.basket(_inventory))
		$Content/Order.present_task(tr("서쪽 상점에 %s 배달") % tr(crop.display_name) + "  %d/%d" % [amount, request.QUANTITY], false)
	elif wood:
		$Content/OrderTitle.text = tr("상점 작업대 수리")
		$Content/Order.present_task(_wood_task(request), false)
	elif show_shop_task:
		$Content/OrderTitle.text = tr("호미로 거두는 첫 수확")
		var task := tr("상점 주인에게 호미 사용감 전하기") if report else tr("호미로 작물 수확하기 %d/%d") % [request.hoe_harvests, request.HOE_GOAL]
		$Content/Order.present_task(task, false)
	$Content/Title.show()
	$Content/Action.show()
	if _greeting.feast == Greeting.Feast.ACTIVE:
		$Content/Title.text = tr("이장님의 저녁 반찬")
		$Content/Prepare.present_task(tr("내 밭 시금치 %d포기 챙기기") % Greeting.FEAST_QUANTITY, _greeting.is_request_ready(_inventory))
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
		$Content/Action.present_task(tr("이장님께 찾아가기"), false)
	elif _greeting.lesson == Greeting.Lesson.ASSIGNED:
		$Content/Title.text = tr("이장님의 농사 비법")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대에서\n소똥 비료 1개 만들기"), false)
	elif _greeting.awaiting_workbench_report(_inventory):
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.present_task(tr("목조 제작대 설치하기"), true)
		$Content/Prepare.show()
		$Content/Action.present_task(tr("이장님께 설치 알리기"), false)
	elif _greeting.has_pending_workbench_request(_inventory):
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대 설치하기"), false)
	else:
		$Content/Title.hide()
		$Content/Prepare.hide()
		$Content/Action.hide()
		visible = show_shop_task
		return
	show()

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
