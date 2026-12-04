extends NinePatchRect

signal return_requested

const REACTIONS := {
	"PERFECT": ["내 밭에 들어온 순간부터\n네놈들의 운명은 정해져 있었다.", Color("#965511"), 0],
	"GREAT": ["감히 내 농작물을 건드려?\n다 몰살시켜 주지!!", Color("#42633b"), 1],
	"GOOD": ["이번에는 봐준다.\n다음에 눈에 띄면 다 죽는다.", Color("#506848"), 2],
	"FAIL": ["내 농작물 ㅠㅠㅠ 벌레 녀석들...\n다음에 두고 보자.", Color("#6c5951"), 3],
}

var entrance: Tween
var percent := 0.0
var perfect := false
var card_height := 0

func _ready() -> void:
	%Return.pressed.connect(return_requested.emit)
	visibility_changed.connect(_on_visibility_changed)

func present(rank: String, caught: int, total: int, combo: int, rules: Resource, waiting: int) -> void:
	_stop_intro()
	perfect = rank == "PERFECT"
	card_height = 304 if perfect else 276
	var reaction: Array = REACTIONS[rank]
	%Rank.text = rank
	%Rank.add_theme_color_override("font_color", reaction[1])
	var font := %Rank.get_theme_font("font") as Font
	var half_title := ceilf(font.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, %Rank.get_theme_font_size("font_size")).x * 0.57)
	%GlintLeft.position.x = size.x / 2 - half_title - 9
	%GlintRight.position.x = size.x / 2 + half_title + 9
	%Rank.pivot_offset = (%Rank.size / 2).round()
	%Quote.text = reaction[0]
	%Portrait.frame = reaction[2]
	%Score.text = "%d/%d" % [caught, total]
	percent = 100.0 * caught / total if total > 0 else 0.0
	var pass_anchor: float = rules.good_percent / 100.0
	%Mark.anchor_left = pass_anchor
	%Mark.anchor_right = pass_anchor
	%Pass.text = tr("통과 기준 %d%%") % rules.good_percent
	%MaxCombo.text = str(combo)
	%FirstStar.visible = combo >= 5
	%SecondStar.visible = combo >= 10
	%ComboStamp.scale = Vector2.ONE
	if perfect:
		%Icon.texture = rules.reward_item.icon
		%Icon.tooltip_text = tr(rules.reward_item.display_name)
		%Prize.text = "+%d" % rules.reward_quantity
		%PendingPrize.visible = waiting > 0
		%PendingPrize.text = tr("%d개 수령 대기") % waiting
	for part in [%Rank, %GlintLeft, %GlintRight, %Portrait, %Dialogue, %ComboStamp, %Reward, %PrizeGlint]:
		part.hide()
	%Rank.scale = Vector2.ONE
	_set_meter(0)
	_shift_card(6)
	show()

	# 단일 타임라인만 진행하며 건너뛰면 남은 효과음과 콜백도 함께 취소한다.
	var strength: int = 3 - int(reaction[2])
	entrance = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	entrance.tween_method(_shift_card, 6, 0, 0.12)
	entrance.tween_callback(_show_reaction.bind(strength))
	entrance.tween_property(%Rank, "scale", Vector2.ONE * (1 + 0.015 * strength * strength), 0.13)
	entrance.parallel().tween_property(%Portrait, "position:y", 88.0, 0.13)
	if perfect:
		entrance.tween_callback(%PerfectSound.play)
	entrance.tween_property(%Rank, "scale", Vector2.ONE, 0.15)
	entrance.parallel().tween_property(%Portrait, "position:y", 89.0, 0.15)
	entrance.tween_method(_set_meter, 0.0, percent, 0.46)
	entrance.tween_callback(%GaugeSound.play)
	entrance.tween_callback(%ComboStamp.show)
	entrance.tween_property(%ComboStamp, "scale", Vector2.ONE * 1.06, 0.06)
	entrance.tween_property(%ComboStamp, "scale", Vector2.ONE, 0.08)
	if perfect:
		entrance.tween_callback(_show_prize)
		entrance.tween_property(%Icon, "position:y", -4.0, 0.09)
		entrance.tween_property(%Icon, "position:y", 0.0, 0.18).set_ease(Tween.EASE_IN)
	entrance.tween_callback(_settle)

func _show_reaction(strength: int) -> void:
	%Rank.show()
	%Dialogue.show()
	%Portrait.position.y = 91 + strength
	%Portrait.show()
	%RankSound.pitch_scale = 0.83 + 0.07 * strength
	%RankSound.volume_db = -14 + strength
	%RankSound.play()
	if strength >= 2:
		_twinkle(%GlintLeft)
	if perfect:
		_twinkle(%GlintRight)

func _show_prize() -> void:
	%Reward.show()
	%Icon.position.y = 2
	_twinkle(%PrizeGlint)
	%RewardSound.play()

func _twinkle(sprite: AnimatedSprite2D) -> void:
	sprite.show()
	sprite.frame = 0
	sprite.play("twinkle")

func _set_meter(value: float) -> void:
	%Meter.value = value
	%Rate.text = "%s%%" % String.num(floorf(value * 10) / 10.0, 1).trim_suffix(".0")

func _shift_card(pixels: int) -> void:
	offset_top = -card_height / 2.0 + pixels
	offset_bottom = card_height / 2.0 + pixels

func skip_intro() -> bool:
	if entrance == null:
		return false
	_stop_intro()
	_settle()
	return true

func _settle() -> void:
	entrance = null
	_shift_card(0)
	%Rank.show()
	%Rank.scale = Vector2.ONE
	%Portrait.show()
	%Portrait.position.y = 89
	%Dialogue.show()
	_set_meter(percent)
	%ComboStamp.show()
	%ComboStamp.scale = Vector2.ONE
	%Reward.visible = perfect
	%Icon.position.y = 0
	for sprite: AnimatedSprite2D in [%GlintLeft, %GlintRight, %PrizeGlint]:
		sprite.stop()
		sprite.hide()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_stop_intro()

func _stop_intro() -> void:
	if entrance:
		entrance.kill()
		entrance = null
	for sound: AudioStreamPlayer in [%RankSound, %PerfectSound, %GaugeSound, %RewardSound]:
		sound.stop()
