extends Sprite2D
## 제목 화면 전용 시계와 난수를 사용한다. 저장된 농장 날씨에는 관여하지 않는다.

enum TitleSky { CLEAR, CLOUDY, SHOWER, SUNSHOWER }
enum Pose {
	WHOLE, BITTEN, HALF, STEM, RELEASE, FOLLOW_THROUGH, LOWER,
	REACH, GRIP, LIFT, RAISE, WINDUP, SWING,
}
const TINT := [Color.WHITE, Color(0.88, 0.93, 1.0), Color(0.72, 0.82, 0.94), Color(1.0, 0.97, 0.91)]
const RAIN := [0.0, 0.0, 0.88, 0.45]
const TRANSITION := 2.5
const LOOP := 10.0
const RELEASE := 5.8
const FLIGHT := 0.76
const BITE_INTERVAL := 1.6

@onready var _arm: AnimatedSprite2D = $Body/Arm
@onready var _head: Sprite2D = $Body/Head
@onready var _body: Node2D = $Body
@onready var _braid: Sprite2D = $Body/Braid
@onready var _sleeve: Sprite2D = $Body/Sleeve
@onready var _brace: Sprite2D = $Brace
@onready var _pocket: Sprite2D = $Pocket
@onready var _neck := _head.position
@onready var _stem: Sprite2D = $Stem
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

func fit(area: Rect2) -> void:
	# 기본 창은 원화 한 칸을 화면 한 칸에 맞춘다. 머리와 메뉴가 겹치는 작은 창에서만 축소한다.
	var art := texture.get_size()
	var zoom := minf(1.0, minf(area.size.x / 680.0, area.size.y / 436.0))
	scale = Vector2.ONE * zoom
	var view := area.size / zoom
	var pad := ((view - art).max(Vector2.ZERO) * 0.5).ceil()
	offset = -pad
	region_rect = Rect2(-pad, art + pad * 2.0)
	var origin := (view - art) * 0.5
	origin.x = maxf(origin.x, -36.0)
	origin.y = minf(origin.y, view.y - art.y)
	position = (origin * zoom).round()
	# 꼭지가 포물선의 꼭대기를 지날 때도 로고 하단과 간격을 남긴다.
	var logo_at := view * Vector2(0.06, 0.14) - position / zoom
	logo_at.y = minf(logo_at.y, 102.0)
	$Logo.position = logo_at.round()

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

func _show_moment(t: float) -> void:
	var nod := 0.0
	if t < BITE_INTERVAL * 3:
		nod = _bite(t)
	elif t < 7.1:
		_toss(t)
	else:
		_refill(t)

	# 엉덩이는 고정하고 상체가 먼저 돌아간다. 머리와 발끝은 관성으로 뒤따른다.
	var lean := _lean(t)
	var reach := smoothstep(7.15, 7.86, t) - smoothstep(8.37, 9.32, t)
	var breath := sin(t * TAU / 2.5)
	_body.rotation_degrees = snappedf(lean - 2.0 * nod + 4.0 * reach, 0.5)
	_body.position.y = 334 + roundf(breath + 2.0 * nod + 3.0 * reach)
	_head.position = _neck + Vector2(-3.0 * nod, 3.0 * nod + 5.0 * reach).round()
	_head.rotation_degrees = roundf(-4.0 * nod - 7.0 * reach - lean * 0.28)
	_braid.rotation_degrees = roundf(_lean(t - 0.14) - lean * 1.6 - 6.0 * reach + nod)
	$Boots.rotation_degrees = roundf(0.55 * _lean(t - 0.1) - 2.0 * reach + breath)
	# 오른손은 벤치에 둔 채 팔꿈치를 접어 어깨의 이동을 받친다.
	_brace.rotation_degrees = roundf(lean * 0.85 + reach * 5.0)
	_sleeve.position = _body.to_local(_brace.to_global(Vector2(-22, -39)))
	_sleeve.rotation = Vector2(7, 47).angle_to(_sleeve.position - Vector2(35, -73))
	_throw_stem(t - RELEASE)

