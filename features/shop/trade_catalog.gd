extends VBoxContainer

signal offer_selected(id: String)

const OFFER = preload("res://features/shop/offer_row.tscn")
var slots: Dictionary[String, Button] = {}

func show_offers(available: Array[String], inventory: RefCounted, buying: bool, icons: Dictionary) -> void:
	if slots.keys() != available:
		for child in %Offers.get_children():
			%Offers.remove_child(child)
			child.queue_free()
		slots.clear()
	for id in available:
		_show_slot(id, inventory, buying, icons)
	%NoOffers.visible = available.is_empty()
	%ListScroll.visible = not available.is_empty()

func _show_slot(id: String, inventory: RefCounted, buying: bool, icons: Dictionary) -> void:
	var recipe: Resource = inventory.progression.recipes.get(id)
	var item: Resource = recipe.product if recipe else inventory.catalog[id]
	var offer: Button = slots.get(id)
	if offer == null:
		offer = OFFER.instantiate()
		%Offers.add_child(offer)
		offer.pressed.connect(offer_selected.emit.bind(id))
		slots[id] = offer
	var skill: String = inventory.required_skill(id) if buying else ""
	var requirement: String = inventory.purchase_lock_reason(id) if buying else ""
	var learned: bool = recipe != null and inventory.progression.learned.has(id)
	var price: int = inventory.purchase_price(id) if buying else item.sell_price
	offer.bind_tooltip(item, recipe, inventory, skill)
	var scroll: bool = recipe != null and not inventory.progression.Life.WOODY_RECIPES.has(id)
	offer.show_offer(recipe.icon if scroll else icons.get(item.id, item.icon), price, learned, requirement)
