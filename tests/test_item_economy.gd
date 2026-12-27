extends SceneTree

const Inventory := preload("res://features/inventory/inventory.gd")
const Initial := preload("res://config/initial_inventory.tres")
const Cooked := preload("res://config/cooked_food.gd")
const Preserves := preload("res://features/progression/preserves.gd")
const Field := preload("res://features/progression/life_field.gd")
var inv := Inventory.new(Initial)
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func margin(product: String, count: int, materials: Dictionary, minimum := 1) -> void:
	var net: int = inv.catalog[product].sell_price * count
	for id: String in materials:
		var price: int = inv.catalog[id].sell_price
		check(price > 0, product + " 재료 단가 " + id)
		net -= materials[id] * price
	check(net >= minimum, "%s 재료 판매액 차감 후 %d원" % [product, net])

func _initialize() -> void:
	var cash := inv.money
	for id: String in inv.catalog:
		var item: Resource = inv.catalog[id]
		var price: int = item.sell_price
		check(inv.SHOP.accepts_sale(item) == (price > 0), id + " 툴팁과 판매 자격 일치")
		if item.crop != null:
			var crop: Resource = item.crop
			var unit: int = crop.produce_sell_price
			var revenue: int = unit * crop.harvests_per_plant
			check(inv.catalog[crop.rare_id].sell_price == unit * 2, id + " 희귀 판매가")
			if crop.parent_crop.is_empty():
				check(item.buy_price > 0 and revenue > item.buy_price, id + " 일반 한 작기 흑자")
			else:
				var base: int = inv.catalog[crop.parent_crop].sell_price
				check(revenue > 3 * base, id + " 일반과 희귀를 투입한 첫 연구도 한 작기 흑자")
		if item is Cooked:
			margin(id, 1, item.materials())
		if price == 0:
			continue
		check(not inv.SHOP.offers(item) and not inv.progression.Life.workshop_offer(id), id + " 구매 후 즉시 재판매 방지")
		check(inv.add_item(id, 2) and inv.sale_quote({id: 2}) == price * 2, id + " 판매 견적")
		check(inv.sell({id: 2}) and inv.quantity(id) == 0, id + " 일괄 판매")
		cash += price * 2
		check(inv.money == cash and not inv.sell({id: 1}), id + " 정산과 중복 판매 방지")
	for recipe: Resource in inv.progression.recipes.values():
		if recipe.available and inv.SHOP.accepts_sale(recipe.product):
			margin(recipe.product.id, recipe.output_count, recipe.materials)
	for recipe: Dictionary in Preserves.RECIPES.values():
		for source: String in recipe.products:
			margin(recipe.products[source], 1, {source: 1}, recipe.days * 15)
	margin("charcoal", Field.KILN_YIELD, {"wood": Field.KILN_WOOD})
	margin("split_firewood", 4, {"wood": 1})
	margin("syrup", 1, {"sap": 1})
	margin("tea", 1, {"dried_herbs": 1})
	for id in ["oyster", "shiitake"]:
		margin("dried", 1, {id: 1})
	for id in preload("res://features/progression/forest_forage.gd").ROOTS:
		margin("dried_herbs", 1, {id: 1})
	for id in ["snack", "lunchbox", "hoe", "workbench", "spinach_seed", "chestnut_bundle"]:
		check(not inv.SHOP.accepts_sale(inv.catalog[id]), id + " 비매품 보호")
	var restored := Inventory.new(Initial)
	check(restored.restore_snapshot(inv.snapshot()) and restored.money == cash and restored.sale_income == inv.sale_income, "전체 판매 후 자금과 누적 판매액 복원")
	print("품목 경제 검증 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)
