extends CanvasLayer

const Model := preload("res://features/festivals/spring_festivals.gd")
const Sites := preload("res://features/festivals/spring_sites.gd")
const Event := Model.Event
const Portrait := preload("res://features/greeting/portrait_motion.gd")
const UiScale := preload("res://features/ui/ui_scale.gd")
const GREENS := preload("res://assets/items/forage/shepherds_purse.png")
const LUNCH := preload("res://assets/items/lunchbox.png")
const PEOPLE := {
	"headman": ["이장님",preload("res://assets/portraits/village_headman.png")],
	"eunju": ["은주",preload("res://assets/portraits/eunju.png")],
	"seongho": ["성호",preload("res://assets/portraits/seongho.png")],
	"woody": ["우디",preload("res://assets/portraits/woody.png")],
	"shop": ["상점 주인",preload("res://assets/portraits/shopkeeper.png")],
	"sundeok": ["순덕 할머니",preload("res://assets/npcs/sundeok_portrait.png")],
}
const HOSTS := ["headman","eunju","seongho"]
const NOTES := ["여기 앉아 꽃도 보고 물도 줬단다.", "오늘은 꽃빛에 맞춰 진열했어요!", "톱밥을 털고 나면 여기서 잠깐 쉬어."]
const SEED_CLUES := ["네 계절을 견디는 잎", "한 번 더 돋는 잎", "뿌리가 아삭한 봄"]
var model: Model
var sites: Sites
var game: Node
var event := -1
var _year := 0
var _page := ""
var _hint := ""
var _clue := ""
var _indoor := false
var _hidden_hud: Array[CanvasItem] = []

func _ready() -> void:
	var x: Button = %Header.get_node("%Close")
	x.pressed.connect(close)
	x.tooltip_text = "닫기 (Esc)"
	x.accessibility_name = "닫기"
	$Shade.resized.connect(_fit)

func setup(scene: Node, state: Model, props: Sites) -> void:
	game = scene
	model = state
	sites = props

func open(target: String) -> void:
	if visible or get_tree().paused or (target != "flowers" and sites.active < 0 and model.waiting() == 0):
		return
	_indoor = target == "shop"
	event = Event.FLOWERS if target == "flowers" else sites.active
	_year = model.waiting()
	_page = "note" if target == "flowers" else "welcome"
	if target != "flowers" and _year > 0:
		_page = "gift"
	_hint = ""
	_clue = ""
	sites.hide_hint()
	game._clear_resident_ambient()
	game._clear_couple_ambient()
	for path in ["HUD/Controls","HUD/Inventory/FieldHUD","HUD/ShopRoom/RequestCorner","HUD/WorkStatus","HUD/Notice"]:
		var item: CanvasItem = game.get_node(path)
		if item.visible:
			_hidden_hud.append(item)
			item.hide()
	game.get_node("Farm/Player")._clear_movement_input()
	if not _indoor:
		sites.focus_on(sites.flowers.position if target == "flowers" else sites.hall.position)
	get_tree().paused = true
	show()
	_render()

func close() -> void:
	if not visible:
		return
	sites.reset_preview()
	hide()
	for item in _hidden_hud:
		item.show()
	_hidden_hud.clear()
	get_tree().paused = false
	game._save_game()
	sites.refresh()

func _exit_tree() -> void:
	if visible:
		get_tree().paused = false

func _fit() -> void:
	if not visible or game == null:
		return
	var screen := UiScale.safe_area(get_viewport(), get_window())
	var frame := $Shade/Frame as Control
	frame.size.y = maxf(212, $Shade/Frame/Body.get_combined_minimum_size().y + 28)
	var zoom := UiScale.fit_panel(screen, frame.size, game.get_node("HUD/Controls").ui_zoom(screen))
	frame.scale = Vector2.ONE * zoom
	sites.reframe(frame.size.y * zoom)
	frame.position = (screen.end - frame.size * zoom - Vector2((screen.size.x-frame.size.x*zoom)/2, 8)).round()

func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		close()
	elif e is InputEventKey and e.physical_keycode == KEY_F1:
		get_viewport().set_input_as_handled()

func _picture(parent: Control, icon: Texture2D, size: int) -> TextureRect:
	var tex := TextureRect.new()
	tex.texture = icon
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.custom_minimum_size = Vector2(size,size)
	tex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tex)
	return tex

