extends SceneTree

const SOURCE := "res://assets/concepts/character-style/headman_front_v2_source.png"
const OLD := "res://assets/concepts/character-style/headman_front_simple.png"
const OUTPUT := "res://assets/concepts/character-style/headman_front_v2.png"
const COMPARISON := "res://assets/concepts/character-style/headman_front_v2_comparison.png"

func _initialize() -> void:
	var source := Image.load_from_file(ProjectSettings.globalize_path(SOURCE))
	var old := Image.load_from_file(ProjectSettings.globalize_path(OLD))
	assert(source != null and old != null)
	var min_x := source.get_width()
	var min_y := source.get_height()
	var max_x := -1
	var max_y := -1
	for y in source.get_height():
		for x in source.get_width():
			if source.get_pixel(x, y).a > 0.5:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	assert(max_x >= min_x and max_y >= min_y)
	var crop := source.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))
	# Preserve the complete pose in the 19x42 logical sprite; nearest keeps hard pixel edges.
	var fitted := Image.create(19, 42, false, Image.FORMAT_RGBA8)
	fitted.fill(Color(0, 0, 0, 0))
	var fit_h := 42
	var fit_w := mini(19, roundi(float(crop.get_width()) * fit_h / crop.get_height()))
	var scaled := crop.duplicate()
	scaled.resize(fit_w, fit_h, Image.INTERPOLATE_NEAREST)
	fitted.blit_rect(scaled, Rect2i(0, 0, fit_w, fit_h), Vector2i((19 - fit_w) / 2, 0))
	assert(fitted.save_png(ProjectSettings.globalize_path(OUTPUT)) == OK)
	var board := Image.create(240, 228, false, Image.FORMAT_RGBA8)
	board.fill(Color("d8c7a5"))
	for index in 2:
		var sprite := old if index == 0 else fitted
		for scale in [3, 4]:
			var enlarged := sprite.duplicate()
			enlarged.resize(19 * scale, 42 * scale, Image.INTERPOLATE_NEAREST)
			var x: int = 22 + index * 120 + (120 - enlarged.get_width()) / 2
			var y: int = 6 if scale == 3 else 94
			board.blend_rect(enlarged, Rect2i(0, 0, enlarged.get_width(), enlarged.get_height()), Vector2i(x, y))
	assert(board.save_png(ProjectSettings.globalize_path(COMPARISON)) == OK)
	quit()
