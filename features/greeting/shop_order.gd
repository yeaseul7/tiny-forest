extends RefCounted

signal hoe_lesson_changed

const RECEIPT := "shop_first_order"
const QUANTITY := 3
const HOE_MISSION := "shop_hoe_lesson"
const HOE_GOAL := 3
const ONE_MORE_HEAD := "한 포기만 더 있으면 돼요.\n세 포기 모이면 한꺼번에 주세요!"
const BY_SEASON := {
	"spring": {"id": "young_radish", "portion": "열무 세 포기", "handover": "열무 %d포기 건네기", "one_more": ONE_MORE_HEAD},
	"summer": {"id": "cucumber", "portion": "오이 세 개", "handover": "오이 %d개 건네기", "one_more": "한 개만 더 있으면 돼요.\n세 개 모이면 한꺼번에 주세요!"},
	"autumn": {"id": "autumn_radish", "portion": "가을무 세 뿌리", "handover": "가을무 %d뿌리 건네기", "one_more": "한 뿌리만 더 있으면 돼요.\n세 뿌리 모이면 한꺼번에 주세요!"},
	"winter": {"id": "bomdong", "portion": "봄동 세 포기", "handover": "봄동 %d포기 건네기", "one_more": ONE_MORE_HEAD},
}

var season := ""
var accepted := false
var hoe_harvests := -1 # 의뢰를 수락한 뒤부터 수확을 센다.
var hoe_followup_seen := false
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

func record_harvest(tool_id: String) -> void:
	if tool_id == "hoe" and practicing_with_hoe():
		hoe_harvests += 1
		hoe_lesson_changed.emit()

func has_hoe_followup() -> bool:
	return hoe_harvests == HOE_GOAL and not hoe_followup_seen

func acknowledge_hoe_followup() -> void:
	if has_hoe_followup():
		hoe_followup_seen = true
		hoe_lesson_changed.emit()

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
	return regular + floori(regular * 0.5)