func _option(id: String, caption: String, icon: Texture2D = null) -> void:
	var b := Button.new()
	b.name = id
	b.theme_type_variation = &"RecipeTab"
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.accessibility_name = caption
	%Actions.add_child(b)
	var group := VBoxContainer.new()
	b.add_child(group)
	group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,4)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.alignment = BoxContainer.ALIGNMENT_CENTER
	group.add_theme_constant_override("separation",1)
	if icon:
		_picture(group,icon,22)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"CalendarDate"
	group.add_child(label)
	b.pressed.connect(_act.bind(id))

func _say(id: String, line: String) -> void:
	%Portrait.texture = Portrait.face(PEOPLE[id][1])
	%Speaker.text = PEOPLE[id][0]
	%Line.text = line

func _render() -> void:
	for box in [%Actions,%Detail]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	%Detail.hide()
	var title := Event.SEEDS if _page in ["gift","paid"] else event
	%Header.get_node("%Title").text = Model.TITLES[title]
	match _page:
		"gift": _gift()
		"paid":
			var item = model.bag.catalog[model.record(Event.SEEDS,_year).reward]
			_say("headman", tr("%s 한 봉투, 잘 키워 보게나.") % tr(item.display_name))
			_picture(%Detail,item.icon,38)
			_option("close","돌아가기")
		"note":
			var note := model.record(Event.FLOWERS,model.latest(Event.FLOWERS))
			_say(["sundeok","shop","woody"][note.place], NOTES[note.place])
			_picture(%Detail,Sites.HIGH,42)
			_option("close","돌아가기")
		"welcome": _welcome()
		"finish": _finish()
		"play": _play()
	%Detail.visible = %Detail.get_child_count() > 0
	%Actions.get_child(0).grab_focus()
	_fit.call_deferred()

func _welcome() -> void:
	var r := model.record(event)
	if r.has("done"):
		if event == Event.SEEDS and model.clock.elapsed_days > r.done:
			_sprout(r)
			_option("close","돌아가기")
		else:
			_finish()
		return
	var last := model.latest(event,model.clock.year)
	if not model.can_begin(event):
		var start: int = Model.START[event]
		_say("headman", tr("봄 %d~%d일, 낮부터 오후까지라네. 마지막 날엔 저녁에도 들르게나.") % [start, start+2])
		_option("close","돌아가기")
		return
	match event:
		Event.PICNIC:
			if game.grid.couple_home.expecting_guest:
				_say("eunju","도시락 편지예요. 편한 쪽에 방석을 놓아 주세요!")
				_picture(%Detail,LUNCH,38)
			else:
				_say("eunju","여기요! 바람이 자꾸 자리를 바꿔 놓네요.")
				_picture(%Detail,Sites.BOWL,32).flip_v = true
		Event.FLOWERS:
			_say("woody","같은 꽃도 놓는 데 따라 다르더라. 어디가 좋겠어?")
			_picture(%Detail,Sites.BOWL,32)
			if model.record(Event.PICNIC).get("petal") == "float":
				_picture(%Detail,Sites.PETAL,14)
		Event.SEEDS:
			_say("headman","봄마다 쓰던 그릇이라네. 올해는 무슨 싹이 날까?")
			if last > 0:
				_picture(%Detail,Sites.SHOOT if model.record(event,last).author.is_empty() else Sites.TAG,26)
			if model.record(Event.PICNIC).get("petal") == "bookmark":
				_picture(%Detail,Sites.BOOK,26)
			if model.record(Event.FLOWERS).has("done"):
				_picture(%Detail,Sites.HIGH if model.record(Event.FLOWERS).get("tall",false) else Sites.LOW,26)
	_option("begin","참여하기" if r.is_empty() else "이어서 하기")
	_option("close","나중에")

