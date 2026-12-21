extends HBoxContainer

const MaterialList := preload("res://features/ui/material_list.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
var _animation: Tween

func present(inventory: RefCounted, recipe: Resource, animate := true) -> void:
	$Info/Title.text = tr("%s 제작법") % tr(recipe.product.display_name)
	$Info/Message.hide()
	$Info/Materials.show()
	MaterialList.populate($Info/Materials/Items, inventory, recipe.materials, MaterialList.Mode.COMPACT)
	_show_product(recipe.product, animate)

func present_gift(item: Resource, count: int, message: String, animate := true) -> void:
	$Info/Title.text = tr("%s %d개 획득") % [tr(item.display_name), count]
	$Info/Materials.hide()
	var line: Label = $Info/Message
	line.text = tr(message)
	line.language = DialogueWrap.language()
	var room: float = size.x - $Well.custom_minimum_size.x - get_theme_constant("separation")
	line.custom_minimum_size.x = DialogueWrap.balanced_width(line.text, line.get_theme_font("font"), line.get_theme_font_size("font_size"), room)
	line.show()
	_show_product(item, animate)

func _show_product(item: Resource, animate: bool) -> void:
	var product: TextureRect = $Well/Product
	product.texture = item.icon
	show()
	if not animate:
		return
	if _animation:
		_animation.kill()
	# 바닥에 맞춘 아이콘도 슬롯 한가운데 오도록 투명 여백을 제외한다.
	var art := product.texture.get_image()
	var center := product.size / 2
	if art != null and not art.is_empty():
		var bounds := art.get_used_rect()
		center = (Vector2(bounds.position) + Vector2(bounds.size) * 0.5) * product.size / Vector2(art.get_size())
	product.position = ($Well.custom_minimum_size * 0.5 - center).round()
	var rest := product.position.y
	$Well/Shine.modulate.a = 0
	$Well/Glint.modulate.a = 0
	_animation = create_tween()
	_animation.tween_property(product, "position:y", rest - 3, 0.16).from(rest + 5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_animation.tween_property(product, "position:y", rest, 0.12)
	_animation.parallel().tween_property($Well/Shine, "modulate:a", 1.0, 0.12).from(0.0)
	_animation.tween_property($Well/Glint, "modulate:a", 1.0, 0.15).from(0.0)
