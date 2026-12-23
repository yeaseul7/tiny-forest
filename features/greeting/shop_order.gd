extends RefCounted

const WOOD_ID := "wood"
const CHOPPING_TOOLS: Array[String] = ["axe", "felling_axe", "master_axe"]

const RequestRewards := preload("res://config/request_rewards.gd")
const RECEIPT := "shop_first_order"
const CROP_ID := "spinach"
const QUANTITY := 3

var accepted := false
var declined := false

func active(inventory: RefCounted) -> bool:
	return accepted and inventory.paid_request_amount(RECEIPT) == 0

func basket(inventory: RefCounted) -> Dictionary[String, int]:
	return inventory.harvest_for_delivery(CROP_ID, QUANTITY, false)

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
