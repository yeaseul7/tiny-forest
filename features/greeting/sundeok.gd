extends AnimatedSprite2D

const FIELD_SCALE := 0.6
const PORTRAIT := preload("res://assets/npcs/sundeok_portrait.png")
const SPEAKER := "순덕 할머니"
const LINES := ["아이고, 우리 아가 왔어? 밥은 먹었어?", "난 여기가 참 좋아. 가만히 앉아 있어도 보고 싶은 얼굴들이 다 오잖여."]
const Daily := preload("res://features/greeting/resident_lines.gd").TEXT
enum Mood { SMILE, WELCOME, WORRIED, REMINISCE }

static func mood_for(line: String) -> Mood:
	if line in [LINES[0], Daily["sundeok.5"], Daily["sundeok.home"], Daily["hi.sundeok.5"]]:
		return Mood.WELCOME
	if line in [LINES[1], Daily["sundeok.kind"], Daily["sundeok.bench"]]:
		return Mood.REMINISCE
	if line in [Daily["sundeok.3"], Daily["sundeok.4"], Daily["sundeok.tired"], Daily["sundeok.often"],
			Daily["sundeok.rain"], Daily["sundeok.winter"], Daily["sundeok.away"], Daily["sundeok.mark"], Daily["sundeok.scold"],
			"뽀삐야! 안 돼!", "아이고, 미안해서 어쩌나. 우리 뽀삐가 사고를 쳤네."]:
		return Mood.WORRIED
	return Mood.SMILE

const YARD_LINES := [
	"한 바퀴만 더 돌면 누가 오려나?",
	"발길이 또 회관으로 가네, 허허.",
	"저 골목만 돌면 꼭 아는 얼굴이 나와.",
	"이장도 어릴 땐 여기서 땅따먹길 했지.",
	"은주 오면 팔짱 끼고 한 바퀴 돌아야지.",
	"우리 동네는 웃음소리만 들어도 누군지 알지.",
]
const GREENS_LINES := [
	"요 여린 잎은 따로 모아 둬야지.",
	"질긴 줄기는 요렇게 쏙 빼는 겨.",
	"참기름 한 방울이면 딱이겠네.",
	"한 소쿠리 다듬어도 데치면 한 줌이여.",
	"요건 우디 몫으로 좀 덜어 놔야지.",
	"둘이 다듬으면 손보다 입이 더 바빠지는 겨.",
]

enum Activity { REST, STROLL, LOOK, RETURN, GREENS }
const HOME_PERCENT := 20

# 날씨 추첨과 독립적인 일일 일정. 같은 날짜를 불러와도 장소를 유지한다.
static func stays_home(day: int, weather_id: StringName, seed_value: int) -> bool:
	if weather_id != &"clear":
		return true
	if day == 0:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, day, "sundeok"])
	return rng.randi_range(1, 100) <= HOME_PERCENT

const SPEED := 13.0
const SEATED_SECONDS := 20.0
const SIT_SECONDS := 0.35
const SEAT_CLEARANCE := 6.0

var activity := Activity.REST
var _residents: Node
var _pixel := 1.0
var _turn: Vector2
var _seat: Vector2
var _elapsed := 0.0
var _greens_time := 0.0
var _distance := 0.0
const Speech := preload("res://features/greeting/speech_motion.gd")
var _talking := false
var _speech: Node
var _looking_up := false

func settle(grid: RefCounted, residents: Node) -> void:
	var hall = grid.village_hall
	if not hall.lot.has_area():
		return
	_residents = residents
	_pixel = grid.tile_size / 32.0
	_turn = hall.door + Vector2(-54, 54) * _pixel
	# 충돌 기준은 평상 바로 앞에 두고 앉은 몸만 상판 위로 올린다.
	_seat = hall.door + (hall.FEET[&"platform"] + Vector2.DOWN * SEAT_CLEARANCE) * _pixel
	scale = Vector2.ONE * _pixel * FIELD_SCALE
	position = _seat
	_change(Activity.GREENS)
	_elapsed = SIT_SECONDS
	_sort_greens()
	residents.register(self)
	if position != _seat:
		_change(Activity.REST)

func advance(delta: float, during_intro := false) -> void:
	if _residents == null or _talking or not is_visible_in_tree() or _residents.displacing(self):
		return
	# 첫인사를 오래 읽어도 손은 계속 움직이고 산책은 인사가 끝난 뒤 시작한다.
	if during_intro and activity != Activity.GREENS:
		return
	if not during_intro:
		_elapsed += delta
	match activity:
		Activity.REST, Activity.LOOK:
			if _elapsed >= 2.5:
				_change(Activity.STROLL if activity == Activity.REST else Activity.RETURN)
		Activity.STROLL, Activity.RETURN:
			_walk(delta)
		Activity.GREENS:
			_greens_time += delta
			if _elapsed >= SEATED_SECONDS:
				_change(Activity.REST)
			else:
				_sort_greens()

