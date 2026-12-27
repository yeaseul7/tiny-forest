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
	tooltip_text = tr(item.display_name) + tr(" 제작법") if recipe else tr(item.display_name)
	accessibility_name = tooltip_text
	var id: String = recipe.id if recipe else item.id
	$ItemName.text = tr(item.display_name) if inventory.progression.Life.WOODY_RECIPES.has(id) else tooltip_text
	if inventory.progression.Life.workshop_offer(id):
		$Price.offset_right = -6
		$ItemName.offset_right = -62

func show_offer(icon: Texture2D, price: int, learned: bool, requirement: String) -> void:
	$Icon.texture = icon
	$Price/Value.text = tr("%d원") % price
	$Price.visible = not learned
	$LearnedCheck.visible = learned
	$Locked.visible = not learned and not requirement.is_empty()
	if $Locked.visible:
		# 목공소도 잠긴 의뢰는 가격 오른쪽에 자물쇠 자리를 남긴다.
		$Price.offset_right = -18
		$ItemName.offset_right = -75
	if learned:
		accessibility_name += tr(", 습득 완료")
	elif $Locked.visible:
		accessibility_name += ", " + requirement

func _make_custom_tooltip(title: String) -> Object:
	if item == null or title.is_empty():
		return null
	var context := ItemTooltip.Context.SHOP_RECIPE if recipe else ItemTooltip.Context.ITEM
	var tip := ItemTooltip.new(title, item, null, context)
	if recipe:
		var price := tr("습득 완료") if inventory.progression.learned.has(recipe.id) else tr("%d원") % recipe.price
		tip.add_stat(recipe.icon, tr("제작법"), price)
	if item.crop != null and $Locked.visible:
		tip.add_stat($Locked/Mark.texture, tr("구매 조건"), inventory.purchase_lock_reason(item.id))
	elif not required_skill.is_empty():
		var id: String = recipe.id if recipe else item.id
		var level: int = inventory.required_level(id)
		if recipe or not inventory.purchase_lock_reason(id).is_empty():
			var skill: Resource = inventory.progression.skills[required_skill]
			tip.add_stat(skill.icon, tr("필요 숙련도"), "%s Lv.%d" % [tr(skill.title), level])
	return tip
