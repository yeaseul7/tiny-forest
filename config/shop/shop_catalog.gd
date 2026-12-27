extends Resource

const Item = preload("res://config/item_definition.gd")
## 흥정 가능한 품목의 기본 판매액에 더할 수 있는 최대 비율(%). 첫 납품에도 적용한다.
@export_range(1, 100, 1) var max_markup_percent := 20
@export var buy_kinds: PackedInt32Array
@export var extra_offers: PackedStringArray
@export var seasonal_seed_order: Dictionary[String, PackedStringArray]
@export var excluded: PackedStringArray
@export var required_skills: Dictionary[String, String]
@export var required_levels: Dictionary[String, int]

func markup_limit() -> int:
	return clampi(max_markup_percent, 1, 100)

func offers(item: Resource) -> bool:
	return item != null and item.id not in excluded and item.buy_price > 0 \
		and (item.kind in buy_kinds or item.id in extra_offers) \
		and (item.kind != Item.Kind.SEED or item.crop != null)

func accepts_sale(item: Resource) -> bool:
	return item != null and item.kind in [Item.Kind.CROP, Item.Kind.MATERIAL, Item.Kind.FOOD] and item.sell_price > 0
