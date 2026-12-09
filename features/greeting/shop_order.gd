extends RefCounted

signal hoe_lesson_changed
signal wood_request_changed

# 호미 수확을 마치면 사장님이 농장으로 찾아와 작업대 수리용 목재를 부탁한다. 완료는 영수증으로 판정한다.
enum Wood { NONE, EXPECTED, ACCEPTED }
const WOOD_MISSION := "shop_wood_order"
const WOOD_ID := "wood"
const WOOD_GOAL := 5
const CHOPPING_TOOLS: Array[String] = ["axe", "felling_axe"]

const RECEIPT := "shop_first_order"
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
var hoe_harvests := -1 # 의뢰를 수락한 뒤부터 수확을 센다.
var hoe_followup_seen := false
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

func can_offer_wood_request() -> bool:
	return wood == Wood.NONE and hoe_harvests == HOE_GOAL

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
	return regular + floori(regular * 0.5)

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
