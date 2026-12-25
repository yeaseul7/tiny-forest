extends SceneTree

const Farmer := preload("res://tests/resident_poses_farmer.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	check_sheets()
	check_walk_alignment()
	var headman: Node2D = load("res://features/greeting/headman.tscn").instantiate()
	headman.visible = true
	root.add_child(headman)
	var body: Sprite2D = headman.get_node("Art/Body")
	body.set_process(false)
	var pose: Sprite2D = body.get_child(1)
	var stride: AnimatedSprite2D = body.get_child(0)
	var poses: SpriteFrames = body.pose_frames
	check(pose.visible and not stride.visible and body.self_modulate.a == 0.0, "정면 대기 동작으로 시작한다")
	check(pose.texture == poses.get_frame_texture(&"idle", 0) and pose.offset == body.offset, "대기 첫 프레임을 기존 발 기준점에 놓는다")
	body._process(0.31)
	check(pose.texture == poses.get_frame_texture(&"idle", 1), "대기는 프레임 길이만큼 지나면 다음 프레임으로 넘어간다")

	body._process(0.6)
	check(pose.texture == poses.get_frame_texture(&"idle", 2), "대기 자세별로 지정한 유지 시간 반영")
	body.play_action()
	check(body.is_acting() and pose.texture == poses.get_frame_texture(&"action", 0), "가끔 하는 행동을 첫 프레임부터 재생한다")
	for i in 4:
		body._process(0.26)
	check(not body.is_acting() and pose.texture == poses.get_frame_texture(&"idle", 0), "행동은 한 번만 재생하고 대기 첫 자세로 돌아간다")

	var farmer: Node2D = Farmer.new()
	root.add_child(farmer)
	farmer.position = headman.position + Vector2(40, 0)
	body.play_action()
	body._process(0.01)
	check(body.is_acting(), "가까이 와도 진행 중인 행동은 마친다")
	for i in 4:
		body._process(0.26)
	body._process(0.01)
	check(not body.is_acting() and pose.visible and not stride.visible and pose.texture == poses.get_frame_texture(&"stand", 2), "행동을 마치면 오른쪽 전용 서기 자세로 바라본다")
	farmer.position = headman.position + Vector2(0, 30)
	body._process(0.01)
	check(pose.visible and pose.texture == poses.get_frame_texture(&"idle", 0) and not stride.visible, "아래쪽 농부는 정면 대기 첫 자세로 바라본다")
	body._process(5.0)
	check(pose.texture == poses.get_frame_texture(&"idle", 0), "농부를 바라보는 동안 대기 동작을 멈춘다")

	farmer.position = headman.position + Vector2(200, 0)
	body.play_action()
	farmer.position = headman.position + Vector2(40, 0)
	farmer.interaction_blocked = true
	body._process(0.01)
	check(not body.is_acting() and pose.visible and pose.texture == poses.get_frame_texture(&"stand", 2), "말을 걸면 행동을 즉시 멈추고 농부를 바라본다")
	farmer.interaction_blocked = false

	for direction in [Vector2.LEFT, Vector2.UP]:
		farmer.position = headman.position + direction * 30.0
		body.face_farmer(farmer)
		var frame := 1 if direction == Vector2.LEFT else 3
		check(not stride.visible and pose.texture == poses.get_frame_texture(&"stand", frame) and pose.offset == Vector2(-32, -105), "왼쪽과 뒤쪽 대기는 전용 원화와 같은 발선 사용")
	for direction in [&"down", &"left", &"right", &"up"]:
		var frames: SpriteFrames = stride.sprite_frames
		check(frames.get_frame_count(direction) == 4, "이장님 각 방향의 걷기 네 프레임")
		for index in 4:
			var image := frames.get_frame_texture(direction, index).get_image()
			check(image.get_size() == Vector2i(64, 108) and image.get_used_rect().end.y == 106, "이장님 걷기 셀 및 발선 고정")
		check(not same_visible(frames.get_frame_texture(direction, 0).get_image(), frames.get_frame_texture(direction, 2).get_image()), "이장님 양쪽 디딤 자세 구분")

	body.cross_threshold(0.5, Vector2.LEFT)
	check(stride.position.y < 0.0, "문턱을 넘는 중에만 몸체를 위로 표시한다")
	headman.walk(PI, Vector2.LEFT)
	check(is_zero_approx(stride.position.y), "문턱에서 일반 걷기로 돌아오면 발 높이를 복원한다")
	body._process(1.0)
	check(stride.visible and not pose.visible and stride.animation == &"left", "걷는 동안에는 걷기 시트만 표시한다")
	farmer.position = headman.position + Vector2(200, 0)
	headman.stand()
	check(pose.visible and not stride.visible and body.self_modulate.a == 0.0, "멈추면 정면 대기 동작으로 돌아간다")
	body._until_action = 0.0
	body._process(0.01)
	check(body.is_acting(), "대기 간격이 끝나면 가끔 하는 행동을 시작한다")
	check(body._until_action >= body.action_interval.x and body._until_action <= body.action_interval.y, "다음 행동까지 8~15초를 기다린다")
	check_weather(body)
	headman.free()
	var woody := Sprite2D.new()
	woody.set_script(load("res://features/greeting/resident_body.gd"))
	woody.set("stride_frames", load("res://assets/npcs/woody_frames.tres"))
	woody.set("pose_frames", load("res://assets/npcs/woody_poses.tres"))
	woody.set("action_animation", &"split")
	woody.texture = load("res://assets/npcs/woody.png")
	woody.offset = Vector2(-24, -84)
	root.add_child(woody)
	woody.set_process(false)
	var woody_stride: AnimatedSprite2D = woody.get_child(0)
	var woody_pose: Sprite2D = woody.get_child(1)
	var directions := [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]
	for index in directions.size():
		var direction: Vector2 = directions[index]
		farmer.position = woody.position + direction * 40
		woody._process(0.01)
		var upper: AtlasTexture = woody.pose_frames.get_frame_texture(&"idle" if index == 0 else &"stand", index)
		check(woody_pose.visible and not woody_stride.visible and woody_pose.texture == upper, "우디가 농부 쪽으로 돌아선다 %s" % direction)
		check(woody_pose.offset == woody.offset, "서 있는 네 방향에서 두 발을 같은 발선에 고정한다")
		if index == 0:
			check(not woody._boots.is_visible_in_tree() and upper.get_image().get_used_rect().end.y == -woody.offset.y, "정면은 대기 원화 한 장으로 발까지 표시한다")
		else:
			check(woody._boots.is_visible_in_tree() and woody._boots.get_rect().end.y == 0.0, "옆·뒤 서기 자세의 장화는 같은 발선에 놓인다")
			var boots: AtlasTexture = woody._boots.texture
			check(boots.atlas == upper.atlas and boots.region == Rect2(upper.region.position + Vector2(6, 62), Vector2(36, 22)), "상체 바로 아래의 같은 방향 장화를 표시한다")
		woody.start_talking(farmer)
		check(woody_pose.texture == upper and woody_pose.material != null and woody._boots.material == null, "대화 중에는 같은 방향을 유지하고 상체만 움직인다")
		woody.stop_talking()
	woody.play_action()
	check(not woody._boots.is_visible_in_tree(), "장작을 팰 때 서기 자세의 장화가 겹치지 않는다")
	woody.walk(0.0, Vector2.LEFT)
	check(woody_stride.visible and not woody._boots.is_visible_in_tree(), "걸을 때 걷기 시트의 발만 보인다")
	woody.stand()
	woody.walk_by(Vector2(10, 0), 32.0)
	check(woody_stride.animation == &"right" and woody_stride.frame == 1, "우디가 실제로 걸은 거리로 박자를 결정")
	woody.walk_by(Vector2.ZERO, 32.0)
	check(woody_stride.frame == 1, "이동하지 않으면 걸음 유지")
	woody.walk_by(Vector2(0, -10), 32.0)
	check(woody_stride.animation == &"up" and woody_stride.frame == 2, "길을 꺾어도 두 번째 발로 이어짐")
	woody.face_direction(Vector2.RIGHT)
	woody.play_action()
	check(woody.is_acting(), "걷다 돌아선 뒤 작업을 재개할 수 있음")
	woody.free()
	farmer.free()
	print("주민 평소 동작 검사 %d개, 실패 %d개" % [checks, failures])
	quit(1 if failures else 0)

func check_sheets() -> void:
	for spec in [
		["village_headman", &"idle", 4, 0.30], ["village_headman", &"action", 4, 0.25],
		["shopkeeper", &"idle", 4, 0.25], ["shopkeeper", &"action", 6, 0.15],
		["woody", &"idle", 4, 0.30], ["woody", &"plane", 4, 1.0 / 6.0], ["woody", &"split", 6, 1.0 / 7.0],
	]:
		var name: String = spec[0]
		var animation: StringName = spec[1]
		var frames: SpriteFrames = load("res://assets/npcs/%s_poses.tres" % name)
		var label := "%s %s" % [name, animation]
		check(frames.get_frame_count(animation) == spec[2], label + " 프레임 수")
		check(frames.get_animation_loop(animation) == (animation == &"idle"), label + " 반복 설정")
		check(is_equal_approx(1.0 / frames.get_animation_speed(animation), spec[3]), label + " 프레임 길이")
		var front: Texture2D = load("res://assets/npcs/%s.png" % name)
		var work_sheet := animation in [&"plane", &"split"]
		var size := Vector2i(128, 116) if work_sheet else Vector2i(front.get_size())
		var foot_row := Rect2i(0, front.get_height() - 10, front.get_width(), 10)
		var reference := front.get_image().get_region(foot_row)
		for index in frames.get_frame_count(animation):
			var frame := frames.get_frame_texture(animation, index).get_image()
			check(frame.get_size() == size, "%s %d번 칸 크기" % [label, index])
			if not work_sheet:
				check(same_visible(frame.get_region(foot_row), reference), "%s %d번 발 위치 고정" % [label, index])
		if not work_sheet:
			var first := frames.get_frame_texture(animation, 0).get_image()
			var last := frames.get_frame_texture(animation, frames.get_frame_count(animation) - 1).get_image()
			check(same_visible(first, last), label + " 마지막 프레임이 첫 자세로 돌아온다")

## 가져오기의 투명 테두리 보정은 보이지 않는 픽셀의 색만 바꾸므로 보이는 픽셀끼리 비교한다.
func same_visible(a: Image, b: Image) -> bool:
	if a.get_size() != b.get_size():
		return false
	for y in a.get_height():
		for x in a.get_width():
			var left := a.get_pixel(x, y)
			var right := b.get_pixel(x, y)
			if left.a != right.a or (left.a > 0.0 and left != right):
				return false
	return true

func check_weather(body: Sprite2D) -> void:
	for id in ["clear", "rain", "snow", "drought", "thunderstorm", "typhoon"]:
		var definition: Resource = load("res://config/weather/%s.tres" % id)
		check(definition.calms_residents == (id in ["thunderstorm", "typhoon"]), "%s 날씨의 주민 행동 쉼 설정" % id)
	var view: Node2D = load("res://features/world/weather_view.tscn").instantiate()
	root.add_child(view)
	view.weather = load("res://config/weather/thunderstorm.tres")
	for i in 4:
		body._process(0.3)
	body._until_action = 0.0
	body._process(0.01)
	check(not body.is_acting(), "뇌우에는 가끔 하는 행동을 시작하지 않는다")
	body._process(20.0)
	check(not body.is_acting() and body.get_child(1).visible, "뇌우 동안에는 대기 동작만 계속한다")
	body.play_action()
	check(body.is_acting(), "이벤트가 직접 요청한 행동은 날씨와 관계없이 재생한다")
	for i in 6:
		body._process(0.3)
	view.weather = load("res://config/weather/rain.tres")
	body._until_action = 0.0
	body._process(0.01)
	check(body.is_acting(), "비는 가끔 하는 행동을 막지 않는다")
	view.free()

func check_walk_alignment() -> void:
	for who in ["village_headman", "shopkeeper", "woody"]:
		var frames: SpriteFrames = load("res://assets/npcs/%s_frames.tres" % who)
		for direction in frames.get_animation_names():
			var top := 26 if who == "woody" else 3
			var height := 30 if who == "woody" else 40
			var head := Rect2i(0, top, 64, height)
			var first := frames.get_frame_texture(direction, 0).get_image().get_region(head)
			for i in 4:
				var image := frames.get_frame_texture(direction, i).get_image()
				var area := head
				area.position.y += i % 2
				check(same_visible(first, image.get_region(area)) and image.get_used_rect().end.y == 106, "%s %s %d 얼굴과 발선 유지" % [who, direction, i])
		if who != "village_headman":
			var poses: SpriteFrames = load("res://assets/npcs/%s_poses.tres" % who)
			var blink := poses.get_frame_duration(&"idle", 1) / poses.get_animation_speed(&"idle")
			check(blink > 0.1 and blink < 0.15, who + " 짧게 눈을 깜박임")
			var idle := poses.get_frame_texture(&"idle", 0).get_image()
			var feet := Rect2i(0, idle.get_height() - 12, idle.get_width(), 12)
			for i in poses.get_frame_count(&"gesture"):
				var gesture := poses.get_frame_texture(&"gesture", i).get_image()
				check(same_visible(idle.get_region(feet), gesture.get_region(feet)), "%s 대화 동작 %d 발 위치 유지" % [who, i])
	var couple := preload("res://features/greeting/couple_motion.gd").new()
	couple.sprite_frames = preload("res://assets/npcs/farm_couple_frames.tres")
	couple.play_outside(&"right")
	couple.set_frame_and_progress(2, 0.5)
	couple.play_outside(&"up")
	check(couple.frame == 2 and is_equal_approx(couple.frame_progress, 0.5), "부부는 모퉁이를 돌아도 보행 박자 유지")
	couple.free()
