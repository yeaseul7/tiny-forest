extends Resource

const Item = preload("res://config/item_definition.gd")
@export var buy_categories: Dictionary[int, String] = {}

func offers(item: Resource) -> bool:
	return item != null and buy_categories.has(item.kind) and item.buy_price > 0 and (item.kind != Item.Kind.SEED or item.crop != null)

func accepts_sale(item: Resource) -> bool:
	return item != null and item.kind in [Item.Kind.CROP, Item.Kind.MATERIAL] and item.sell_price > 0
