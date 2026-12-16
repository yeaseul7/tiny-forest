extends RefCounted

signal hoe_lesson_changed
signal wood_request_changed

# ACCEPTED는 예전 카운터 납품, EXPECTED는 우디에게 안내받은 상태다.
enum Wood { NONE, EXPECTED, ACCEPTED, WOODY, REPAIRED }
const WOOD_MISSION := "shop_wood_order"
const WOOD_ID := "wood"
const WOOD_GOAL := 5
const CHOPPING_TOOLS: Array[String] = ["axe", "felling_axe"]

const RequestRewards := preload("res://config/request_rewards.gd")
const RECEIPT := "shop_first_order"
const GIFT_SEEDS := 5
const QUANTITY := 3
const HOE_GOAL := 3 # 이전 저장에 기록된 수확 횟수의 상한
const BY_SEASON := {
	"spring": {"id": "young_radish", "portion": "열무 세 포기"},
	"summer": {"id": "cucumber", "portion": "오이 세 개"},
	"autumn": {"id": "autumn_radish", "portion": "가을무 세 뿌리"},
	"winter": {"id": "bomdong", "portion": "봄동 세 포기"},
}

var season := ""
var accepted := false
var declined := false
# 호미 의뢰를 수락한 뒤부터 납품할 수확물을 기록한다. -1은 수락 전이다.
var hoe_harvests := -1
# 이장님께 호미로 거둔 작물을 전달했는지. 이전 저장의 '상점 주인에게 사용감 전하기' 완료도 같은 뜻으로 읽는다.
var hoe_delivered := false
var wood := Wood.NONE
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

## 호미 의뢰를 수락한 뒤 이장님께 전달하기 전까지.
func hoe_lesson_open() -> bool:
	return hoe_harvests >= 0 and not hoe_delivered

func record_harvest(tool_id: String, produce_id: String, history: RefCounted) -> void:
	if tool_id != "hoe" or not hoe_lesson_open() or produce_id.is_empty():
		return
	history.record("rooted", produce_id)
	hoe_harvests = mini(HOE_GOAL, hoe_harvests + 1)
	hoe_lesson_changed.emit()

## 수락 후 호미로 거둔 작물만 고른다. 여러 작물이 있으면 일반 품질을 먼저 전달한다.
func hoe_crop_for_delivery(inventory: RefCounted) -> String:
	if not hoe_lesson_open():
		return ""
	var rare := ""
	for id: String in inventory.catalog:
		if inventory.progression.history.rooted(id) <= 0 or inventory.harvested_quantity(id) == 0:
			continue
		if not inventory.catalog[id].is_rare_produce:
			return id
		rare = id
	return rare

func can_deliver_hoe_crop(inventory: RefCounted) -> bool:
	return not hoe_crop_for_delivery(inventory).is_empty()

func deliver_hoe_crop(inventory: RefCounted) -> bool:
	var id := hoe_crop_for_delivery(inventory)
	if id.is_empty() or not inventory.deliver_harvest(id, 1, "headman", true):
		return false
	hoe_delivered = true
	hoe_lesson_changed.emit()
	return true

func can_offer_wood_request(inventory: RefCounted) -> bool:
	return not wood_delivered(inventory) and (wood == Wood.EXPECTED or (wood == Wood.NONE and (
		inventory.paid_request_amount(RECEIPT) > 0 or hoe_delivered or inventory.progression.history.count("chop", "young_tree") > 0)))

func woody_active() -> bool:
	return wood == Wood.WOODY

func accept_at_woody(inventory: RefCounted) -> bool:
	if not can_offer_wood_request(inventory):
		return false
	wood = Wood.WOODY
	wood_request_changed.emit()
	return true

func hand_wood_to_woody(inventory: RefCounted) -> bool:
	if not woody_active() or wood_in_bag(inventory) < WOOD_GOAL or not inventory.remove_item(WOOD_ID, WOOD_GOAL):
		return false
	inventory.progression.record_delivery({WOOD_ID: WOOD_GOAL} as Dictionary[String, int], "woody")
	wood = Wood.REPAIRED
	wood_request_changed.emit()
	return true

func repair_payment_pending(inventory: RefCounted) -> bool:
	return wood == Wood.REPAIRED and not wood_delivered(inventory)

func repair_finished(inventory: RefCounted) -> bool:
	return wood == Wood.REPAIRED or wood_delivered(inventory)

func wood_delivered(inventory: RefCounted) -> bool:
	return inventory.paid_request_amount(WOOD_MISSION) > 0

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

func ready_to_deliver(inventory: RefCounted) -> bool:
	return active(inventory) and count_items(basket(inventory)) == QUANTITY

func price(inventory: RefCounted, items: Dictionary) -> int:
	if not active(inventory) or count_items(items) != QUANTITY:
		return 0
	var regular: int = inventory.sale_quote(items)
	return RequestRewards.round_up(regular + floori(regular * 0.5))
