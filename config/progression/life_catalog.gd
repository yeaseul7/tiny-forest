extends RefCounted

const Item := preload("res://config/item_definition.gd")
const Recipe := preload("res://config/progression/recipe.gd")
const Shape := preload("res://config/placement_shape.gd")

# 목공소 진열 순서와 완성품 가격. 기존 저장의 제작법 복원을 위해 재료는 남긴다.
const WOODY_PRICES := {
	"garden_lamp": 60, "platform": 150, "chest_upgrade": 150,
	"stall": 300, "pavilion": 600, "market_bell": 500,
	"chair": 80, "log_bench": 180,
}

# 도면은 한 번만 구입한다. 강화와 건축은 기존 제작법의 재료에 공임을 더한다.
const WOODY_RECIPES := {
	"recipe_felling_axe": 90, "recipe_plank": 50, "recipe_sap_tap": 120,
	"recipe_kiln": 200, "recipe_beam": 150,
}
const WOODY_UPGRADES := {"master_axe": 500}
const WOODY_BUILDINGS := {"treehouse": 1200}
const WORKSHOP := {
	"완성품": WOODY_PRICES, "제작법": WOODY_RECIPES,
	"도구 강화": WOODY_UPGRADES, "건축 의뢰": WOODY_BUILDINGS,
}

