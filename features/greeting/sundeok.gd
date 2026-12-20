extends AnimatedSprite2D

const PORTRAIT := preload("res://assets/npcs/sundeok_portrait.png")
const SPEAKER := "순덕 할머니"
const LINES := ["아이고, 우리 아가 왔어? 밥은 먹었어?", "난 여기가 참 좋아. 가만히 앉아 있어도 보고 싶은 얼굴들이 다 오잖여."]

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
const SPEED := 13.0
const SEATED_SECONDS := 20.0
const SIT_SECONDS := 0.35

var activity := Activity.REST
var _residents: Node
var _pixel := 1.0
var _turn: Vector2
var _seat: Vector2
var _elapsed := 0.0
var _greens_time := 0.0
var _distance := 0.0
var _talking := false

func settle(grid: RefCounted, residents: Node, seated: bool) -> void:
	var hall = grid.village_hall
	if not hall.lot.has_area():
		return
	_residents = residents
	_pixel = grid.tile_size / 32.0
	_turn = hall.door + Vector2(-54, 54) * _pixel
	# 충돌 기준은 평상 바로 앞에 두고 앉은 몸만 상판 위로 올린다.
	_seat = hall.door + (hall.FEET[&"platform"] + Vector2.DOWN * 6) * _pixel
	scale = Vector2.ONE * _pixel * 0.5
	position = _seat if seated else hall.door + Vector2(42, 40) * _pixel
	if seated:
		activity = Activity.GREENS
		_elapsed = SIT_SECONDS
		_sort_greens()
	else:
		_stand()
	residents.register(self)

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
	activity = next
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
	offset.y = -58.0 - roundf(10.0 * seated)
	$SpeechAnchor.position.y = offset.y - 32.0
	frame = floori(_greens_time * sprite_frames.get_animation_speed(animation)) % sprite_frames.get_frame_count(animation)

func _stand() -> void:
	$SpeechAnchor.position.y = -sprite_frames.get_frame_texture(&"front", 0).get_height()
	$Shoes.hide()
	flip_h = false
	animation = &"front"
	offset.y = -sprite_frames.get_frame_texture(animation, 0).get_height() / 2.0

func face_farmer(foot: Vector2) -> void:
	_talking = true
	if activity == Activity.GREENS:
		frame = 1
		return
	var delta := foot - position
	animation = &"side" if absf(delta.x) > absf(delta.y) else &"front"
	flip_h = animation == &"side" and delta.x < 0

func finish_talking() -> void:
	_talking = false
	if activity == Activity.GREENS:
		_sort_greens()
	else:
		_stand()
