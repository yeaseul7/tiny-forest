extends RefCounted

const Item := preload("res://config/item_definition.gd")
const Recipe := preload("res://config/progression/recipe.gd")
const Shape := preload("res://config/placement_shape.gd")

# 목공소 진열 순서와 완성품 가격. 기존 저장의 제작법 복원을 위해 재료는 남긴다.
const WOODY_PRICES := {
	"garden_lamp": 60, "platform": 150, "chest_upgrade": 150,
	"stall": 300, "market_bell": 500,
	"chair": 80, "log_bench": 180,
}

# 도면은 한 번만 구입한다. 강화와 건축은 기존 제작법의 재료에 공임을 더한다.
const WOODY_RECIPES := {
	"recipe_felling_axe": 90, "recipe_plank": 50, "recipe_sap_tap": 120,
	"recipe_kiln": 200, "recipe_beam": 150,
}
const WOODY_UPGRADES := {"master_axe": 500}
const WOODY_BUILDINGS := {"treehouse": 1200, "pavilion": 600}
const WORKSHOP := {
	"완성품": WOODY_PRICES, "제작법": WOODY_RECIPES,
	"도구 강화": WOODY_UPGRADES, "건축 의뢰": WOODY_BUILDINGS,
}

# 재료가 없는 항목은 필드에서 얻는다.
const ITEMS := {
	"oak_sapling": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"acorn": 1},
		"icon": preload("res://assets/items/life/oak_sapling.png"), "world": preload("res://assets/structures/life/oak_sapling.png"),
		"title": "참나무 묘목", "description": "닷새 뒤 다 자라면 가을마다 도토리를 얻어요."
	},
	"chestnut_sapling": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"chestnut": 1},
		"icon": preload("res://assets/items/life/chestnut_sapling.png"), "world": preload("res://assets/structures/life/chestnut_sapling.png"),
		"title": "밤나무 묘목", "description": "닷새 뒤 다 자라면 가을마다 알밤을 얻어요."
	},
	"walnut_sapling": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"walnut": 1},
		"icon": preload("res://assets/items/life/walnut_sapling.png"), "world": preload("res://assets/structures/life/walnut_sapling.png"),
		"title": "호두나무 묘목", "description": "닷새 뒤 다 자라면 가을마다 호두를 얻어요."
	},
	"mushroom_patch": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"shiitake": 1, "wood": 1},
		"icon": preload("res://assets/items/life/mushroom_patch.png"), "world": preload("res://assets/structures/life/mushroom_patch.png"),
		"title": "버섯 군락", "description": "나무 그늘에서 비가 오거나 연못이 가까우면 이틀마다 표고가 자라요."
	},
	"berry_grove": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"wild_raspberry": 1, "vine": 1},
		"icon": preload("res://assets/items/life/berry_grove.png"), "world": preload("res://assets/structures/life/berry_grove.png"),
		"title": "산열매 군락", "description": "심은 다음 날부터 제철 산열매를 따요."
	},
	"nectar_garden": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"meadow_flower": 2, "vine": 1},
		"icon": preload("res://assets/items/life/nectar_garden.png"), "world": preload("res://assets/structures/life/nectar_garden.png"),
		"title": "밀원 정원", "description": "봄부터 가을까지 벌통에 꿀이 차고 낮에 나비가 찾아와요."
	},
	"eco_pond": {
		"skill": "foraging", "level": 10, "kind": "field", "materials": {"pebble": 4, "vine": 1, "wood": 2},
		"icon": preload("res://assets/items/life/eco_pond.png"), "world": preload("res://assets/structures/life/eco_pond.png"),
		"title": "생태 연못", "description": "주변을 촉촉하게 해요. 여름 낮에는 잠자리가 찾아와요."
	},
	"kimchi_stand": {
		"skill": "farming", "level": 8, "kind": "field", "materials": {"wood": 2, "pebble": 4},
		"icon": preload("res://assets/items/life/kimchi_stand.png"), "world": preload("res://assets/structures/life/kimchi_stand.png"),
		"title": "장독대", "description": "열무나 가을무 1개를 넣으면 이틀 뒤 김치가 익어요."
	},
	"pickle_tub": {
		"skill": "farming", "level": 8, "kind": "field", "materials": {"wood": 3, "pebble": 1},
		"icon": preload("res://assets/items/life/pickle_tub.png"), "world": preload("res://assets/structures/life/pickle_tub.png"),
		"title": "절임통", "description": "오이 1개를 눌러 이틀 동안 절여요."
	},
	"juice_press": {
		"skill": "farming", "level": 8, "kind": "field", "materials": {"wood": 4, "pebble": 2},
		"icon": preload("res://assets/items/life/juice_press.png"), "world": preload("res://assets/structures/life/juice_press.png"),
		"title": "과일 착즙기", "description": "사과나 포도 1개를 넣으면 하루 뒤 과즙을 받아요."
	},
	"persimmon_rack": {
		"skill": "farming", "level": 8, "kind": "field", "materials": {"wood": 2, "vine": 2},
		"icon": preload("res://assets/items/life/persimmon_rack.png"), "world": preload("res://assets/structures/life/persimmon_rack.png"),
		"title": "곶감걸이", "description": "감 1개를 매달아 사흘 동안 말려요."
	},
	"plum_jar": {
		"skill": "farming", "level": 8, "kind": "field", "materials": {"pebble": 3, "vine": 1},
		"icon": preload("res://assets/items/life/plum_jar.png"), "world": preload("res://assets/structures/life/plum_jar.png"),
		"title": "발효 항아리", "description": "매실 1개를 담가 사흘 동안 매실청을 만들어요."
	},
	"young_radish_kimchi": {
		"kind": "mat", "price": 62, "icon": preload("res://assets/items/life/young_radish_kimchi.png"),
		"title": "열무김치", "description": "농장에서 만든 저장식품이에요."
	},
	"kkakdugi": {
		"kind": "mat", "price": 62, "icon": preload("res://assets/items/life/kkakdugi.png"),
		"title": "깍두기", "description": "농장에서 만든 저장식품이에요."
	},
	"pickled_cucumber": {
		"kind": "mat", "price": 62, "icon": preload("res://assets/items/life/pickled_cucumber.png"),
		"title": "오이지", "description": "농장에서 만든 저장식품이에요."
	},
	"dried_persimmon": {
		"kind": "mat", "price": 90, "icon": preload("res://assets/items/life/dried_persimmon.png"),
		"title": "곶감", "description": "농장에서 만든 저장식품이에요."
	},
	"apple_juice": {
		"kind": "mat", "price": 60, "icon": preload("res://assets/items/life/apple_juice.png"),
		"title": "사과즙", "description": "농장에서 만든 저장식품이에요."
	},
	"grape_juice": {
		"kind": "mat", "price": 90, "icon": preload("res://assets/items/life/grape_juice.png"),
		"title": "포도즙", "description": "농장에서 만든 저장식품이에요."
	},
	"plum_syrup": {
		"kind": "mat", "price": 90, "icon": preload("res://assets/items/life/plum_syrup.png"),
		"title": "매실청", "description": "농장에서 만든 저장식품이에요."
	},
	"glow_mushroom": {
		"skill": "foraging", "level": 7, "kind": "mat", "price": 8,
		"icon": preload("res://assets/items/life/glow_mushroom.png"),
		"title": "야광버섯", "description": "밤에 그루터기 곁에서 은은하게 빛나요."
	},
	"evening_primrose": {
		"skill": "foraging", "level": 7, "kind": "mat", "price": 8,
		"icon": preload("res://assets/items/life/evening_primrose.png"),
		"title": "달맞이꽃", "description": "저녁부터 풀밭에 노란 꽃이 피어요."
	},
	"night_dew": {
		"skill": "foraging", "level": 7, "kind": "mat", "price": 8,
		"icon": preload("res://assets/items/life/night_dew.png"),
		"title": "밤이슬", "description": "맑은 날 밤에 풀잎에 맺혀요."
	},
	"mushroom_lamp": {
		"skill": "foraging", "level": 7, "kind": "field", "materials": {"glow_mushroom": 1, "wood": 1},
		"icon": preload("res://assets/items/life/mushroom_lamp.png"), "world": preload("res://assets/structures/life/mushroom_lamp.png"),
		"title": "야광버섯 장식등", "description": "저녁부터 은은한 청록빛을 밝혀요."
	},
	"primrose_tea": {
		"skill": "foraging", "level": 7, "price": 24, "kind": "food", "materials": {"evening_primrose": 2},
		"icon": preload("res://assets/items/life/primrose_tea.png"), "stamina": 15,
		"title": "달맞이꽃차", "description": "달맞이꽃을 우린 차예요. 기력을 15 회복해요."
	},
	"dew_vase": {
		"skill": "foraging", "level": 7, "kind": "field", "materials": {"night_dew": 1, "meadow_flower": 1},
		"icon": preload("res://assets/items/life/dew_vase.png"), "world": preload("res://assets/structures/life/dew_vase.png"),
		"title": "이슬 화병", "description": "풀잎에 맺힌 밤이슬을 담은 장식용 화병이에요."
	},
	"observation_jar": {
		"skill": "foraging", "level": 7, "kind": "field", "materials": {"night_dew": 1, "vine": 1, "twig": 1},
		"icon": preload("res://assets/items/life/observation_jar.png"), "world": preload("res://assets/structures/life/observation_jar.png"),
		"title": "반딧불이 관찰병", "description": "설치하면 여름밤에 반딧불이가 찾아와요."
	},
	"deodeok": {
		"skill": "foraging", "level": 9, "price": 10, "kind": "mat",
		"icon": preload("res://assets/items/life/deodeok.png"),
		"title": "더덕", "description": "숲에서 아래로 늘어진 자줏빛 종꽃을 찾아보세요."
	},
	"balloon_flower_root": {
		"skill": "foraging", "level": 9, "price": 10, "kind": "mat",
		"icon": preload("res://assets/items/life/balloon_flower_root.png"),
		"title": "도라지", "description": "보라색 별 모양 꽃 아래 흰 뿌리가 자라요."
	},
	"solomons_seal": {
		"skill": "foraging", "level": 9, "price": 10, "kind": "mat",
		"icon": preload("res://assets/items/life/solomons_seal.png"),
		"title": "둥굴레", "description": "휘어진 줄기에 흰 꽃이 조롱조롱 달려요."
	},
	"reishi": {
		"skill": "foraging", "level": 9, "price": 16, "kind": "mat",
		"icon": preload("res://assets/items/life/reishi.png"),
		"title": "영지버섯", "description": "붉은 갓이 부채처럼 활짝 펴지면 채집해요."
	},
	"wood_ear": {
		"skill": "foraging", "level": 9, "price": 10, "kind": "mat",
		"icon": preload("res://assets/items/life/wood_ear.png"),
		"title": "목이버섯", "description": "갈색 갓이 귀처럼 크게 자라면 채집해요."
	},
	"kudzu_root": {
		"skill": "foraging", "level": 9, "price": 8, "kind": "mat",
		"icon": preload("res://assets/items/life/kudzu_root.png"),
		"title": "칡뿌리", "description": "넓은 잎과 보라색 꽃송이 아래 굵은 뿌리가 자라요."
	},
	"root_spade": {
		"skill": "foraging", "level": 9, "kind": "tool", "materials": {"wood": 2, "pebble": 2, "vine": 1},
		"icon": preload("res://assets/items/life/root_spade.png"), "category": "농기구", "frames": preload("res://assets/items/life/root_spade_frames.tres"),
		"title": "뿌리 채집용 삽", "description": "숲에서 더덕, 도라지, 둥굴레, 칡뿌리를 캐는 삽이에요."
	},
	"mushroom_log": {
		"skill": "foraging", "level": 9, "kind": "field", "materials": {"wood": 3, "vine": 1},
		"icon": preload("res://assets/items/life/mushroom_log.png"), "world": preload("res://assets/structures/life/mushroom_log.png"),
		"title": "버섯 원목", "description": "느타리, 표고, 영지, 목이버섯 중 하나를 심으면 60초마다 다시 자라요."
	},
	"herb_dryer": {
		"skill": "foraging", "level": 9, "kind": "field", "materials": {"dryer": 1, "twig": 2, "vine": 1},
		"icon": preload("res://assets/items/life/herb_dryer.png"), "world": preload("res://assets/structures/life/herb_dryer.png"),
		"title": "약초 건조대", "description": "뿌리 한 개를 30초 동안 말려요. 기존처럼 버섯도 말릴 수 있어요."
	},
	"herb_pot": {
		"skill": "foraging", "level": 9, "kind": "field", "materials": {"pebble": 4, "wood": 2, "charcoal": 1},
		"icon": preload("res://assets/items/life/herb_pot.png"), "world": preload("res://assets/structures/life/herb_pot.png"),
		"title": "약탕기", "description": "말린 약초 한 묶음을 15초 동안 달여 허브차를 만들어요."
	},
	"dried_herbs": {
		"skill": "foraging", "level": 9, "price": 16, "kind": "mat",
		"icon": preload("res://assets/items/life/dried_herbs.png"),
		"title": "말린 약초", "description": "약초 건조대에서 말린 뿌리예요. 약탕기에 넣어 보세요."
	},
	"solomons_seal_tea": {
		"skill": "foraging", "level": 9, "price": 30, "kind": "food", "materials": {"solomons_seal": 2},
		"icon": preload("res://assets/items/life/solomons_seal_tea.png"), "stamina": 20,
		"title": "둥굴레차", "description": "둥굴레 뿌리를 볶아 구수하게 우린 차예요. 기력을 20 회복해요."
	},
	"balloon_flower_syrup": {
		"skill": "foraging", "level": 9, "price": 32, "kind": "food", "materials": {"balloon_flower_root": 1, "honey": 1},
		"icon": preload("res://assets/items/life/balloon_flower_syrup.png"), "stamina": 25,
		"title": "도라지청", "description": "도라지를 얇게 썰어 꿀에 재웠어요. 기력을 25 회복해요."
	},
	"grilled_deodeok": {
		"skill": "foraging", "level": 9, "price": 30, "kind": "food", "materials": {"deodeok": 2},
		"icon": preload("res://assets/items/life/grilled_deodeok.png"), "stamina": 30,
		"title": "더덕구이", "description": "더덕을 두드려 펴고 노릇하게 구웠어요. 기력을 30 회복해요."
	},
	"mushroom_hotpot": {
		"skill": "foraging", "level": 9, "price": 40, "kind": "food", "materials": {"shiitake": 1, "oyster": 1, "wood_ear": 1},
		"icon": preload("res://assets/items/life/mushroom_hotpot.png"), "stamina": 40,
		"title": "버섯전골", "description": "표고와 느타리, 목이버섯을 넣고 끓인 전골이에요. 기력을 40 회복해요."
	},
	"mountain_herb_pack": {
		"skill": "foraging", "level": 9, "kind": "mat", "materials": {"dried_herbs": 2, "kudzu_root": 1, "vine": 1},
		"icon": preload("res://assets/items/life/mountain_herb_pack.png"), "price": 55,
		"title": "산약초 꾸러미", "description": "말린 약초와 칡뿌리를 덩굴로 묶었어요. 상점에 팔 수 있어요."
	},
	"chestnut": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 8,
		"icon": preload("res://assets/items/life/chestnut.png"),
		"title": "알밤", "description": "가을 숲에서 밤송이 옆에 떨어진 알밤을 주워요."
	},
	"ginkgo": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 6,
		"icon": preload("res://assets/items/life/ginkgo.png"),
		"title": "은행", "description": "가을 숲의 노란 은행나무 아래에서 주워요."
	},
	"walnut": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 8,
		"icon": preload("res://assets/items/life/walnut.png"),
		"title": "호두", "description": "가을 숲에서 호두나무를 흔든 뒤 떨어진 호두를 주워요."
	},
	"pine_cone": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 4,
		"icon": preload("res://assets/items/life/pine_cone.png"),
		"title": "솔방울", "description": "가을 숲의 소나무 아래에서 주워요."
	},
	"pine_nut": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 8, "materials": {"pine_cone": 1},
		"icon": preload("res://assets/items/life/pine_nut.png"),
		"title": "잣", "description": "제작대에서 솔방울을 분리해 얻어요."
	},
	"fallen_leaf": {
		"skill": "foraging", "level": 8, "kind": "mat", "price": 2,
		"icon": preload("res://assets/items/life/fallen_leaf.png"),
		"title": "낙엽", "description": "가을 숲에서 갈퀴로 낙엽 더미를 모아요."
	},
	"rake": {
		"skill": "foraging", "level": 8, "kind": "tool", "category": "농기구",
		"materials": {"wood": 1, "twig": 3, "vine": 1}, "frames": preload("res://assets/items/life/rake_frames.tres"),
		"icon": preload("res://assets/items/life/rake.png"),
		"title": "갈퀴", "description": "낙엽 더미를 향해 E를 누르면 낙엽을 긁어모아요."
	},
	"roasted_chestnut": {
		"skill": "foraging", "level": 8, "price": 14, "kind": "food", "materials": {"chestnut": 1},
		"icon": preload("res://assets/items/life/roasted_chestnut.png"), "stamina": 10,
		"title": "군밤", "description": "노릇하게 구운 알밤이에요. 기력을 10 회복해요."
	},
	"walnut_pastry": {
		"skill": "foraging", "level": 8, "price": 24, "kind": "food", "materials": {"walnut": 2},
		"icon": preload("res://assets/items/life/walnut_pastry.png"), "stamina": 20,
		"title": "호두 과자", "description": "호두가 씹히는 달콤한 간식이에요. 기력을 20 회복해요."
	},
	"pine_nut_porridge": {
		"skill": "foraging", "level": 8, "price": 24, "kind": "food", "materials": {"pine_nut": 2},
		"icon": preload("res://assets/items/life/pine_nut_porridge.png"), "stamina": 25,
		"title": "잣죽", "description": "잣을 곱게 갈아 끓인 죽이에요. 기력을 25 회복해요."
	},
	"leaf_mold": {
		"kind": "fertilizer", "icon": preload("res://assets/items/life/leaf_mold.png"),
		"title": "부엽토", "description": "낙엽을 숙성한 중급 비료예요. 성장 시간 15% 단축, 희귀 확률 20%."
	},
	"premium_peach": {
		"kind": "mat", "price": 45, "icon": preload("res://assets/items/life/premium_peach.png"),
		"title": "특품 복숭아", "description": "벌통 가까이에서 탐스럽게 익은 과일이에요."
	},
	"premium_plum": {
		"kind": "mat", "price": 45, "icon": preload("res://assets/items/life/premium_plum.png"),
		"title": "특품 매실", "description": "벌통 가까이에서 탐스럽게 익은 과일이에요."
	},
	"premium_apple": {
		"kind": "mat", "price": 45, "icon": preload("res://assets/items/life/premium_apple.png"),
		"title": "특품 사과", "description": "벌통 가까이에서 탐스럽게 익은 과일이에요."
	},
	"premium_persimmon": {
		"kind": "mat", "price": 45, "icon": preload("res://assets/items/life/premium_persimmon.png"),
		"title": "특품 감", "description": "벌통 가까이에서 탐스럽게 익은 과일이에요."
	},
	"premium_yuzu": {
		"kind": "mat", "price": 45, "icon": preload("res://assets/items/life/premium_yuzu.png"),
		"title": "특품 유자", "description": "벌통 가까이에서 탐스럽게 익은 과일이에요."
	},
	"leaf_compost": {
		"skill": "foraging", "level": 8, "kind": "fertilizer", "materials": {"fallen_leaf": 3},
		"icon": preload("res://assets/items/life/leaf_compost.png"),
		"title": "낙엽 퇴비", "description": "낙엽을 삭혀 만든 하급 비료예요."
	},
	"pine_cone_ornament": {
		"skill": "foraging", "level": 8, "kind": "field", "materials": {"pine_cone": 1, "vine": 1},
		"icon": preload("res://assets/items/life/pine_cone_ornament.png"), "world": preload("res://assets/structures/life/pine_cone_ornament.png"),
		"title": "솔방울 장식", "description": "빨간 리본을 묶은 솔방울 장식이에요."
	},
	"autumn_leaf_pile": {
		"skill": "foraging", "level": 8, "kind": "field", "materials": {"fallen_leaf": 2},
		"icon": preload("res://assets/items/life/autumn_leaf_pile.png"), "world": preload("res://assets/structures/life/autumn_leaf_pile.png"),
		"title": "낙엽 더미", "description": "밟고 지나갈 수 있는 가을 낙엽 장식이에요."
	},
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
	"cultivar_bench": {
		"skill": "farming", "level": 10, "kind": "field", "materials": {"wood": 8, "pebble": 4, "vine": 2},
		"icon": preload("res://assets/items/life/cultivar_bench.png"), "world": preload("res://assets/structures/life/cultivar_bench.png"),
		"title": "품종 연구대", "description": "시금치, 딸기, 고구마, 방울토마토, 상추를 개량해요. 처음엔 같은 작물의 일반과 희귀 각 1개, 이후엔 일반 2개가 필요해요."
	},
	"seed_press": {
		"skill": "farming", "level": 4, "kind": "field", "icon": preload("res://assets/items/life/seed_press.png"), "world": preload("res://assets/structures/life/seed_press.png"), "materials": {"wood": 4, "pebble": 2},
		"title": "채종대", "description": "일반 작물 두 개로 씨앗 한 봉을 만들어요."
	},
	"greenhouse": {
		"skill": "farming", "level": 5, "kind": "field", "icon": preload("res://assets/items/life/greenhouse.png"), "world": preload("res://assets/structures/life/greenhouse.png"), "materials": {"wood": 15, "vine": 6, "pebble": 4},
		"title": "작은 온실", "description": "계절에 관계없이 네 포기를 키워요."
	},
	"expanded_greenhouse": {
		"skill": "farming", "level": 9, "kind": "field", "materials": {"wood": 12, "vine": 4, "pebble": 3},
		"icon": preload("res://assets/items/life/expanded_greenhouse.png"), "world": preload("res://assets/structures/life/expanded_greenhouse.png"),
		"title": "확장 온실", "description": "작은 온실 앞에서 E를 눌러 열두 포기까지 키워요."
	},
	"frost_cover": {
		"skill": "farming", "level": 9, "kind": "field", "materials": {"vine": 2, "twig": 2},
		"icon": preload("res://assets/items/life/frost_cover.png"), "world": preload("res://assets/structures/life/frost_cover.png"),
		"title": "보온 덮개", "description": "작물 한 포기를 덮으면 제철이 아닐 때 20% 더 빨리 자라요."
	},
	"hotbed": {
		"skill": "farming", "level": 9, "kind": "field", "materials": {"wood": 4, "vine": 2, "pebble": 2},
		"icon": preload("res://assets/items/life/hotbed.png"), "world": preload("res://assets/structures/life/hotbed.png"),
		"title": "온상", "description": "겨울에 봄 씨앗을 심고 봄에 옆 밭으로 옮겨요."
	},
	"straw_wrap": {
		"skill": "farming", "level": 9, "kind": "mat", "materials": {"weed": 3, "vine": 1},
		"icon": preload("res://assets/items/life/straw_wrap.png"),
		"title": "볏짚 보온재", "description": "어린 과수에 감으면 겨울에 하루 빨리 자라요. 한 그루당 한 번만 적용돼요."
	},
	"large_composter": {
		"skill": "farming", "level": 9, "kind": "field", "materials": {"wood": 6, "vine": 2, "pebble": 2},
		"icon": preload("res://assets/items/life/large_composter.png"), "world": preload("res://assets/structures/life/large_composter.png"),
		"title": "대형 퇴비통", "description": "낙엽을 들고 쓰면 낙엽 3개로 부엽토 1개를 만들어요. 그 외에는 낙엽과 잡초 각 3개로 낙엽 퇴비 3개를 만들어요. 숙성은 60초예요."
	},
	"plank": {
		"price": 22, "kind": "mat", "icon": preload("res://assets/items/life/plank.png"), "materials": {"wood": 2},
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
		"price": 6, "kind": "raw", "icon": preload("res://assets/items/life/sap.png"),
		"title": "나무 수액", "description": "수액통에서 받아 시럽을 만들어요."
	},
	"syrup": {
		"price": 12, "kind": "food", "icon": preload("res://assets/items/life/syrup.png"), "stamina": 20,
		"title": "수액 시럽", "description": "모닥불에서 수액을 졸여요."
	},
	"hardwood": {
		"price": 15, "kind": "raw", "icon": preload("res://assets/items/life/hardwood.png"),
		"title": "단단한 목재", "description": "큰 나무를 베면 함께 얻어요."
	},
	"kiln": {
		"kind": "field", "icon": preload("res://assets/items/life/kiln.png"), "world": preload("res://assets/structures/life/kiln.png"), "materials": {"pebble": 5, "wood": 2},
		"title": "숯가마", "description": "목재 2개를 60초 동안 구워 숯 3개를 만들어요."
	},
	"charcoal": {
		"price": 14, "kind": "raw", "icon": preload("res://assets/items/life/charcoal.png"),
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
		"price": 45, "kind": "raw", "icon": preload("res://assets/items/life/timber.png"),
		"title": "긴 원목", "description": "장인의 도끼로 얻는 들보 재료예요."
	},
	"beam": {
		"price": 55, "kind": "mat", "icon": preload("res://assets/items/life/beam.png"), "materials": {"timber": 1},
		"title": "큰 들보", "description": "오두막을 받치는 들보예요."
	},
	"treehouse": {
		"kind": "field", "icon": preload("res://assets/items/life/treehouse.png"), "world": preload("res://assets/structures/life/treehouse.png"), "materials": {"beam": 3, "plank": 4, "vine": 3},
		"title": "나무 위 오두막", "description": "큰 나무나 기둥 위에 짓는 쉼터예요."
	},
	"meadow_flower": {
		"skill": "foraging", "level": 2, "price": 4, "kind": "raw", "icon": preload("res://assets/items/life/meadow_flower.png"),
		"title": "들꽃", "description": "들판에서 꺾어 꽃다발을 만들어요."
	},
	"herb": {
		"skill": "foraging", "level": 2, "price": 4, "kind": "raw", "icon": preload("res://assets/items/life/herb.png"),
		"title": "향긋한 들풀", "description": "차로 우릴 수 있는 향긋한 풀이에요."
	},
	"bouquet": {
		"skill": "foraging", "level": 2, "kind": "mat", "icon": preload("res://assets/items/life/bouquet.png"), "materials": {"meadow_flower": 2, "vine": 1}, "price": 18,
		"title": "꽃다발", "description": "이웃에게 선물할 수 있어요."
	},
	"tea": {
		"skill": "foraging", "level": 2, "price": 22, "kind": "food", "icon": preload("res://assets/items/life/tea.png"), "materials": {"herb": 2}, "stamina": 15,
		"title": "허브차", "description": "들풀로 우린 차예요."
	},
	"oyster": {
		"skill": "foraging", "level": 3, "price": 8, "kind": "raw", "icon": preload("res://assets/items/life/oyster.png"),
		"title": "느타리버섯", "description": "비가 오면 나무 그늘에 더 많이 돋아요."
	},
	"shiitake": {
		"skill": "foraging", "level": 3, "price": 10, "kind": "raw", "icon": preload("res://assets/items/life/shiitake.png"),
		"title": "표고버섯", "description": "나무와 그루터기 주변을 살펴보세요."
	},
	"skewer": {
		"skill": "foraging", "level": 3, "price": 28, "kind": "food", "icon": preload("res://assets/items/life/skewer.png"), "materials": {"oyster": 1, "shiitake": 1, "twig": 1}, "stamina": 25,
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
		"skill": "foraging", "level": 4, "price": 12, "kind": "raw", "icon": preload("res://assets/items/life/honey.png"),
		"title": "들꿀", "description": "벌집이나 벌통에서 모아요."
	},
	"wax": {
		"skill": "foraging", "level": 4, "price": 6, "kind": "raw", "icon": preload("res://assets/items/life/wax.png"),
		"title": "밀랍", "description": "벌집에서 얻는 초 재료예요."
	},
	"candy": {
		"skill": "foraging", "level": 4, "price": 18, "kind": "food", "icon": preload("res://assets/items/life/candy.png"), "materials": {"honey": 1}, "stamina": 20,
		"title": "꿀사탕", "description": "들꿀로 만든 사탕이에요."
	},
	"honey_cookie": {
		"skill": "foraging", "level": 4, "price": 32, "kind": "food", "icon": preload("res://assets/items/life/honey_cookie.png"), "materials": {"syrup": 1, "honey": 1}, "stamina": 30,
		"title": "꿀시럽 과자", "description": "수액 시럽과 들꿀로 만들어요. 우디 곁에서 E로 선물해요."
	},
	"candle": {
		"skill": "foraging", "level": 4, "price": 14, "kind": "mat", "icon": preload("res://assets/items/life/candle.png"), "materials": {"wax": 1, "twig": 1},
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
		"title": "토종 벌통", "description": "꽃이 피는 계절에 꽃 옆에서 꿀을 얻어요. 반경 3칸 안의 과수는 수확 시 30% 확률로 특품이 나와요."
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
		"skill": "foraging", "level": 5, "kind": "field", "materials": {"wood": 10, "plank": 4, "pebble": 4},
		"icon": preload("res://assets/items/life/pavilion.png"), "world": preload("res://assets/structures/life/pavilion.png"),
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
		elif entry.kind == "fertilizer":
			var base := preload("res://config/items/bone_meal.tres") if id == "leaf_mold" else preload("res://config/items/fertilizer.tres")
			item = base.duplicate()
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
		recipe.available = not WOODY_PRICES.has(id) and not service(id)
		# 건축의 숙련도는 의뢰 자격에만 쓰고 제작대 해금에는 연결하지 않는다.
		if recipe.available:
			recipe.skill = entry.get("skill", "")
			recipe.required_level = entry.get("level", 1)
			recipe.learn_on_level = not recipe.skill.is_empty()
		recipe.initial = recipe.available and not recipe.learn_on_level and not WOODY_RECIPES.has(recipe.id)
		recipe.listed_in_shop = false
		recipe.materials.assign(entry.materials)
		recipe.icon = preload("res://assets/ui/recipe_scroll.png")
		recipe.description = entry.description
		result.append(recipe)
	return result