# 재료가 없는 항목은 필드에서 얻는다.
const ITEMS := {
	"nursery": {
		"skill": "farming", "level": 3, "kind": "field", "icon": preload("res://assets/items/life/nursery.png"), "world": preload("res://assets/structures/life/nursery.png"), "materials": {"wood": 3, "vine": 1},
		"title": "모종판", "description": "씨앗을 맡겨 미리 키워요."
	},
	"seed_press": {
		"skill": "farming", "level": 4, "kind": "field", "icon": preload("res://assets/items/life/seed_press.png"), "world": preload("res://assets/structures/life/seed_press.png"), "materials": {"wood": 4, "pebble": 2},
		"title": "채종대", "description": "일반 작물 두 개로 씨앗 한 봉을 만들어요."
	},
	"greenhouse": {
		"skill": "farming", "level": 5, "kind": "field", "icon": preload("res://assets/items/life/greenhouse.png"), "world": preload("res://assets/structures/life/greenhouse.png"), "materials": {"wood": 15, "vine": 6, "pebble": 4},
		"title": "작은 온실", "description": "계절에 관계없이 네 포기를 키워요."
	},
	"plank": {
		"kind": "mat", "icon": preload("res://assets/items/life/plank.png"), "materials": {"wood": 2},
		"title": "판재", "description": "가구를 만드는 넓은 판이에요."
	},
	"chair": {
		"kind": "field", "icon": preload("res://assets/items/life/chair.png"), "world": preload("res://assets/structures/life/chair.png"), "materials": {"plank": 2, "vine": 1},
		"title": "나무 의자", "description": "앉아서 잠시 기력을 회복해요."
	},
	"sap_tap": {
		"kind": "field", "icon": preload("res://assets/items/life/sap_tap.png"), "world": preload("res://assets/structures/life/sap_tap.png"), "materials": {"plank": 1, "vine": 2},
		"title": "수액통", "description": "나무에 달면 다음 날 수액이 모여요."
	},
	"sap": {
		"kind": "raw", "icon": preload("res://assets/items/life/sap.png"),
		"title": "나무 수액", "description": "수액통에서 받아 시럽을 만들어요."
	},
	"syrup": {
		"kind": "food", "icon": preload("res://assets/items/life/syrup.png"), "stamina": 20,
		"title": "수액 시럽", "description": "모닥불에서 수액을 졸여요."
	},
	"hardwood": {
		"kind": "raw", "icon": preload("res://assets/items/life/hardwood.png"),
		"title": "단단한 목재", "description": "큰 나무를 베면 함께 얻어요."
	},
	"kiln": {
		"kind": "field", "icon": preload("res://assets/items/life/kiln.png"), "world": preload("res://assets/structures/life/kiln.png"), "materials": {"pebble": 5, "wood": 2},
		"title": "숯가마", "description": "목재 2개를 60초 동안 구워 숯 3개를 만들어요."
	},
	"charcoal": {
		"kind": "raw", "icon": preload("res://assets/items/life/charcoal.png"),
		"title": "숯", "description": "15분간 타요. 요리 시간은 20% 줄고 음식은 60초 뒤에 타요."
	},
	"log_bench": {
		"kind": "field", "icon": preload("res://assets/items/life/log_bench.png"), "world": preload("res://assets/structures/life/log_bench.png"), "materials": {"hardwood": 2, "plank": 2},
		"title": "원목 벤치", "description": "야외에서 편히 쉬어요."
	},
	"master_axe": {
		"kind": "tool", "icon": preload("res://assets/items/life/master_axe.png"), "materials": {"felling_axe": 1, "hardwood": 2, "vine": 2},
		"title": "장인의 도끼", "description": "큰 나무 앞에서 E로 긴 원목을 선택해요."
	},
	"timber": {
		"kind": "raw", "icon": preload("res://assets/items/life/timber.png"),
		"title": "긴 원목", "description": "장인의 도끼로 얻는 들보 재료예요."
	},
	"beam": {
		"kind": "mat", "icon": preload("res://assets/items/life/beam.png"), "materials": {"timber": 1},
		"title": "큰 들보", "description": "오두막을 받치는 들보예요."
	},
	"treehouse": {
		"kind": "field", "icon": preload("res://assets/items/life/treehouse.png"), "world": preload("res://assets/structures/life/treehouse.png"), "materials": {"beam": 3, "plank": 4, "vine": 3},
		"title": "나무 위 오두막", "description": "큰 나무나 기둥 위에 짓는 쉼터예요."
	},
	"meadow_flower": {
		"skill": "foraging", "level": 2, "kind": "raw", "icon": preload("res://assets/items/life/meadow_flower.png"),
		"title": "들꽃", "description": "들판에서 꺾어 꽃다발을 만들어요."
	},
	"herb": {
		"skill": "foraging", "level": 2, "kind": "raw", "icon": preload("res://assets/items/life/herb.png"),
		"title": "향긋한 들풀", "description": "차로 우릴 수 있는 향긋한 풀이에요."
	},
	"bouquet": {
		"skill": "foraging", "level": 2, "kind": "mat", "icon": preload("res://assets/items/life/bouquet.png"), "materials": {"meadow_flower": 2, "vine": 1}, "price": 12,
		"title": "꽃다발", "description": "이웃에게 선물할 수 있어요."
	},
	"tea": {
		"skill": "foraging", "level": 2, "kind": "food", "icon": preload("res://assets/items/life/tea.png"), "materials": {"herb": 2}, "stamina": 15,
		"title": "허브차", "description": "들풀로 우린 차예요."
	},
	"oyster": {
		"skill": "foraging", "level": 3, "kind": "raw", "icon": preload("res://assets/items/life/oyster.png"),
		"title": "느타리버섯", "description": "비가 오면 나무 그늘에 더 많이 돋아요."
	},
	"shiitake": {
		"skill": "foraging", "level": 3, "kind": "raw", "icon": preload("res://assets/items/life/shiitake.png"),
		"title": "표고버섯", "description": "나무와 그루터기 주변을 살펴보세요."
	},
	"skewer": {
		"skill": "foraging", "level": 3, "kind": "food", "icon": preload("res://assets/items/life/skewer.png"), "materials": {"oyster": 1, "shiitake": 1, "twig": 1}, "stamina": 25,
		"title": "버섯 꼬치", "description": "두 가지 버섯을 한 꼬치에 꿰어요."
	},
	"dryer": {
		"skill": "foraging", "level": 3, "kind": "field", "icon": preload("res://assets/items/life/dryer.png"), "world": preload("res://assets/structures/life/dryer.png"), "materials": {"twig": 5, "vine": 2},
		"title": "건조대", "description": "버섯을 말려 팔 수 있어요."
	},
	"dried": {
		"skill": "foraging", "level": 3, "kind": "raw", "icon": preload("res://assets/items/life/dried.png"), "price": 16,
		"title": "말린 버섯", "description": "건조대에서 말린 판매용 버섯이에요."
	},
	"honey": {
		"skill": "foraging", "level": 4, "kind": "raw", "icon": preload("res://assets/items/life/honey.png"),
		"title": "들꿀", "description": "벌집이나 벌통에서 모아요."
	},
	"wax": {
		"skill": "foraging", "level": 4, "kind": "raw", "icon": preload("res://assets/items/life/wax.png"),
		"title": "밀랍", "description": "벌집에서 얻는 초 재료예요."
	},
	"candy": {
		"skill": "foraging", "level": 4, "kind": "food", "icon": preload("res://assets/items/life/candy.png"), "materials": {"honey": 1}, "stamina": 20,
		"title": "꿀사탕", "description": "들꿀로 만든 사탕이에요."
	},
	"honey_cookie": {
		"skill": "foraging", "level": 4, "kind": "food", "icon": preload("res://assets/items/life/honey_cookie.png"), "materials": {"syrup": 1, "honey": 1}, "stamina": 30,
		"title": "꿀시럽 과자", "description": "수액 시럽과 들꿀로 만들어요. 우디 곁에서 E로 선물해요."
	},
	"candle": {
		"skill": "foraging", "level": 4, "kind": "mat", "icon": preload("res://assets/items/life/candle.png"), "materials": {"wax": 1, "twig": 1},
		"title": "밀랍초", "description": "정원등에 넣으면 밤나방이 찾아와요."
	},
	"berry_bush": {
		"skill": "foraging", "level": 5, "kind": "field", "icon": preload("res://assets/items/life/berry_bush.png"), "world": preload("res://assets/structures/life/berry_bush.png"),
		"title": "산딸기 모종", "description": "야생 덤불에서 떠서 옮겨 심어요."
	},
	"flower_patch": {
		"skill": "foraging", "level": 5, "kind": "field", "icon": preload("res://assets/items/life/flower_patch.png"), "world": preload("res://assets/structures/life/flower_patch.png"),
		"title": "야생화 씨앗", "description": "들꽃에서 받아 벌통 옆에 심어요."
	},
	"hive": {
		"skill": "foraging", "level": 5, "kind": "field", "icon": preload("res://assets/items/life/hive.png"), "world": preload("res://assets/structures/life/hive.png"), "materials": {"wood": 5, "vine": 2},
		"title": "토종 벌통", "description": "꽃이 피는 계절에 꽃 옆에서 꿀을 얻어요."
	},
	"gate": {
		"kind": "field", "icon": preload("res://assets/items/life/gate.png"), "world": preload("res://assets/structures/life/gate.png"), "materials": {"wood": 3, "vine": 1},
		"title": "나무 대문", "description": "울타리 사이에 놓는 자동문이에요."
	},
	"path_stone": {
		"kind": "field", "icon": preload("res://assets/items/life/path_stone.png"), "world": preload("res://assets/structures/life/path_stone.png"), "materials": {"pebble": 1},
		"title": "디딤돌길", "description": "걸어 다닐 수 있는 돌길이에요."
	},
	"platform": {
		"kind": "field", "icon": preload("res://assets/items/life/platform.png"), "world": preload("res://assets/structures/life/platform.png"), "materials": {"wood": 6, "vine": 2},
		"title": "등불 평상", "description": "저녁에 불이 켜지는 쉼터예요."
	},
	"garden_lamp": {
		"kind": "field", "icon": preload("res://assets/items/life/garden_lamp.png"), "world": preload("res://assets/structures/life/garden_lamp.png"), "materials": {"wood": 2, "pebble": 1},
		"title": "정원등", "description": "해가 지면 자동으로 켜져요."
	},
	"flowerbed": {
		"kind": "field", "icon": preload("res://assets/items/life/flowerbed.png"), "world": preload("res://assets/structures/life/flowerbed.png"), "materials": {"twig": 3, "weed": 1},
		"title": "화단", "description": "농장에 작은 꽃밭을 꾸며요."
	},
	"chest_upgrade": {
		"kind": "mat", "icon": preload("res://assets/items/life/chest_upgrade.png"), "materials": {"wood": 6, "vine": 2},
		"title": "상자 확장", "description": "상자 앞에서 E로 24칸까지 확장해요."
	},
	"stall": {
		"kind": "field", "icon": preload("res://assets/items/life/stall.png"), "world": preload("res://assets/structures/life/stall.png"), "materials": {"wood": 6, "vine": 2},
		"title": "길가 좌판", "description": "직접 기른 작물을 세 개까지 진열해요."
	},
	"pavilion": {
		"kind": "field", "icon": preload("res://assets/items/life/pavilion.png"), "world": preload("res://assets/structures/life/pavilion.png"), "materials": {"wood": 10, "pebble": 4},
		"title": "정자", "description": "이웃과 함께 쉬는 공간이에요."
	},
	"market_bell": {
		"kind": "field", "icon": preload("res://assets/items/life/market_bell.png"), "world": preload("res://assets/structures/life/market_bell.png"), "materials": {"wood": 8, "vine": 4},
		"title": "장터 종", "description": "저녁에 울려 이웃을 초대해요."
	},
}

