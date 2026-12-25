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
	"forage_basket": {
		"skill": "foraging", "level": 6, "kind": "tool", "category": "농기구",
		"materials": {"twig": 4, "vine": 2}, "icon": preload("res://assets/items/life/forage_basket.png"),
		"frames": preload("res://assets/items/life/forage_basket_frames.tres"),
		"title": "채집 바구니", "description": "E로 상하좌우의 산과일을 한 번에 담아요."
	},
	"wild_cherry": {
		"skill": "foraging", "level": 6, "kind": "mat", "price": 6,
		"icon": preload("res://assets/items/life/wild_cherry.png"),
		"title": "산벚 열매", "description": "봄에 숲 가장자리의 가지에 열려요."
	},
	"black_raspberry": {
		"skill": "foraging", "level": 6, "kind": "mat", "price": 6,
		"icon": preload("res://assets/items/life/black_raspberry.png"),
		"title": "복분자", "description": "여름에 덤불 속에서 검게 익어요."
	},
	"wild_grape": {
		"skill": "foraging", "level": 6, "kind": "mat", "price": 6,
		"icon": preload("res://assets/items/life/wild_grape.png"),
		"title": "머루", "description": "가을에 숲속 덩굴에 송이로 열려요."
	},
	"rosehip": {
		"skill": "foraging", "level": 6, "kind": "mat", "price": 6,
		"icon": preload("res://assets/items/life/rosehip.png"),
		"title": "찔레 열매", "description": "겨울에 눈 쌓인 가시덤불에서 찾아요."
	},
	"fruit_basket": {
		"skill": "farming", "level": 6, "kind": "tool", "category": "농기구",
		"materials": {"twig": 4, "vine": 2}, "icon": preload("res://assets/items/life/fruit_basket.png"),
		"frames": preload("res://assets/items/life/fruit_basket_frames.tres"),
		"title": "과일 바구니", "description": "E로 상하좌우의 익은 과일을 한 번에 따요."
	},
	"fruit_pole": {
		"skill": "farming", "level": 6, "kind": "tool", "category": "농기구",
		"materials": {"wood": 2, "vine": 1}, "icon": preload("res://assets/items/life/fruit_pole.png"),
		"frames": preload("res://assets/items/life/fruit_pole_frames.tres"),
		"title": "과일 따는 장대", "description": "E로 앞 두 칸 안의 가까운 과일을 따요."
	},
	"peach_sapling": {
		"skill": "farming", "level": 6, "kind": "field", "buy": 100,
		"icon": preload("res://assets/items/life/peach_sapling.png"), "world": preload("res://assets/structures/life/peach_sapling.png"),
		"title": "복숭아 묘목", "description": "5일이면 자라요. 여름에는 3일마다 복숭아가 열려요."
	},
	"peach": {
		"kind": "mat", "price": 30, "icon": preload("res://assets/items/life/peach.png"),
		"title": "복숭아", "description": "여름에 나무에서 딴 복숭아예요."
	},
	"plum_sapling": {
		"skill": "farming", "level": 6, "kind": "field", "buy": 100,
		"icon": preload("res://assets/items/life/plum_sapling.png"), "world": preload("res://assets/structures/life/plum_sapling.png"),
		"title": "매실 묘목", "description": "5일이면 자라요. 봄에는 3일마다 열매가 열려요."
	},
	"plum": {
		"kind": "mat", "price": 30, "icon": preload("res://assets/items/life/plum.png"),
		"title": "매실", "description": "봄에 나무에서 딴 매실이에요."
	},
	"apple_sapling": {
		"skill": "farming", "level": 6, "kind": "field", "buy": 100,
		"icon": preload("res://assets/items/life/apple_sapling.png"), "world": preload("res://assets/structures/life/apple_sapling.png"),
		"title": "사과 묘목", "description": "7일이면 자라요. 가을에는 3일마다 열매가 열려요."
	},
	"apple": {
		"kind": "mat", "price": 30, "icon": preload("res://assets/items/life/apple.png"),
		"title": "사과", "description": "가을에 나무에서 딴 사과예요."
	},
	"persimmon_sapling": {
		"skill": "farming", "level": 6, "kind": "field", "buy": 100,
		"icon": preload("res://assets/items/life/persimmon_sapling.png"), "world": preload("res://assets/structures/life/persimmon_sapling.png"),
		"title": "감 묘목", "description": "7일이면 자라요. 가을에는 4일마다 열매가 열려요."
	},
	"persimmon": {
		"kind": "mat", "price": 30, "icon": preload("res://assets/items/life/persimmon.png"),
		"title": "감", "description": "가을에 나무에서 딴 감이에요."
	},
	"yuzu_sapling": {
		"skill": "farming", "level": 6, "kind": "field", "buy": 100,
		"icon": preload("res://assets/items/life/yuzu_sapling.png"), "world": preload("res://assets/structures/life/yuzu_sapling.png"),
		"title": "유자 묘목", "description": "7일이면 자라요. 겨울에는 4일마다 열매가 열려요."
	},
	"yuzu": {
		"kind": "mat", "price": 30, "icon": preload("res://assets/items/life/yuzu.png"),
		"title": "유자", "description": "겨울에 나무에서 딴 유자예요."
	},
	"mulberry": {
		"skill": "foraging", "level": 6, "kind": "mat", "price": 6, "icon": preload("res://assets/items/life/mulberry.png"),
		"title": "오디", "description": "여름에 뽕나무 아래에서 주워요."
	},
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
		elif entry.kind == "tool":
			item.kind = Item.Kind.TOOL
			item.sprite_frames = entry.frames
			item.held_texture = item.sprite_frames.get_frame_texture(&"carry", 0)
			item.work_texture = item.sprite_frames.get_frame_texture(&"pick", 0)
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
		item.buy_price = WOODY_PRICES.get(id, entry.get("buy", 0))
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
		recipe.category = "설치물" if entry.kind == "field" else (entry.get("category", "벌목 도구") if entry.kind == "tool" else "자원 가공품")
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
