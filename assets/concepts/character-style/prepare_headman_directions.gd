extends SceneTree

# 승인한 방향별 원화와 걷기 원화를 잘라 기존 발선에 맞춘다.
const CONCEPT := "res://assets/concepts/character-style/"
const NPC := "res://assets/npcs/"
const CELL_WIDTH := 64

func _initialize() -> void:
	var standing := slice_sheet("headman_turnaround_source.png", 3, 105)
	standing.push_front(load_png(NPC + "village_headman.png"))
	var steps := slice_sheet("headman_walk_v2_source.png", 4, 103)
	var stand_sheet := Image.create_empty(256, 105, false, Image.FORMAT_RGBA8)
	var walk_sheet := Image.create_empty(256, 432, false, Image.FORMAT_RGBA8)
	for direction in 4:
		var stance: Image = standing[direction]
		var first: Image = steps[direction]
		# 옆걸음은 반대쪽 원화에 이미 팔과 발이 반대로 나와 있다.
		var opposite := [0, 2, 1, 3]
		var second := steps[opposite[direction]].duplicate() as Image
		second.flip_x()
		place(stand_sheet, stance, direction, 105)
		var passing := stance.duplicate() as Image
		passing.resize(roundi(float(stance.get_width()) * 103.0 / 105.0), 103, Image.INTERPOLATE_NEAREST)
		var baseline := direction * 108 + 106
		place(walk_sheet, first, 0, baseline)
		place(walk_sheet, passing, 1, baseline)
		place(walk_sheet, second, 2, baseline)
		place(walk_sheet, passing, 3, baseline)
	var saved_stand := stand_sheet.save_png(ProjectSettings.globalize_path(NPC + "village_headman_stand.png"))
	var saved_walk := walk_sheet.save_png(ProjectSettings.globalize_path(NPC + "village_headman_walk.png"))
	quit(0 if saved_stand == OK and saved_walk == OK else 1)

func load_png(path: String) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	image.convert(Image.FORMAT_RGBA8)
	return image

func slice_sheet(filename: String, count: int, height: int) -> Array[Image]:
	var source := load_png(CONCEPT + filename)
	var frames: Array[Image] = []
	for column in count:
		var left := roundi(float(source.get_width()) * column / count)
		var right := roundi(float(source.get_width()) * (column + 1) / count)
		var pose := source.get_region(Rect2i(left, 0, right - left, source.get_height()))
		for y in pose.get_height():
			for x in pose.get_width():
				var pixel := pose.get_pixel(x, y)
				pose.set_pixel(x, y, Color(pixel, 1.0) if pixel.a >= 0.85 else Color.TRANSPARENT)
		pose = pose.get_region(pose.get_used_rect())
		var width := roundi(float(pose.get_width()) * height / pose.get_height())
		pose.resize(width, height, Image.INTERPOLATE_NEAREST)
		frames.append(pose)
	return frames

func place(sheet: Image, pose: Image, column: int, baseline: int) -> void:
	assert(pose.get_width() <= CELL_WIDTH)
	var x := column * CELL_WIDTH + floori((CELL_WIDTH - pose.get_width()) / 2.0)
	sheet.blit_rect(pose, Rect2i(Vector2i.ZERO, pose.get_size()), Vector2i(x, baseline - pose.get_height()))