# 뒤로 당기기 → 가속 → 팔이 뻗은 뒤 반동 → 정착
func _lean(t: float) -> float:
	return (7.0 * smoothstep(5.04, 5.56, t)
			- 18.0 * smoothstep(5.62, 5.96, t)
			+ 14.0 * smoothstep(6.02, 6.49, t)
			- 3.0 * smoothstep(6.49, 6.97, t))

func _pose(index: int, angle: float) -> void:
	_arm.frame = index
	_arm.rotation_degrees = roundf(angle)
	_arm.position.y = -74.0
	_pocket.position.y = 312.0

func _bite(t: float) -> float:
	var bite := int(t / BITE_INTERVAL)
	var u := fposmod(t, BITE_INTERVAL)
	var nod := smoothstep(0.32, 0.66, u) - smoothstep(0.8, 1.12, u)
	var rest := -12.0 if bite > 0 or u > 0.8 else 0.0
	_pose(bite + int(u >= 0.72), lerpf(rest, 17.0 + bite * 7.0, nod))
	if u > 1.1:
		nod += 0.28 * sin((u - 1.1) * TAU * 2.0)
	return nod

func _toss(t: float) -> void:
	if t < 5.31:
		_pose(Pose.STEM, -12.0 + 18.0 * smoothstep(5.03, 5.31, t))
	elif t < 5.7:
		_pose(Pose.WINDUP, 19.0 * smoothstep(5.31, 5.56, t) - 14.0 * smoothstep(5.58, 5.7, t))
	elif t < RELEASE:
		_pose(Pose.SWING, -7.0 * smoothstep(5.7, RELEASE, t))
	elif t < 5.96:
		_pose(Pose.RELEASE, 13.0 - 25.0 * smoothstep(RELEASE, 5.96, t))
	elif t < 6.34:
		_pose(Pose.FOLLOW_THROUGH, 5.0 - 35.0 * smoothstep(5.96, 6.34, t))
	else:
		_pose(Pose.LOWER, 8.0 - 13.0 * smoothstep(6.34, 6.93, t))

func _refill(t: float) -> void:
	# 허리 주머니 앞감 뒤로 손이 들어가서 보이지 않을 때 열매를 쥔다.
	if t < 7.44:
		_pose(Pose.LOWER, -5.0 - 9.0 * smoothstep(7.1, 7.44, t))
	elif t < 8.12:
		_pose(Pose.REACH, 19.0 - 14.0 * smoothstep(7.44, 7.86, t))
	elif t < 8.63:
		_pose(Pose.GRIP, 6.0 + 14.0 * smoothstep(8.25, 8.63, t))
	elif t < 8.96:
		_pose(Pose.LIFT, -16.0 + 36.0 * smoothstep(8.63, 8.96, t))
	elif t < 9.26:
		_pose(Pose.RAISE, -16.0 + 26.0 * smoothstep(8.96, 9.26, t))
	else:
		_pose(Pose.WHOLE, -29.0 * (1.0 - smoothstep(9.26, 9.65, t)))
	var dip := smoothstep(7.48, 7.96, t) - smoothstep(8.2, 8.53, t)
	var lift := smoothstep(8.23, 8.6, t) - smoothstep(8.6, 8.95, t)
	_arm.position.y += roundf(6.0 * dip - 12.0 * lift)
	_pocket.position.y += roundf(3.0 * dip)

func _throw_stem(elapsed: float) -> void:
	_stem.visible = elapsed >= 0.0 and elapsed < FLIGHT
	if not _stem.visible:
		return
	# 손끝에서 출발해 오른쪽 토마토 포기의 잎 뒤로 떨어진다.
	var u := elapsed / FLIGHT
	var point := Vector2(433, 219).lerp(Vector2(295, 360), u)
	point.y -= 4.0 * 79.0 * u * (1.0 - u)
	_stem.position = point.round()
	_stem.rotation = -TAU * u
