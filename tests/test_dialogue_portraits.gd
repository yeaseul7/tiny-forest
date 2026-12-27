extends "res://tests/test_first_greeting.gd"

const Woody := GREETING.WoodyMood
const Headman := GREETING.HeadmanMood
const Grandma := GREETING.Sundeok.Mood
const Shop := preload("res://features/shop/seed_shop.gd")
const VISIT_REACTIONS := {
	"house_offer": {"kind": Woody.SURPRISED, "wait": Woody.NEUTRAL, "rude": Woody.WORRIED},
	"house_done": {"thanks": Woody.SHY, "home": Woody.NEUTRAL, "rude": Woody.WORRIED},
	"block_reply": {"praise": Woody.SHY, "thanks": Woody.NEUTRAL, "simple": Woody.NEUTRAL},
	"fire_reply": {"together": Woody.HAPPY, "curious": Woody.NEUTRAL, "alone": Woody.WORRIED},
}
var talk: GREETING

func expect_face(sheet: Texture2D, mood: int, detail: String) -> void:
	var face := talk.get_node("Dialogue/Portrait").texture as AtlasTexture
	var side := sheet.get_height()
	check(face != null and face.atlas == sheet and face.region == Rect2(mood * side, 0, side, side), detail)

func run() -> void:
	var game = await open_farm()
	game.set_process(false)
	Fixture.finish_first_greeting(game)
	talk = game.get_node("FirstGreeting")
	# 한 농장에서 모든 선택지를 순회하므로 호감도와 저장에는 반영하지 않는다.
	talk.choice_made.disconnect(game._record_choice)
	var grandma = game.get_node("Farm/Sundeok")
	for fenced in [false, true]:
		var topic := "poppy_fenced" if fenced else "poppy"
		for index in 3:
			var answer: String = GREETING.REPLIES[topic][index][0]
			var mood: int = {"kind": Grandma.WELCOME, "worried": Grandma.SMILE if fenced else Grandma.WORRIED, "scold": Grandma.WORRIED}[answer]
			talk.ask_poppy(grandma, "", func(): pass, fenced)
			talk._advance()
			talk._advance()
			talk._answer_offer(index)
			expect_face(grandma.PORTRAIT, mood, topic + " · " + answer)
			talk._advance()
			talk.ask_poppy(grandma, answer, func(): pass, fenced)
			expect_face(grandma.PORTRAIT, mood, "저장한 답변 복원 · " + answer)
			talk._advance()

	for topic: String in VISIT_REACTIONS:
		for index in 3:
			var answer: String = GREETING.REPLIES[topic][index][0]
			talk.visits.step = talk.visits.Step.TALK
			talk.visits.pending_reply = topic
			var prompt := talk.visits.reply_prompt()
			if topic == "house_offer":
				prompt = talk.visits.HOUSE_RAIN
			elif topic == "house_done":
				prompt = talk.visits.HOUSE_DONE[-1]
			talk.guest_dialogue("우디", GREETING.WOODY_PORTRAITS, PackedStringArray([prompt]), func(): pass)
			talk._answer_offer(index)
			expect_face(GREETING.WOODY_PORTRAITS, VISIT_REACTIONS[topic][answer], topic + " · " + answer)
			talk._advance()
			if topic in ["house_offer", "house_done"]:
				expect_face(GREETING.WOODY_PORTRAITS, Woody.NEUTRAL, "다음 안내로 넘어가면 첫 반응 표정을 해제")
				talk._advance()
	talk.visits.step = talk.visits.Step.IDLE

	talk.show()
	for phase in [GREETING.Phase.EASY_LIFE, GREETING.Phase.UNTIDY]:
		talk.phase = phase
		talk._show_line()
		expect_face(GREETING.HEADMAN, Headman.TUT, "농사를 가볍게 보는 답에 혀를 차는 이장님")
	for phase in [GREETING.Phase.CITY_LIFE, GREETING.Phase.UNSURE]:
		talk.phase = phase
		talk._show_line()
		expect_face(GREETING.HEADMAN, Headman.NORMAL, "이장님의 위로")
	talk.phase = GREETING.Phase.DONE
	talk.met_at_tent = true
	game.grid.season_id = "autumn"
	game.inventory.progression.levels["farming"] = 3
	for index in 3:
		talk.show()
		talk.kimjang = GREETING.Kimjang.NOT_OFFERED
		talk._visit_kimjang(game.inventory)
		talk._show_line()
		talk._skip_visit_dialogue()
		talk._answer_offer(index)
		check(not talk._offering_kimjang, "김장 답변 후 선택지 닫힘")
		var answer: String = GREETING.REPLIES.kimjang[index][0]
		expect_face(GREETING.HEADMAN, Headman.LAUGH if answer == "accept" else Headman.NORMAL, "김장 · " + answer)
		talk._advance()

	var visit = game.get_node("Farm/NewRegular")
	var reactions := {"regular": [Shop.Mood.HAPPY, Shop.Mood.HAPPY], "goods": [Shop.Mood.NEUTRAL], "craft": [Shop.Mood.SURPRISED, Shop.Mood.NEUTRAL]}
	for answer: String in reactions:
		visit.answer = answer
		visit._enter(visit.Step.REPLY)
		for mood: int in reactions[answer]:
			expect_face(Shop.PORTRAITS, mood, "상점 주인의 농장 방문 · " + answer)
			talk._advance()
	await Fixture.finish_scene(game)
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("대화 선택별 표정 검증 %d개, 실패 %d개" % [checks, failures])
	quit(int(failures > 0))
