extends RefCounted

const WOOD_ID := "wood"
const CHOPPING_TOOLS: Array[String] = ["axe", "felling_axe"]

const RequestRewards := preload("res://config/request_rewards.gd")
const RECEIPT := "shop_first_order"
const GIFT_SEEDS := 5
const QUANTITY := 3
const BY_SEASON := {
	"spring": {"id": "young_radish"},
	"summer": {"id": "cucumber"},
	"autumn": {"id": "autumn_radish"},
	"winter": {"id": "bomdong"},
}

var season := ""
var accepted := false
var declined := false
var terms: Dictionary:
	get: return BY_SEASON[season]

func seed_id() -> String:
	return String(terms.id) + "_seed"

func active(inventory: RefCounted) -> bool:
	return accepted and BY_SEASON.has(season) and inventory.paid_request_amount(RECEIPT) == 0

func basket(inventory: RefCounted) -> Dictionary[String, int]:
	return inventory.harvest_for_delivery(terms.id, QUANTITY, false)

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
	return RequestRewards.delivery_price(inventory.sale_quote(items))
