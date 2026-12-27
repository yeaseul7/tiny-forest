extends RefCounted

# 게시판 공고 한 건에 한 번만 더하는 완료 보너스
const GATHER_BONUS := 15
const SEASONAL_BONUS := 20
const LOGGING_BONUS := 25
const STRUCTURE_BONUS := 30
const CROP_BONUS := 20
const PROCESSED_BONUS := 35
const RARE_GATHER_BONUS := 30

# 기본 공고 외에 농사와 채집에서 한 건씩, 가방에 준비된 품목을 한 개만 주문한다.
# 각 행은 최소 숙련도, 받을 수 있는 주민, 품목, 완료 보너스 순이다.
const FARMING := [
	[2, ["headman", "seongho"], ["roast_spinach", "roast_young_radish", "roast_autumn_radish"], PROCESSED_BONUS],
	[2, ["eunju", "sundeok"], ["roast_zucchini", "roast_winter_carrot", "roast_sweet_potato"], PROCESSED_BONUS],
	[3, ["headman", "eunju"], ["mushroom_jeon"], PROCESSED_BONUS],
	[4, ["shop", "eunju"], ["honey_strawberry_dessert"], PROCESSED_BONUS],
	[6, ["shop", "seongho"], ["peach", "plum", "apple", "persimmon", "yuzu"], CROP_BONUS],
	[6, ["shop", "eunju"], ["premium_peach", "premium_plum", "premium_apple", "premium_persimmon", "premium_yuzu"], CROP_BONUS],
	[6, ["sundeok", "headman"], ["honey_yuzu_tea"], PROCESSED_BONUS],
	[7, ["shop", "eunju"], ["mixed_fruit_syrup"], PROCESSED_BONUS],
	[8, ["headman", "seongho"], ["young_radish_kimchi", "kkakdugi", "pickled_cucumber"], PROCESSED_BONUS],
	[8, ["shop", "eunju"], ["apple_juice", "grape_juice", "plum_syrup"], PROCESSED_BONUS],
	[8, ["sundeok", "seongho"], ["dried_persimmon"], PROCESSED_BONUS],
	[10, ["headman", "eunju"], ["roast_chestnut_sweet_potato"], PROCESSED_BONUS],
]
const FORAGING := [
	[2, ["eunju", "sundeok"], ["bouquet", "tea"], PROCESSED_BONUS],
	[2, ["eunju", "sundeok"], ["herb", "meadow_flower"], GATHER_BONUS],
	[3, ["seongho", "woody"], ["oyster", "shiitake"], GATHER_BONUS],
	[3, ["seongho", "woody"], ["skewer", "dried"], PROCESSED_BONUS],
	[4, ["shop", "headman"], ["honey"], SEASONAL_BONUS],
	[4, ["shop", "headman"], ["candy", "honey_cookie"], PROCESSED_BONUS],
	[4, ["woody", "seongho"], ["wax"], SEASONAL_BONUS],
	[4, ["woody", "seongho"], ["candle"], PROCESSED_BONUS],
	[5, ["woody", "seongho"], ["plank"], PROCESSED_BONUS],
	[5, ["woody", "seongho"], ["hardwood"], LOGGING_BONUS],
	[5, ["woody", "seongho"], ["charcoal"], PROCESSED_BONUS],
	[5, ["woody", "seongho"], ["sap"], GATHER_BONUS],
	[5, ["woody", "seongho"], ["syrup"], PROCESSED_BONUS],
	[6, ["eunju", "sundeok"], ["wild_cherry", "black_raspberry", "wild_grape", "rosehip", "mulberry"], SEASONAL_BONUS],
	[6, ["eunju", "sundeok"], ["wild_berry_tea"], PROCESSED_BONUS],
	[6, ["shop", "eunju"], ["raspberry_jam", "mulberry_jam", "black_raspberry_syrup", "wild_grape_syrup"], PROCESSED_BONUS],
	[7, ["sundeok", "eunju"], ["evening_primrose", "night_dew"], RARE_GATHER_BONUS],
	[7, ["sundeok", "eunju"], ["primrose_tea"], PROCESSED_BONUS],
	[7, ["woody", "headman"], ["glow_mushroom"], RARE_GATHER_BONUS],
	[8, ["woody", "seongho"], ["pine_cone", "fallen_leaf", "ginkgo"], SEASONAL_BONUS],
	[8, ["headman", "sundeok"], ["chestnut", "walnut", "pine_nut"], SEASONAL_BONUS],
	[8, ["headman", "sundeok"], ["roasted_chestnut", "walnut_pastry", "pine_nut_porridge", "chestnut_roast"], PROCESSED_BONUS],
	[9, ["sundeok", "shop"], ["deodeok", "balloon_flower_root", "solomons_seal", "kudzu_root", "reishi", "wood_ear"], RARE_GATHER_BONUS],
	[9, ["sundeok", "shop"], ["dried_herbs", "solomons_seal_tea", "balloon_flower_syrup"], PROCESSED_BONUS],
	[9, ["headman", "seongho"], ["grilled_deodeok", "mushroom_hotpot"], PROCESSED_BONUS],
	[10, ["sundeok", "shop"], ["mountain_herb_pack"], PROCESSED_BONUS],
	[10, ["woody", "seongho"], ["timber"], LOGGING_BONUS],
	[10, ["woody", "seongho"], ["beam"], PROCESSED_BONUS],
]