func _play() -> void:
	var r := model.record(event)
	var last := model.latest(event, model.clock.year)
	match r.step:
		"seat":
			_say("eunju","어느 쪽에 방석을 놓을까요?")
			if game.grid.couple_home.expecting_guest:
				%Speaker.text = "도시락 편지"
			_option("left","이장님 · 순덕 할머니",Sites.RED)
			_option("right","보자기 접기" if game.grid.couple_home.expecting_guest else "은주 · 성호",Sites.BLUE)
		"greens":
			_say("sundeok",_hint if _hint else "접시 밑에 무슨 나물이 숨었을까? 잎이랑 뿌리를 보렴.")
			if _clue in ["leaf","root"]:
				var clue := AtlasTexture.new()
				clue.atlas = GREENS
				var size := GREENS.get_size()
				clue.region = Rect2(0, size.y * 0.5 if _clue == "root" else 0, size.x, size.y * 0.5)
				_picture(%Detail,clue,60)
			_option("leaf","잎 살피기",Sites.SHOOT)
			_option("root","뿌리 살피기",GREENS)
			_option("guess","맞혀 보기",Sites.MAT)
		"corners":
			_say("seongho","보자기가 날아가요! 두 귀퉁이를 잡아 주세요." if not _indoor else "보자기 양쪽을 한 번씩 접어 주세요.")
			if r.get("substitute",false):
				_say("headman","오늘은 우리가 대신 보자기를 접어 볼까? 두 귀퉁이를 잡아 보게.")
			for side in ["left","right"]:
				var cloth := _picture(%Detail,Sites.RED if side == "left" else Sites.BLUE,24 if r.has(side) else 34)
				if not r.has(side) and not _indoor:
					var wave := cloth.create_tween().set_loops()
					wave.tween_property(cloth,"rotation",0.12 if side == "left" else -0.12,0.4)
					wave.tween_property(cloth,"rotation",0.0,0.4)
			if not r.has("left"): _option("left","왼쪽 귀퉁이",Sites.RED)
			if not r.has("right"): _option("right","오른쪽 귀퉁이",Sites.BLUE)
		"assign":
			if r.get("substitute",false):
				_say("sundeok","왼쪽을 누가 맡을까? 다른 사람이 오른쪽을 잡으마.")
				_option("headman","이장님",Portrait.face(PEOPLE.headman[1]))
				_option("sundeok","순덕 할머니",Portrait.face(PEOPLE.sundeok[1]))
			else:
				_say("eunju","왼쪽을 누구에게 맡길까요? 다른 사람이 오른쪽을 잡을게요.")
				_option("eunju","은주",Portrait.face(PEOPLE.eunju[1]))
				_option("seongho","성호",Portrait.face(PEOPLE.seongho[1]))
		"petal":
			var again: bool = last > 0 and model.record(event,last).seat == r.seat
			_say("eunju","지난봄과 같은 자리네요! 꽃잎은 어떻게 할까요?" if again else "그릇에 꽃잎이 내려앉았어요. 어떻게 할까요?")
			if r.get("substitute",false):
				%Speaker.text = "도시락 편지"
			_picture(%Detail,Sites.PETAL,18)
			_option("float","물에 띄우기",Sites.BOWL)
			_option("bookmark","책갈피로 누르기",Sites.BOOK)
		"place":
			_say("woody","화분을 놓아 볼 자리를 골라 봐.")
			for i in 3:
				_option(["hall","shop","wood"][i],Model.PLACES[i],[Sites.POT,Sites.LOW,Sites.HIGH][i])
		"rows":
			sites.preview_rows(r)
			var front := Sites.HIGH if r.get("tall",false) else Sites.LOW
			var rear := Sites.LOW if r.get("tall",false) else Sites.HIGH
			_say("woody",tr("%s · 앞줄과 뒷줄을 바꿔 볼까?") % tr(Model.PLACES[r.place]))
			if _indoor:
				var art = game.get_node("Farm/FarmView").art
				_picture(%Detail,[art.village_hall_parts[&"house"],art.seed_shop,art.woody_house][r.place],42)
			var rows := VBoxContainer.new()
			%Detail.add_child(rows)
			for art in [rear,front]:
				var row := HBoxContainer.new()
				rows.add_child(row)
				for i in 3: _picture(row,art,24)
			_option("place_again","다른 자리")
			_option("swap","앞뒤 바꾸기")
			_option("confirm","여기에 놓기")
		"seed":
			_say("headman","한 봉투씩 살펴보게. 씨앗은 마을에서 준비했다네.")
			for i in 3:
				_option(Model.SEEDS[i],SEED_CLUES[i],model.bag.catalog[Model.SEEDS[i]].icon)
		"sign":
			var item = model.bag.catalog[r.seed]
			_say("headman",tr("%s 한 알을 심고 팻말에 뭘 남길 텐가?") % tr(item.display_name))
			_picture(%Detail,item.icon,36)
			_option("seed_again","다른 봉투")
			_option("named","내 이름",Sites.TAG)
			_option("anonymous","새싹 그림",Sites.SHOOT)