func _change(next: Activity) -> void:
	finish_remark()
	activity = next
	# 착석 중에는 신발 위치가 아니라 평상 아래에서 햇빛 그림자가 이어진다.
	var shadow := get_node_or_null("SunShadow") as Node2D
	if shadow != null:
		shadow.position.y = -SEAT_CLEARANCE / FIELD_SCALE if next == Activity.GREENS else 0.0
	_elapsed = 0.0
	_distance = 0.0
	if next == Activity.GREENS:
		_greens_time = 0.0
		_sort_greens()
	else:
		_stand()

func _walk(delta: float) -> void:
	var target := _turn if activity == Activity.STROLL else _seat
	var desired := position.move_toward(target, SPEED * _pixel * delta)
	var next: Vector2 = _residents.walk_actor(self, position, desired)
	var moved := position.distance_to(next)
	if moved > 0.001:
		flip_h = next.x < position.x
		_distance += moved / _pixel
		animation = &"walk"
		frame = floori(_distance * sprite_frames.get_animation_speed(animation) / SPEED) % sprite_frames.get_frame_count(animation)
		_residents.track_step(self, next)
		_elapsed = 0.0
	else:
		_stand()
	if position.is_equal_approx(target):
		_change(Activity.LOOK if activity == Activity.STROLL else Activity.GREENS)
	elif _elapsed > 2.0:
		# 길을 막은 농부를 통과하지 않고 잠시 기다렸다가 돌아선다.
		_change(Activity.LOOK if activity == Activity.STROLL else Activity.REST)

func ambient_lines() -> Array:
	return GREENS_LINES if activity == Activity.GREENS else YARD_LINES

func _sort_greens() -> void:
	flip_h = false
	animation = &"greens"
	$Shoes.show()
	var seated := smoothstep(0, SIT_SECONDS, minf(_elapsed, SEATED_SECONDS - _elapsed))
	# 평상 위 돗자리의 아래쪽은 발 기준점보다 13~18 논리 픽셀 위에 둔다.
	offset.y = -32.0 - roundf((13.0 + 5.0 * seated) / FIELD_SCALE)
	$SpeechAnchor.position.y = offset.y - 32.0
	frame = 1 if _looking_up else floori(_greens_time * sprite_frames.get_animation_speed(animation)) % sprite_frames.get_frame_count(animation)

func _stand() -> void:
	$SpeechAnchor.position.y = -sprite_frames.get_frame_texture(&"front", 0).get_height()
	$Shoes.hide()
	flip_h = false
	animation = &"front"
	offset.y = -sprite_frames.get_frame_texture(animation, 0).get_height() / 2.0

func prepare_chase(start: Vector2, tile_size: int) -> void:
	_pixel = tile_size / 32.0
	scale = Vector2.ONE * _pixel * FIELD_SCALE
	position = start
	_change(Activity.STROLL)

func chase_step(target: Vector2, distance: float) -> void:
	if position.is_equal_approx(target):
		return
	var next := position.move_toward(target, distance)
	if not is_equal_approx(next.x, position.x):
		flip_h = next.x < position.x
	animation = &"walk"
	_distance += position.distance_to(next) / _pixel
	position = next
	frame = floori(_distance / 7.5) % sprite_frames.get_frame_count(animation)

func start_remark() -> void:
	if _talking:
		return
	finish_remark()
	_looking_up = activity == Activity.GREENS
	if _looking_up:
		frame = 1
	_speech = Speech.begin(self, Speech.Kind.GRANDMA if _looking_up else Speech.Kind.TALK)

func finish_remark() -> void:
	if _speech != null and not _talking:
		_speech.finish()
		_speech = null
		_looking_up = false
		if activity == Activity.GREENS:
			_sort_greens()

func face_farmer(foot: Vector2) -> void:
	finish_remark()
	_talking = true
	if activity == Activity.GREENS:
		frame = 1
	else:
		var delta := foot - position
		animation = &"side" if absf(delta.x) > absf(delta.y) else &"front"
		flip_h = animation == &"side" and delta.x < 0
	_speech = Speech.begin(self, Speech.Kind.GRANDMA)

func finish_talking() -> void:
	_talking = false
	finish_remark()
	if activity == Activity.GREENS:
		_sort_greens()
	else:
		_stand()
