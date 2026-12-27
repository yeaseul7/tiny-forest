extends RefCounted

# 한 시설에는 한 번에 한 품목만 담는다. 완성 처리와 수령은 분리한다.
const RECIPES := {
	"kimchi_stand": {"days": 2, "action": "ferment", "products": {"young_radish": "young_radish_kimchi", "autumn_radish": "kkakdugi"}},
	"pickle_tub": {"days": 2, "action": "preserve", "products": {"cucumber": "pickled_cucumber"}},
	"juice_press": {"days": 1, "action": "preserve", "products": {"apple": "apple_juice", "premium_apple": "apple_juice", "grape": "grape_juice"}},
	"persimmon_rack": {"days": 3, "action": "preserve", "products": {"persimmon": "dried_persimmon", "premium_persimmon": "dried_persimmon"}},
	"plum_jar": {"days": 3, "action": "ferment", "products": {"plum": "plum_syrup", "premium_plum": "plum_syrup"}},
}

static func valid(site: Dictionary, day: int) -> bool:
	if not site.has("ingredient"):
		return not site.has("finished")
	if not RECIPES.has(site.id) or not site.get("finished") is bool or not site.ingredient is String:
		return false
	if not RECIPES[site.id].products.has(site.ingredient) or site.last < 0 or site.last > day:
		return false
	return not site.finished or day >= site.last + RECIPES[site.id].days

static func product(site: Dictionary) -> String:
	return RECIPES[site.id].products[site.ingredient]

static func finish(sites: Dictionary, day: int, inv: RefCounted) -> void:
	for site: Dictionary in sites.values():
		if not site.has("ingredient") or site.finished:
			continue
		var recipe: Dictionary = RECIPES[site.id]
		if day >= site.last + recipe.days:
			site.finished = true
			inv.progression.record_action(recipe.action, product(site), site.id)
