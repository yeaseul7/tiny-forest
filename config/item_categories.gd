extends RefCounted

# 화면에서 물건을 찾는 기준이다. 판매 자격·중첩 한도·작업 판정에는 쓰지 않는다.
const Item := preload("res://config/item_definition.gd")
const ALL := "전체"
const GROUPS := {
	"재배": ["씨앗·모종", "비료·약제"],
	"도구": ["농기구", "벌목 도구"],
	"수확물": ["일반", "희귀"],
	"재료": ["자연 재료", "목재·연료", "가공·묶음"],
	"설치물": ["생산·가공", "가구·보관", "길·울타리", "건축·장식"],
	"음식": ["간식·요리", "구이"],
}
const BUY := [ALL, "재배", "도구", "재료", "설치물", "음식"]
const SELL := [ALL, "수확물", "재료", "음식"]
const BAG := [ALL, "재배", "도구", "수확물", "재료", "설치물", "음식"]

static func subgroup(item: Resource) -> String:
	if preload("res://config/material_bundles.gd").is_bundle(item.id):
		return "가공·묶음"
	match item.id:
		"berry_bush", "flower_patch", "peach_sapling", "plum_sapling", "apple_sapling", "persimmon_sapling", "yuzu_sapling": return "씨앗·모종"
		"pesticide": return "비료·약제"
		"axe", "felling_axe", "master_axe": return "벌목 도구"
		"wood", "hardwood", "timber", "plank", "beam", "split_firewood", "charcoal": return "목재·연료"
		"mountain_herb_pack", "dried_herbs", "dried", "log_pile", "twig_bundle", "candle", "bouquet": return "가공·묶음"
		"workbench", "sprinkler", "bamboo_stake", "grape_trellis", "bird_net", "advanced_sprinkler", "chopping_block", "campfire", "nursery", "seed_press", "cultivar_bench", "greenhouse", "expanded_greenhouse", "hotbed", "large_composter", "frost_cover", "sap_tap", "kiln", "dryer", "herb_dryer", "herb_pot", "mushroom_log", "oak_sapling", "chestnut_sapling", "walnut_sapling", "mushroom_patch", "berry_grove", "nectar_garden", "eco_pond", "hive": return "생산·가공"
		"camp_bed", "chair", "log_bench", "wooden_chest", "chest_upgrade": return "가구·보관"
		"wooden_fence", "gate", "path_stone": return "길·울타리"
		"treehouse", "platform", "garden_lamp", "flowerbed", "stall", "pavilion", "market_bell": return "건축·장식"
	match item.kind:
		Item.Kind.SEED, Item.Kind.SEEDLING: return "씨앗·모종"
		Item.Kind.FERTILIZER: return "비료·약제"
		Item.Kind.TOOL: return "농기구"
		Item.Kind.CROP: return "희귀" if item.is_rare_produce else "일반"
		Item.Kind.FOOD: return "구이" if item.id == "grilled_deodeok" or item.id.begins_with("roast_") else "간식·요리"
		Item.Kind.STORAGE: return "가구·보관"
		Item.Kind.WORKBENCH: return "생산·가공"
	return "자연 재료"

static func group(item: Resource) -> String:
	var sub := subgroup(item)
	for key: String in GROUPS:
		if sub in GROUPS[key]:
			return key
	return ""
