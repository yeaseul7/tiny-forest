extends Button

const ItemTooltip := preload("res://features/inventory/item_tooltip.gd")

var item: Resource
var recipe: Resource
var inventory: RefCounted
var required_skill: String

func bind_tooltip(product: Resource, blueprint: Resource, stock: RefCounted, skill: String) -> void:
	item = product
	recipe = blueprint
	inventory = stock
	required_skill = skill
	tooltip_text = item.display_name + " 제작법" if recipe else item.display_name
	accessibility_name = tooltip_text

func _make_custom_tooltip(title: String) -> Object:
	if item == null or title.is_empty():
		return null
	var tip := ItemTooltip.new(title, item, null, inventory, recipe == null)
	if recipe:
		var price := "습득 완료" if inventory.progression.learned.has(recipe.id) else "%d원" % recipe.price
		tip.add_stat(recipe.icon, "제작법", price)
	if not required_skill.is_empty():
		var id: String = recipe.id if recipe else item.id
		var level: int = inventory.required_level(id)
		if recipe or inventory.progression.level(required_skill) < level:
			var skill: Resource = inventory.progression.skills[required_skill]
			tip.add_stat(skill.icon, "필요 숙련도", "%s Lv.%d" % [skill.title, level])
	return tip
