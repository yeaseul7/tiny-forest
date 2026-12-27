extends HBoxContainer

var _animation: Tween

func present(recipe: Resource, animate := true) -> void:
	$Well/Badge.show()
	$Info/Title.text = tr("%s 제작법") % tr(recipe.product.display_name)
	_show_product(recipe.product, animate)

func present_gift(item: Resource, count: int, animate := true, waiting := 0) -> void:
	var received := count - waiting
	var title := tr(item.display_name)
	if received > 0:
		title = tr("%s %d개 획득") % [title, received]
	if waiting > 0:
		title += "\n" + tr("%s %d개") % [tr("수령 대기"), waiting]
	$Well/Badge.visible = received > 0
	$Info/Title.text = title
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
