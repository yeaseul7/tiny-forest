extends RefCounted

signal hoe_lesson_changed
signal wood_request_changed

# 이장님께 호미로 거둔 작물을 전달하면 사장님이 농장으로 찾아와 작업대 수리용 목재를 부탁한다. 완료는 영수증으로 판정한다.
enum Wood { NONE, EXPECTED, ACCEPTED }
const WOOD_MISSION := "shop_wood_order"
const WOOD_ID := "wood"
const WOOD_GOAL := 5
const CHOPPING_TOOLS: Array[String] = ["axe", "felling_axe"]

const RequestRewards := preload("res://config/request_rewards.gd")
const RECEIPT := "shop_first_order"
const GIFT_SEEDS := 5
const QUANTITY := 3
const HOE_MISSION := "shop_hoe_lesson"
const HOE_GOAL := 3
const BY_SEASON := {
	"spring": {"id": "young_radish", "portion": "열무 세 포기", "handover": "열무 %d포기 건네기"},
	"summer": {"id": "cucumber", "portion": "오이 세 개", "handover": "오이 %d개 건네기"},
	"autumn": {"id": "autumn_radish", "portion": "가을무 세 뿌리", "handover": "가을무 %d뿌리 건네기"},
	"winter": {"id": "bomdong", "portion": "봄동 세 포기", "handover": "봄동 %d포기 건네기"},
}

var season := ""
var accepted := false
# 상점 첫 주문을 납품하면 이장님이 밭으로 찾아와 호미 수업을 준다. 수락한 뒤부터 호미 수확을 센다.
var hoe_harvests := -1
# 이장님께 호미로 거둔 작물을 전달했는지. 이전 저장의 '상점 주인에게 사용감 전하기' 완료도 같은 뜻으로 읽는다.
var hoe_delivered := false
# 수업 중 호미로 거둔 수확물 ID별 수량. 전달할 때 이 기록 안의 작물만 받는다.
var hoe_produce: Dictionary[String, int] = {}
# 수확물 기록이 생기기 전 저장은 직접 수확한 작물이면 무엇이든 받는다.
var hoe_produce_tracked := true
var wood := Wood.NONE
# 수리한 작업대 이야기를 한 번 꺼냈는지. 이후에는 평소 인사에 섞어 말한다.
var repair_remarked := false
var terms: Dictionary:
	get: return BY_SEASON[season]

func seed_id() -> String:
	return String(terms.id) + "_seed"

func active(inventory: RefCounted) -> bool:
	return accepted and BY_SEASON.has(season) and inventory.paid_request_amount(RECEIPT) == 0

func can_offer_hoe_lesson(inventory: RefCounted) -> bool:
	return hoe_harvests < 0 and inventory.paid_request_amount(RECEIPT) > 0

func start_hoe_lesson(inventory: RefCounted) -> bool:
	if not can_offer_hoe_lesson(inventory):
		return false
	hoe_harvests = 0
	hoe_lesson_changed.emit()
	return true

func practicing_with_hoe() -> bool:
	return hoe_harvests >= 0 and hoe_harvests < HOE_GOAL

## 수업을 받은 뒤 이장님께 전달하기 전까지. 수확 세 번을 채워도 전달할 작물을 다시 거둘 수 있다.
func hoe_lesson_open() -> bool:
	return hoe_harvests >= 0 and not hoe_delivered

func record_harvest(tool_id: String, produce_id := "") -> void:
	if tool_id != "hoe" or not hoe_lesson_open():
		return
	if not produce_id.is_empty():
		hoe_produce[produce_id] = hoe_produce.get(produce_id, 0) + 1
	if hoe_harvests < HOE_GOAL:
		hoe_harvests += 1
	hoe_lesson_changed.emit()

## 이장님께 건넬 수 있는 호미 수확물 하나. 없으면 빈 문자열이다.
func hoe_crop_for_delivery(inventory: RefCounted) -> String:
	if hoe_harvests < HOE_GOAL or hoe_delivered:
		return ""
	if hoe_produce_tracked:
		for id: String in hoe_produce:
			if mini(hoe_produce[id], inventory.quantity(id)) > 0:
				return id
		return ""
	for id: String in inventory.catalog:
		if inventory.harvested_quantity(id) > 0:
			return id
	return ""

## 호미 수확 세 번을 마쳤고 가방에 호미로 거둔 작물이 남아 있다.
func can_deliver_hoe_crop(inventory: RefCounted) -> bool:
	return not hoe_crop_for_delivery(inventory).is_empty()

## 호미로 거둔 작물 하나를 이장님께 건네고 호미 수업을 마친다.
func deliver_hoe_crop(inventory: RefCounted) -> bool:
	var id := hoe_crop_for_delivery(inventory)
	if id.is_empty() or not inventory.remove_item(id, 1):
		return false
	if hoe_produce.has(id):
		hoe_produce[id] -= 1
		if hoe_produce[id] <= 0:
			hoe_produce.erase(id)
	inventory.progression.record_delivery({id: 1} as Dictionary[String, int], "headman")
	hoe_delivered = true
	inventory.progression.complete_request(HOE_MISSION)
	hoe_lesson_changed.emit()
	return true

func can_offer_wood_request() -> bool:
	return wood == Wood.NONE and hoe_delivered

func expect_wood_request() -> bool:
	if not can_offer_wood_request():
		return false
	wood = Wood.EXPECTED
	wood_request_changed.emit()
	return true

## 농장에서 부탁을 듣고 수락한다. 호미 사용감은 다음에 가게에서 따로 듣는다.
func accept_wood_request() -> void:
	if wood != Wood.EXPECTED:
		return
	wood = Wood.ACCEPTED
	wood_request_changed.emit()

func can_accept_at_counter(inventory: RefCounted) -> bool:
	return wood == Wood.NONE and not wood_delivered(inventory) and inventory.progression.history.count("chop", "young_tree") > 0

func accept_at_counter(inventory: RefCounted) -> bool:
	if not can_accept_at_counter(inventory):
		return false
	wood = Wood.ACCEPTED
	wood_request_changed.emit()
	return true

func wood_active(inventory: RefCounted) -> bool:
	return wood == Wood.ACCEPTED and inventory.paid_request_amount(WOOD_MISSION) == 0

func wood_delivered(inventory: RefCounted) -> bool:
	return inventory.paid_request_amount(WOOD_MISSION) > 0

func has_chopping_tool(inventory: RefCounted) -> bool:
	return CHOPPING_TOOLS.any(func(id: String) -> bool: return inventory.quantity(id) > 0)

func wood_in_bag(inventory: RefCounted) -> int:
	return mini(inventory.quantity(WOOD_ID), WOOD_GOAL)

func wood_price(inventory: RefCounted) -> int:
	var regular: int = inventory.catalog[WOOD_ID].sell_price * WOOD_GOAL
	return RequestRewards.round_up(regular + floori(regular * 0.5))

func basket(inventory: RefCounted) -> Dictionary[String, int]:
	var items: Dictionary[String, int] = {}
	var crop: Resource = inventory.catalog[seed_id()].crop
	var remaining := QUANTITY
	for id: String in [crop.id, crop.rare_id]:
		var take := mini(remaining, inventory.quantity(id))
		if take > 0:
			items[id] = take
			remaining -= take
	return items

func count_items(items: Dictionary) -> int:
	var count := 0
	for amount: int in items.values():
		count += amount
	return count

func price(inventory: RefCounted, items: Dictionary) -> int:
	if not active(inventory) or count_items(items) != QUANTITY:
		return 0
	var regular: int = inventory.sale_quote(items)
	return RequestRewards.round_up(regular + floori(regular * 0.5))
