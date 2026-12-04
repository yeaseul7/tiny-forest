extends Resource

const Item = preload("res://config/item_definition.gd")
const RECIPES := -2
@export var buy_categories: Dictionary[int, String] = {}
@export var seasonal_seed_order: Dictionary[String, PackedStringArray]
@export var excluded: PackedStringArray
@export var required_skills: Dictionary[String, String]
@export var required_levels: Dictionary[String, int]

@export var category_overrides: Dictionary[String, int] = {}

func category_for(item: Resource) -> int:
	return category_overrides.get(item.id, item.kind)

func offers(item: Resource) -> bool:
	return item != null and not item.id in excluded and buy_categories.has(category_for(item)) and item.buy_price > 0 and (item.kind != Item.Kind.SEED or item.crop != null)

func accepts_sale(item: Resource) -> bool:
	return item != null and item.kind in [Item.Kind.CROP, Item.Kind.MATERIAL] and item.sell_price > 0
