extends Node2D
## 오늘 날씨의 월드 색조·파티클·환경음과 가뭄 밭 갈라짐을 담당한다. 농사 상태는 바꾸지 않는다.

const STORM_DB := -23.0
const STORM_INDOOR_DB := -28.0
const STORM_FADE_SECONDS := 1.5

var grid: RefCounted
var weather: Resource
var _hour := 13.0
var _indoors := false
var _storm_fade: Tween
@onready var _storm: AudioStreamPlayer = $Thunderstorm
@onready var _tint: CanvasModulate = $Tint
@onready var _sky: Node2D = $Sky
@onready var _field: ColorRect = $Daylight/Field
@onready var _shafts: ColorRect = $Daylight/Shafts

# xy는 높이 1당 지면 변위, z는 그림자 농도, w는 낮은 햇빛의 세기.
static func sun_at(hour: float, cloud: float) -> Vector4:
	var dawn := Vector4(0.68, 0.37, 0.21, 0.78)
	var noon := Vector4(0.0, 0.12, 0.16, 0.0)
	var sunset := Vector4(-0.76, 0.41, 0.27, 1.0)
	var moon := Vector4(-0.14, 0.16, 0.09, 0.0)
	var sun := dawn.lerp(noon, smoothstep(6.0, 13.0, hour))
	sun = sun.lerp(sunset, smoothstep(13.0, 18.5, hour))
	sun = sun.lerp(moon, smoothstep(18.5, 20.5, hour))
	sun = sun.lerp(dawn, smoothstep(21.9, 22.0, hour))
	sun.z *= 1.0 - cloud * 0.78
	sun.w *= 1.0 - cloud
	return sun

func set_hour(hour: float) -> void:
	_hour = hour
	var tint: Color = weather.tint if weather != null else Color.WHITE
	var cloud := 1.0 - smoothstep(0.55, 1.0, tint.r)
	RenderingServer.global_shader_parameter_set("forest_sun", sun_at(hour, cloud))
	var night := smoothstep(18.5, 20.5, hour) * (1.0 - smoothstep(21.9, 22.0, hour))
	var moon := Color(0.46, 0.56, 0.76).lerp(Color(0.68, 0.72, 0.84), cloud)
	_tint.color = tint * Color.WHITE.lerp(moon, night)
	_shafts.material.set_shader_parameter("night", night)
	# 한낮에는 전체 색 보정과 화면 복사를 생략한다. 빛줄기는 별도로 더한다.
	_field.visible = hour < 10.0 or hour > 16.0
	if _field.visible:
		_field.material.set_shader_parameter("hour", hour)

func _ready() -> void:
	# 주민이 오늘 날씨에 맞춰 가끔 하는 행동을 쉴지 찾는다.
	add_to_group(&"weather_view")

func bind(farm_grid: RefCounted) -> void:
	if grid != null:
		grid.tile_updated.disconnect(_on_tile_updated)
		grid.boundary_changed.disconnect(queue_redraw)
	grid = farm_grid
	grid.tile_updated.connect(_on_tile_updated)
	grid.boundary_changed.connect(queue_redraw)
	queue_redraw()

func present(next: Resource) -> void:
	if next == weather:
		return
	var was_storm: bool = weather != null and weather.id == &"thunderstorm"
	weather = next
	var is_storm: bool = weather != null and weather.id == &"thunderstorm"
	if was_storm != is_storm:
		_fade_storm(is_storm)
	_shafts.visible = weather == null or weather.id in [&"clear", &"drought"]
	_tint.color = weather.tint if weather != null else Color.WHITE
	_field.material.set_shader_parameter("overcast", 1.0 - smoothstep(0.55, 1.0, _tint.color.r))
	set_hour(_hour)
	for emitter in _sky.get_children():
		_sky.remove_child(emitter)
		emitter.queue_free()
	if weather != null:
		for layer: Resource in weather.particles:
			_sky.add_child(_emitter(layer))
	_follow_view()
	queue_redraw()

func set_indoors(indoors: bool) -> void:
	if _indoors == indoors:
		return
	_indoors = indoors
	if weather != null and weather.id == &"thunderstorm":
		_fade_storm(true, 0.6)

func _fade_storm(active: bool, seconds := STORM_FADE_SECONDS) -> void:
	if _storm_fade:
		_storm_fade.kill()
	if active and not _storm.playing:
		_storm.volume_linear = 0.0
		_storm.play()
	_storm_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var target_db := STORM_INDOOR_DB if _indoors else STORM_DB
	_storm_fade.tween_property(_storm, "volume_linear", db_to_linear(target_db) if active else 0.0, seconds)
	if not active:
		_storm_fade.tween_callback(_storm.stop)

func _process(_delta: float) -> void:
	_follow_view()

func _follow_view() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	if _shafts.visible:
		_shafts.material.set_shader_parameter("world_rect", Vector4(view.position.x, view.position.y, view.size.x, view.size.y))
	for emitter: CPUParticles2D in _sky.get_children():
		emitter.global_position = view.get_center()
		emitter.emission_rect_extents = view.size * 0.5

func _emitter(layer: Resource) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	var pixel: float = grid.tile_size / 32.0 if grid != null else 1.0
	emitter.texture = layer.texture
	emitter.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	emitter.amount = layer.amount
	emitter.lifetime = layer.lifetime
	emitter.preprocess = layer.lifetime
	emitter.local_coords = false
	emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emitter.gravity = Vector2.ZERO
	emitter.direction = layer.velocity.normalized() if layer.velocity != Vector2.ZERO else Vector2.DOWN
	emitter.spread = layer.spread
	emitter.initial_velocity_min = layer.velocity.length() * pixel
	emitter.initial_velocity_max = emitter.initial_velocity_min
	emitter.scale_amount_min = pixel
	emitter.scale_amount_max = pixel
	if layer.frames > 1:
		var material := CanvasItemMaterial.new()
		material.particles_animation = true
		material.particles_anim_h_frames = layer.frames
		material.particles_anim_v_frames = 1
		material.particles_anim_loop = false
		emitter.material = material
		if layer.animate:
			emitter.anim_speed_min = 1.0
			emitter.anim_speed_max = 1.0
		else:
			emitter.anim_offset_max = 1.0
	if layer.spin:
		emitter.angle_max = 360.0
		emitter.angular_velocity_min = -180.0
		emitter.angular_velocity_max = 180.0
	return emitter

func _on_tile_updated(_cell: Vector2i) -> void:
	queue_redraw()

func cracked_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null or weather == null or weather.dry_cracks == null:
		return cells
	for y in range(grid.home.position.y, grid.home.end.y):
		for x in range(grid.home.position.x, grid.home.end.x):
			var cell := Vector2i(x, y)
			if grid.is_farmland(cell) and not grid.is_watered(cell) and grid.planted_seed(cell).is_empty():
				cells.append(cell)
	return cells

func _draw() -> void:
	var cells := cracked_cells()
	if cells.is_empty():
		return
	var size := float(grid.tile_size)
	var half := Vector2.ONE * size * 0.5
	for cell in cells:
		# 타일 좌표 해시로 뒤집기 4변형을 고정해 반복 무늬를 줄인다.
		var variant := posmod(hash(cell), 4)
		var flip := Vector2(-1 if variant & 1 else 1, -1 if variant & 2 else 1)
		draw_set_transform(Vector2(cell) * size + half, 0.0, flip)
		draw_texture_rect(weather.dry_cracks, Rect2(-half, half * 2.0), false)
	draw_set_transform(Vector2.ZERO)
