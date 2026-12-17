extends RefCounted

signal rare_request_changed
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
# 이전 저장과 호환되는 수락 표시다. -1은 수락 전, 0 이상은 수락 후다.
var hoe_harvests := -1
# 희귀 채소를 건넨 순간에 품질별 사례를 계산한다.
var rare_payment := 0
var rare_delivered := false
var wood := Wood.NONE
var terms: Dictionary:
	get: return BY_SEASON[season]

func seed_id() -> String:
	return String(terms.id) + "_seed"

func active(inventory: RefCounted) -> bool:
	return accepted and BY_SEASON.has(season) and inventory.paid_request_amount(RECEIPT) == 0

func can_offer_rare_request(inventory: RefCounted) -> bool:
	return hoe_harvests < 0 and inventory.paid_request_amount(RECEIPT) > 0

func accept_rare_request(inventory: RefCounted) -> bool:
	if not can_offer_rare_request(inventory):
		return false
	hoe_harvests = 0
	rare_request_changed.emit()
	return true

## 희귀 채소를 부탁받은 뒤 이장님께 전달하기 전까지.
func rare_request_active() -> bool:
	return hoe_harvests >= 0 and not rare_delivered

func rare_crop_for_delivery(inventory: RefCounted) -> String:
	if rare_request_active():
		for id: String in inventory.catalog:
			if inventory.catalog[id].is_rare_produce and inventory.harvested_quantity(id) > 0:
				return id
	return ""

func can_deliver_rare_crop(inventory: RefCounted) -> bool:
	return not rare_crop_for_delivery(inventory).is_empty()

func deliver_rare_crop(inventory: RefCounted) -> bool:
	var id := rare_crop_for_delivery(inventory)
	if id.is_empty() or not inventory.deliver_rare_harvest(id):
		return false
	rare_payment = inventory.catalog[id].sell_price * 2
	rare_delivered = true
	rare_request_changed.emit()
	return true

func can_offer_wood_request(inventory: RefCounted) -> bool:
	return not wood_delivered(inventory) and (wood == Wood.EXPECTED or (wood == Wood.NONE and (
		inventory.paid_request_amount(RECEIPT) > 0 or rare_delivered or inventory.progression.history.count("chop", "young_tree") > 0)))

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
		var take := mini(remaining, inventory.harvested_quantity(id))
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