static func service(id: String) -> bool:
	return WOODY_UPGRADES.has(id) or WOODY_BUILDINGS.has(id)

static func workshop_offer(id: String) -> bool:
	return WOODY_PRICES.has(id) or WOODY_RECIPES.has(id) or service(id)

static func products() -> Dictionary[String, Resource]:
	var result: Dictionary[String, Resource] = {}
	for id: String in ITEMS:
		var entry: Dictionary = ITEMS[id]
		var item := Item.new()
		if id == "master_axe":
			item = preload("res://config/items/felling_axe.tres").duplicate()
			item.tilling_tool = item.tilling_tool.duplicate(true)
			item.held_texture = preload("res://assets/items/life/master_axe_held.png")
			item.work_texture = preload("res://assets/items/life/master_axe_work.png")
			item.sprite_frames = preload("res://assets/items/life/master_axe_frames.tres")
			item.tilling_tool.axe_grade = 3
			item.tilling_tool.work_duration = 3.0
			item.tilling_tool.action_durations["split"] = 1.0
			item.tilling_tool.tool_name = entry.title
			item.buy_price = 0
		elif entry.kind == "food":
			item.kind = Item.Kind.FOOD
			item.stamina_gain = entry.stamina
			item.consumable = true
		else:
			item.kind = Item.Kind.MATERIAL
		item.id = id
		item.icon = entry.icon
		item.display_name = entry.title
		item.description = entry.description
		item.buy_price = WOODY_PRICES.get(id, 0)
		item.sell_price = entry.get("price", 0)
		result[id] = item
	return result

static func recipes(items: Dictionary) -> Array[Resource]:
	var result: Array[Resource] = []
	for id: String in ITEMS:
		var entry: Dictionary = ITEMS[id]
		if not entry.has("materials"):
			continue
		var recipe := Recipe.new()
		recipe.id = "recipe_" + id
		recipe.product = items[id]
		recipe.category = "설치물" if entry.kind == "field" else ("벌목 도구" if entry.kind == "tool" else "자원 가공품")
		recipe.skill = entry.get("skill", "")
		recipe.required_level = entry.get("level", 1)
		recipe.learn_on_level = not recipe.skill.is_empty()
		recipe.available = not WOODY_PRICES.has(id) and not service(id)
		recipe.initial = recipe.available and not recipe.learn_on_level and not WOODY_RECIPES.has(recipe.id)
		recipe.listed_in_shop = false
		recipe.materials.assign(entry.materials)
		recipe.icon = preload("res://assets/ui/recipe_scroll.png")
		recipe.description = entry.description
		result.append(recipe)
	return result
