extends Sprite2D
## 제목 화면 전용 시계와 난수를 사용한다. 저장된 농장 날씨에는 관여하지 않는다.

enum TitleSky { CLEAR, CLOUDY, SHOWER, SUNSHOWER }
const TINT := [Color.WHITE, Color(0.88, 0.93, 1.0), Color(0.72, 0.82, 0.94), Color(1.0, 0.97, 0.91)]
const RAIN := [0.0, 0.0, 0.88, 0.45]
const TRANSITION := 2.5
const LOOP := 12.0
const REST_START := 3.0
const TAKEOFF := 6.0

@onready var _rain: CPUParticles2D = $Rain
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _sky := TitleSky.CLEAR
var _previous := TitleSky.CLEAR
var _weather_time := 0.0
var _duration: float

func _ready() -> void:
	_duration = _rng.randf_range(12.0, 20.0)
	_show_weather()
	_show_moment(0.0)

func resume_loading(time: float, previous: int, sky: int, elapsed: float, duration: float) -> void:
	_time = fposmod(time, LOOP)
	_previous = previous as TitleSky
	_sky = sky as TitleSky
	_weather_time = elapsed
	_duration = duration
	_show_moment(_time)
	_show_weather()

func fit(area: Rect2) -> void:
	# 한 장의 원화를 비율대로 채우고 넓은 창에서도 벤치 아래의 메뉴 여백을 남긴다.
	var art := texture.get_size()
	var zoom := maxf(area.size.x / art.x, area.size.y / art.y)
	scale = Vector2.ONE * zoom
	position = (area.position + (area.size - art * zoom) * Vector2(0.5, 0.75)).round()
	var origin := (area.position - position) / zoom
	var view := area.size / zoom
	var logo_zoom := minf(area.size.x / 704.0, area.size.y / 448.0)
	$Logo.scale = Vector2.ONE * logo_zoom / zoom
	$Logo.position = origin + Vector2.ONE * roundf(40.0 * logo_zoom) / zoom
	$Rain.position = origin + Vector2(view.x * 0.5, -14)
	$Rain.emission_rect_extents.x = view.x * 0.65
	_show_moment(_time)

func set_menu_open(opened: bool) -> void:
	set_process(not opened)
	_rain.speed_scale = 0.0 if opened else 1.0

func _process(delta: float) -> void:
	_time = fposmod(_time + delta, LOOP)
	_show_moment(_time)
	_weather_time += delta
	if _weather_time >= _duration:
		_weather_time -= _duration
		_previous = _sky
		_sky = ((_sky + _rng.randi_range(1, TitleSky.size() - 1)) % TitleSky.size()) as TitleSky
		_duration = _rng.randf_range(12.0, 20.0)
	_show_weather()

func _show_weather() -> void:
	var blend := smoothstep(0.0, TRANSITION, _weather_time)
	modulate = TINT[_previous].lerp(TINT[_sky], blend)
	$Logo.self_modulate = Color.WHITE / modulate
	_rain.modulate.a = lerpf(RAIN[_previous], RAIN[_sky], blend)
	_rain.visible = _rain.modulate.a > 0.0

# 장화가 벤치 뒤로 올라갔다가 빠르게 내려오며 한 번만 작게 튕긴다.
func _tap_boot(boot: Sprite2D, phase: float, side: float) -> void:
	var lift := smoothstep(0.0, 0.36, phase) - smoothstep(0.39, 0.59, phase)
	var bounce := smoothstep(0.59, 0.66, phase) - smoothstep(0.66, 0.77, phase)
	var tilt := smoothstep(0.06, 0.41, phase) - smoothstep(0.41, 0.65, phase)
	boot.position.y = 379 - roundf(12.0 * lift + 3.0 * bounce)
	boot.rotation_degrees = side * roundf(2.0 + 12.0 * tilt)

func _show_moment(t: float) -> void:
	# 네 번 번갈아 발을 구른 뒤 한 박자 쉰다.
	var beat := fposmod(t, 4.0)
	var phase := fposmod(beat, 1.6) if beat < 3.2 else 0.0
	_tap_boot($Farmer/LeftBoot, phase, 1.0)
	_tap_boot($Farmer/RightBoot, phase - 0.8, -1.0)
	_fly($Sparrow, fposmod(t + 1.9, LOOP), Vector2(433, 663))
	_fly($Companion, fposmod(t + 1.2, LOOP), Vector2(323, 663))

func _fly(bird: AnimatedSprite2D, t: float, perch: Vector2) -> void:
	# 각자 다른 지지대에 내려앉은 뒤 고개를 돌려 들판으로 날아간다.
	var edge := -position.x / scale.x - 40.0
	var departure := TAKEOFF - 1.4 if bird == $Companion else TAKEOFF
	var point := perch
	bird.visible = t < departure + 3.2
	if not bird.visible:
		return
	bird.flip_h = t >= departure - 0.5
	if t >= REST_START and t < departure:
		bird.animation = &"land"
		bird.frame = int(t > REST_START + 0.18)
	else:
		var arriving := t < REST_START
		var u := t / REST_START if arriving else 1.0 - (t - departure) / 3.2
		var height := maxf(365.0, $Logo.position.y + $Logo.get_rect().size.y * $Logo.scale.y + 80.0)
		var arc := (0.35 if arriving else 0.23) * (perch.y - height)
		point = Vector2(edge, height).lerp(perch, u)
		point.y -= sin(PI * u) * arc + sin(TAU * u * 3.0) * 4.0
		bird.animation = &"fly"
		bird.frame = int(t * bird.sprite_frames.get_animation_speed(&"fly")) % 2
	bird.position = point.round()
