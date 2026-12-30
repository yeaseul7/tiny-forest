extends AnimatedSprite2D

const FIRE_SOUND := preload("res://assets/audio/campfire.wav")
const COOKING_SOUND := preload("res://assets/audio/campfire_cooking.mp3")

var _cooking := false
var burning := false
var charcoal := false
var embers := AnimatedSprite2D.new()
var light := PointLight2D.new()
var crackle := AudioStreamPlayer.new()
var smoke := Sprite2D.new()
var cycle := 0.0
var finish := AudioStreamPlayer.new()

func _ready() -> void:
	sprite_frames = preload("res://assets/structures/campfire_frames.tres")
	offset = Vector2(0, -10)
	play(&"cold")
	embers.sprite_frames = sprite_frames
	embers.scale = Vector2(0.75, 0.5)
	embers.position = Vector2(0, -9)
	embers.self_modulate = Color("ff6642")
	embers.speed_scale = 0.55
	embers.hide()
	add_child(embers)
	light.texture = preload("res://config/art/fire_light.tres")
	light.color = Color("ff9c46")
	light.position = offset
	light.shadow_enabled = false
	add_child(light)
	light.hide()
	finish.bus = &"Effects"
	finish.stream = preload("res://assets/audio/result_reward.wav")
	finish.volume_db = -14.0
	add_child(finish)
	crackle.add_to_group(&"settings_audio")
	crackle.bus = &"Ambience"
	crackle.stream = FIRE_SOUND
	add_child(crackle)
	smoke.texture = preload("res://assets/effects/hoe_dust.png")
	smoke.hframes = 5
	smoke.frame = 4
	smoke.scale = Vector2(0.5, 0.5)
	add_child(smoke)
	smoke.hide()

func set_burning(value: bool, coal := false) -> void:
	if burning == value and charcoal == coal:
		return
	burning = value
	charcoal = coal
	play(&"burn" if burning and not coal else &"cold")
	embers.visible = coal
	if coal:
		embers.play(&"burn")
		smoke.hide()
	else:
		embers.stop()
	light.color = Color("ff693d") if coal else Color("ff9c46")
	if not burning:
		crackle.stop()
		light.hide()
		smoke.hide()

func update_light(strength: float) -> void:
	light.visible = strength > 0.0 and burning
	if light.visible:
		light.energy = strength * (0.63 + 0.02 * frame)

func _process(delta: float) -> void:
	if not burning:
		return
	cycle = fmod(cycle + delta, 2.6)
	smoke.visible = not charcoal and cycle < 1.6
	smoke.position = Vector2(roundf(3.0 * cycle), -34 - roundf(9 * cycle))
	smoke.modulate = Color(0.64, 0.7, 0.78, maxf(0.0, 0.4 - cycle * 0.25))

func set_audible(audible: bool, distance: float) -> void:
	if not audible or not burning:
		if crackle.playing:
			crackle.stop()
		return
	# 같은 재생기를 써서 불소리가 겹치거나 매 프레임 처음부터 재생되지 않게 한다.
	var sound: AudioStream = COOKING_SOUND if _cooking else FIRE_SOUND
	if crackle.stream != sound:
		crackle.stream = sound
	crackle.volume_db = linear_to_db(maxf(0.0001, (0.12 if charcoal else 0.24) * (1.0 - distance / 180.0)))
	if not crackle.playing:
		crackle.play()

# 음식과 진행 표시는 플레이어가 떠나도 이 모닥불에 남는다.
const Meal := preload("res://features/cooking/camp_meal.gd")
var dish: Sprite2D
var steam: Sprite2D
var skewer: Sprite2D
var gauge: Node2D
var glint: AnimatedSprite2D

func _prepare_meal_view() -> void:
	skewer = Sprite2D.new()
	skewer.texture = preload("res://assets/structures/cooking_skewer.png")
	skewer.z_index = 1
	add_child(skewer)
	dish = Sprite2D.new()
	dish.z_index = 2
	add_child(dish)
	steam = Sprite2D.new()
	steam.texture = preload("res://assets/effects/cooking_steam.png")
	steam.z_index = 2
	add_child(steam)
	gauge = preload("res://features/ui/work_gauge.tscn").instantiate()
	gauge.position = Vector2(0, -45)
	add_child(gauge)
	glint = AnimatedSprite2D.new()
	glint.sprite_frames = preload("res://assets/effects/ripe_glint_frames.tres")
	glint.position = Vector2(0, -29)
	glint.z_index = 3
	add_child(glint)
	glint.play(&"twinkle")

func show_meal(meal: Meal, cook: Node2D) -> void:
	_cooking = meal != null and not meal.ready
	if dish == null:
		if meal == null:
			return
		_prepare_meal_view()
	if meal == null:
		dish.hide()
		steam.hide()
		skewer.hide()
		glint.hide()
		gauge.sync_progress(false, false, 0.0)
		return
	var done := meal.ready
	if done and not meal.burnt and gauge.visible and not glint.visible and crackle.playing:
		finish.play()
	var bob := roundf(sin(cycle * TAU / 2.6)) if burning else 0.0
	dish.show()
	dish.texture = meal.food.icon
	dish.position = Vector2(0, -30 if done else -24 + bob)
	dish.scale = Vector2.ONE * (0.72 if done else 0.5)
	var warning := burning and meal.stage == Meal.Stage.WARNING
	glint.visible = done and not meal.burnt
	dish.modulate = Color.WHITE
	if meal.burnt:
		dish.modulate = Color(0.25, 0.19, 0.16)
	elif warning:
		dish.modulate = Color.WHITE.lerp(Color(1.0, 0.5, 0.28), 0.5 + 0.5 * sin(cycle * TAU * 2.0))
	steam.visible = burning and (not done or warning or meal.burnt)
	steam.modulate = Color(0.22, 0.2, 0.18) if meal.burnt else (Color(0.56, 0.45, 0.36) if warning else Color.WHITE)
	steam.position = dish.position + Vector2(0, (-15 if done else -10) - floorf(fmod(cycle, 1.3) * 3.0))
	skewer.visible = not done
	if not done:
		var handle := Vector2(-15, -10)
		if cook:
			var relative := to_local(cook.global_position)
			handle = relative + Vector2(-signf(relative.x) * 11, -17)
		skewer.position = (handle + dish.position) * 0.5
		skewer.rotation = handle.angle_to_point(dish.position)
		skewer.scale = Vector2(handle.distance_to(dish.position) / skewer.texture.get_width(), 0.66)
	gauge.sync_progress(not done, done, meal.elapsed / meal.food.cook_seconds)