func _finish() -> void:
	var r := model.record(event)
	match event:
		Event.PICNIC:
			var who: String = "headman" if r.seat == "left" else r.left_host
			if who in ["headman","sundeok"]:
				_say(who,"꽃잎이 물 위에 둥실 뜨는구먼." if r.petal == "float" else "책을 펼 때마다 오늘이 생각나겠구먼.")
			else:
				_say(who,"꽃잎이 물 위에 둥실 떠 있어요." if r.petal == "float" else "꽃잎을 책장 사이에 곱게 끼웠어요.")
			_picture(%Detail,Sites.BOWL if r.petal == "float" else Sites.BOOK,36)
		Event.FLOWERS:
			_say("woody","비가 그치면 내가 밖에 내놓을게." if r.has("pending_display") else "이 자리, 꽃이랑 참 잘 어울리네.")
			_picture(%Detail,Sites.HIGH,36)
		Event.SEEDS:
			_say("headman","내일 이 그릇을 보러 오게나. 씨앗 한 봉투도 챙겨 두마.")
			_picture(%Detail,Sites.SHOOT if r.author.is_empty() else Sites.TAG,32)
	_option("close","돌아가기")

func _sprout(r: Dictionary) -> void:
	var host: String = HOSTS[Model.SEEDS.find(r.seed)]
	if r.author.is_empty():
		_say(host,"누가 심었는지 몰라도 물은 내가 줄게.")
		%Speaker.text = "그릇 옆 쪽지"
	else:
		_say(host, (tr("%s, 자네가 심은 싹이 났다네!") if host == "headman" else tr("%s님, 심어 주신 씨앗이 싹텄어요!")) % r.author)

func _gift() -> void:
	var r := model.record(Event.SEEDS,_year)
	_sprout(r)
	var seed: String = r.get("reward",r.seed)
	var item = model.bag.catalog[seed]
	if _hint:
		%Line.text = _hint
	_option("take",tr("%s 받기") % tr(item.display_name),item.icon)
	if not r.has("reward") and model.needs_swap(seed):
		%Line.text = tr(%Line.text) + "\n" + tr("지금은 심을 수 없어요. 시금치 씨앗으로 바꿀까요?")
		_option("exchange","시금치로 교환",model.bag.catalog.spinach_seed.icon)
	if event >= 0 and model.can_begin(event) and _indoor == sites.inside:
		_option("visit",Model.TITLES[event])
	_option("close","나중에")

func _act(action: String) -> void:
	if not visible:
		return
	_hint = ""
	match action:
		"close":
			close()
			return
		"visit": _page = "welcome"
		"begin":
			if not model.begin(event): return
			_page = "play"
		"take","exchange":
			if model.claim(_year,action == "exchange"):
				_page = "paid"
			else:
				_hint = "가방을 한 칸 비우고 다시 오세요. 그릇에 보관해 둘게요."
		"guess":
			_say("sundeok","어떤 나물일까?")
			for b in %Actions.get_children():
				%Actions.remove_child(b)
				b.queue_free()
			_option("spinach","시금치",preload("res://assets/items/spring/spinach_produce.png"))
			_option("purse","냉이",GREENS)
			_option("radish","열무",preload("res://assets/items/spring/young_radish_produce.png"))
			%Actions.get_child(0).grab_focus()
			return
		"spinach","radish": _hint = "다시 보렴. 잎 가장자리가 톱니처럼 갈라졌단다."
		"place_again","seed_again":
			sites.reset_preview()
			if not _indoor:
				sites.focus_on(sites.hall.position)
			model.choose(event,action)
		_:
			var author: String = game.get_node("FirstGreeting").player_name
			if not model.choose(event,action,author if author else tr("농부"),game.grid.couple_home.expecting_guest,_indoor):
				return
			_clue = action
			if action == "leaf": _hint = "잎이 땅에 바짝 붙어 퍼졌구나."
			if action == "root": _hint = "하얗고 가느다란 뿌리에서 향이 나네."
			if model.record(event).has("done"):
				_page = "finish"
				if event == Event.FLOWERS and not _indoor:
					sites.preview.hide()
	game._save_game()
	sites.refresh()
	_render()
