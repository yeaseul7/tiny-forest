extends SceneTree
func crop_alpha(image: Image, rect: Rect2i) -> Image:
	var part := image.get_region(rect)
	var min_x := part.get_width()
	var min_y := part.get_height()
	var max_x := -1
	var max_y := -1
	for y in part.get_height():
		for x in part.get_width():
			if part.get_pixel(x, y).a > 0.1:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	return part.get_region(Rect2i(min_x, min_y, max_x-min_x+1, max_y-min_y+1))
func _initialize() -> void:
	var generated := Image.load_from_file(ProjectSettings.globalize_path("res://assets/concepts/character-style/headman_front_v3_source.png"))
	var old_front := Image.load_from_file(ProjectSettings.globalize_path("res://assets/npcs/village_headman_idle.png"))
	var walk := Image.load_from_file(ProjectSettings.globalize_path("res://assets/npcs/village_headman_walk.png"))
	var new_cut := crop_alpha(generated, Rect2i(0,0,generated.get_width(),generated.get_height()))
	new_cut.resize(48, 105, Image.INTERPOLATE_NEAREST)
	new_cut.save_png(ProjectSettings.globalize_path("res://assets/concepts/character-style/headman_front_v3.png"))
	var imgs: Array[Image] = [crop_alpha(old_front, Rect2i(0,0,48,105)), new_cut, crop_alpha(walk, Rect2i(0,108,64,108))]
	var board := Image.create(540, 340, false, Image.FORMAT_RGBA8)
	board.fill(Color("dfd1b5"))
	for i in 3:
		var img := imgs[i]
		var scale := 3
		img.resize(img.get_width()*scale, img.get_height()*scale, Image.INTERPOLATE_NEAREST)
		var x := i*180+(180-img.get_width())/2
		var y := (340-img.get_height())/2
		board.blend_rect(img, Rect2i(0,0,img.get_width(),img.get_height()), Vector2i(x,y))
	board.save_png(ProjectSettings.globalize_path("res://assets/concepts/character-style/headman_front_v3_comparison.png"))
	quit()
