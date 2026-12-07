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
	greeting.finished.connect(_refresh)
	greeting.feast_changed.connect(_refresh)
	greeting.lesson_changed.connect(_refresh)
	grid.workbench_placed.connect(_refresh)
	inventory.changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var request := _greeting.shop_order
	var ordered := request.active(_inventory)
	var show_shop_task := ordered or request.practicing_with_hoe()
	$Content/OrderTitle.visible = show_shop_task
	$Content/Order.visible = show_shop_task
	if ordered:
		var crop: Resource = _inventory.catalog[request.seed_id()].crop
		$Content/OrderTitle.text = tr("상점의 첫 주문")
		var amount := request.count_items(request.basket(_inventory))
		$Content/Order.present_task(tr("서쪽 상점에 %s 배달") % tr(crop.display_name) + "  %d/%d" % [amount, request.QUANTITY], false)
	elif request.practicing_with_hoe():
		$Content/OrderTitle.text = tr("호미로 거두는 첫 수확")
		$Content/Order.present_task(tr("호미로 작물 수확하기 %d/%d") % [request.hoe_harvests, request.HOE_GOAL], false)
	$Content/Title.show()
	$Content/Action.show()
	if _greeting.feast == Greeting.Feast.ACTIVE:
		$Content/Title.text = tr("마을 잔치")
		$Content/Prepare.present_task(tr("내 밭 시금치 %d포기 챙기기") % Greeting.FEAST_QUANTITY, _greeting.is_request_ready(_inventory))
		$Content/Prepare.show()
		$Content/Action.present_task(tr("이장님 댁에 시금치 전달") if _greeting.has_house else tr("이장님께 시금치 전달"), false)
	elif _greeting.lesson == Greeting.Lesson.ASSIGNED:
		$Content/Title.text = tr("이장님의 부탁")
		$Content/Prepare.hide()
		$Content/Action.present_task(tr("목조 제작대에서\n소똥 비료 1개 만들기"), false)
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_greeting):
		_refresh()
