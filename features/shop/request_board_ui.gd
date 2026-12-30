extends CanvasLayer

signal committed

const Portrait := preload("res://features/greeting/portrait_motion.gd")
const Board := preload("res://features/shop/request_board.gd")
const Scale := preload("res://features/ui/ui_scale.gd")
const Frame := preload("res://features/ui/wood_frame.tscn")
const Emphasis := preload("res://assets/fonts/locale_emphasis.tres")
const Coin := preload("res://assets/ui/shop_coin.png")
const Portraits := {
	"sundeok": preload("res://assets/npcs/sundeok_portrait.png"),
	"shop": preload("res://assets/portraits/shopkeeper.png"),
	"woody": preload("res://assets/portraits/woody.png"),
	"headman": preload("res://assets/portraits/village_headman.png"),
	"seongho": preload("res://assets/portraits/seongho.png"),
	"eunju": preload("res://assets/portraits/eunju.png"),
}
const ACTIVE_STAMP := preload("res://assets/ui/request_active.png")
const DONE_STAMP := preload("res://assets/ui/request_done.png")
const INK := Color("432815")
const MUTED := Color("785b42")
const LIGHT := Color("fff0c5")
const READY_INK := Color("0b6329")
const REQUEST_LINES := {
	"shop": "손님이 찾는 물건이에요! 좀 나눠 주실래요?",
	"headman": "회관에 모일 이웃들과 나누려 하네.",
	"woody": "목공소에 좀 필요해. 여분 있으면 부탁할게.",
	"sundeok": "평상에 오는 이웃들 몫도 챙겨 두려고.",
	"eunju": "저녁에 손님이 와요. 조금 나눠 주실래요?",
	"seongho": "농장 일이 바빠서요. 조금 부탁드려요.",
}
const HEADS := ["spinach","lettuce","young_radish","bomdong"]
const BUNCHES := ["scallion","minari","chives"]

var model: Board
var _portrait_material := ShaderMaterial.new()
var _shop: Control
var _index := -1
var _hosts := []
var _talk := Callable()
var _focus := 0
var _owns_pause := false
var _tutorial := false
var receipt_line := ""

func configure(board: Board, shop: Control) -> void:
	_portrait_material.shader = Portrait.PORTRAIT_SHADER
	model = board
	_shop = shop
	$Backdrop.resized.connect(_layout)

func open() -> void:
	if visible or get_tree().paused or not model.unlocked():
		return
	model.refresh()
	_index = -1
	_focus = 0
	_tutorial = not model.tutorial_seen
	_start()

# 의뢰인을 직접 만났을 때는 그 주민의 공고만 제안하고, 거절하면 원래 대화를 이어간다.
func meet(hosts: Array, talk: Callable) -> void:
	if visible or get_tree().paused:
		return
	_index = model.ready_for(hosts)
	if _index < 0:
		talk.call()
		return
	_hosts = hosts
	_talk = talk
	_start()

func _start() -> void:
	_owns_pause = true
	# 배경음이 일시 정지되기 전에 게시판 표시를 알린다.
	show()
	get_tree().paused = true
	_redraw()

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false

func close() -> void:
	if not visible:
		return
	_owns_pause = false
	get_tree().paused = false
	hide()
	_tutorial = false
	receipt_line = ""
	_hosts = []
	_talk = Callable()
	_index = -1

func _back() -> void:
	if _index >= 0 and _hosts.is_empty():
		_index = -1
		_redraw()
	else:
		close()

func _continue_talk() -> void:
	var next := _talk
	close()
	next.call()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("cancel_work"):
		get_viewport().set_input_as_handled()
		_back()
	elif visible and _tutorial and (event.is_action_pressed("use_tool") or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_show_notices()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and visible and model != null:
		_redraw.call_deferred()

func _layout() -> void:
	if not visible:
		return
	var screen := Scale.safe_area(get_viewport(),get_window())
	for frame: Control in $Backdrop.get_children():
		if frame is NinePatchRect:
			Scale.center(frame,screen,_shop.ui_scale)

func _put(parent: Node, node: Control, rect: Rect2) -> void:
	parent.add_child(node)
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _panel(p: Node, style: StringName, rect: Rect2) -> Panel:
	var n := Panel.new()
	n.theme_type_variation = style
	_put(p,n,rect)
	return n

func _frame(w: int,h: int) -> NinePatchRect:
	var n: NinePatchRect = Frame.instantiate()
	_put($Backdrop,n,Rect2(0,0,w,h))
	_panel(n,&"WalnutBacking",Rect2(9,9,w-18,h-18))
	return n

func _text(p: Control, value: String, rect: Rect2, color := INK, font := 0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var n := Label.new()
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.text = value
	if font == 1:
		n.add_theme_font_override("font",Emphasis)
	elif font == 2:
		n.theme_type_variation = &"PageTitle"
	n.add_theme_color_override("font_color",color)
	n.horizontal_alignment = align
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_put(p,n,rect)
	if n.get_minimum_size().x > rect.size.x:
		n.theme_type_variation = &""
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.add_theme_constant_override("line_spacing",0)
		n.size = rect.size
	return n

func _icon(p: Control, texture: Texture2D, rect: Rect2) -> TextureRect:
	var n := TextureRect.new()
	n.texture = texture
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_put(p,n,rect)
	return n

func _button(p: Control, label: String, rect: Rect2, style: StringName, callback: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.theme_type_variation = style
	_put(p,b,rect)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(callback)
	return b

func _stamp(p: Control, c: Dictionary, right: int) -> int:
	var paid := c.has("paid")
	if not paid and not c.has("until"):
		return 0
	var label := tr("완료", "request_board") if paid else tr("진행 중")
	var width := maxi(38,ceili(Emphasis.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)+12)
	var group := Control.new()
	_put(p,group,Rect2(right-width,14,width,24))
	var border := NinePatchRect.new()
	border.texture = DONE_STAMP if paid else ACTIVE_STAMP
	border.draw_center = false
	for side in 4:
		border.set_patch_margin(side,11)
	border.scale = Vector2.ONE * 0.45
	_put(group,border,Rect2(0,0,width/0.45,24/0.45))
	_text(group,label,Rect2(2,1,width-4,22),Color("8d2019") if paid else Color("163975"),1,HORIZONTAL_ALIGNMENT_CENTER)
	group.pivot_offset = group.size/2
	group.rotation_degrees = -8
	return width

func _heading(p: Control,c: Dictionary,w: int) -> void:
	var face := _icon(p, Portrait.face(Portraits[c.who]), Rect2(10,10,32,32))
	face.material = _portrait_material
	var width := _stamp(p,c,w-10)
	var name_label := _text(p,tr(Board.NAMES[c.who]),Rect2(43,10,w-width-55,32),MUTED,1)
	if name_label.autowrap_mode != TextServer.AUTOWRAP_OFF and " " in name_label.text:
		name_label.text = name_label.text.replace(" ","\n")

func _amount(c: Dictionary) -> String:
	var name_text := tr(model.inventory.catalog[c.id].display_name)
	var format := tr("%s %d개")
	if c.id in HEADS:
		format = tr("%s %d포기")
	elif c.id in BUNCHES:
		format = tr("%s %d단")
	return format % [name_text,c.qty]

# 긴 품목명은 수량 전체를 다음 줄에 놓아 현재 수량과 목표가 갈라지지 않게 한다.
func _progress(paper: Control, c: Dictionary, rect: Rect2, prefix := "") -> String:
	var item := prefix + tr(model.inventory.catalog[c.id].display_name)
	var count := model.available(c)
	var amount := tr("%d / %d") % [count, c.qty]
	var font := paper.get_theme_font("font", "PageTitle")
	var size := paper.get_theme_font_size("font_size", "PageTitle")
	var offset := ceilf(font.get_string_size(item, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 5
	var two_rows := offset + font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > rect.size.x
	var numbers := rect
	var body := paper.get_theme_font("font", "Label")
	var body_size := paper.get_theme_font_size("font_size", "Label")
	if two_rows and body.get_string_size(item, HORIZONTAL_ALIGNMENT_LEFT, -1, body_size).x > rect.size.x:
		# 두 줄짜리 품목명 옆에 진행 수량 전용 열을 확보한다.
		amount = amount.replace(" / ", "/")
		var count_width := ceilf(Emphasis.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 4
		rect.size.x -= count_width
		numbers.position.x = rect.end.x + 2
		numbers.size.x = count_width - 2
	elif two_rows:
		rect.size.y = floorf(rect.size.y / 2)
		numbers.position.y += rect.size.y
		numbers.size.y -= rect.size.y
	else:
		rect.size.x = offset
		numbers.position.x += offset
		numbers.size.x -= offset
	var style := 0 if two_rows else 2
	_text(paper, item, rect, INK, style)
	var full: bool = count == c.qty
	_text(paper, amount, numbers, READY_INK if full else INK, 1 if full else style)
	return item + " " + amount

func _time(c: Dictionary) -> String:
	if c.has("paid"):
		return tr("수령함")
	var days: int = c.get("until",model.day+Board.DAYS)-model.calendar.elapsed_days
	return tr("1일 남음") if days==1 else tr("%d일 남음") % days

func _select(i: int) -> void:
	receipt_line = ""
	_index = i
	_focus = i
	_redraw()

func _show_notices() -> void:
	if not _tutorial:
		return
	_tutorial = false
	model.tutorial_seen = true
	_redraw()
	committed.emit()

func _guide() -> void:
	var f := _frame(388, 248)
	_text(f, tr("게시판"), Rect2(19, 13, 300, 22), LIGHT, 2)
	_button(f, "×", Rect2(348, 14, 20, 20), &"ShopClose", close)
	var paper := _panel(f, &"SeasonCalendar", Rect2(12, 41, 364, 159))
	var icons := [preload("res://assets/structures/request_board.png"), preload("res://assets/ui/shop_clock.png"), Coin]
	var titles := [tr("부탁 고르기"), tr("기한 맞추기"), tr("보상 받기")]
	var tips := [
		tr("공고를 골라 한 번에 %d건까지 수락하세요.") % Board.LIMIT,
		tr("수락한 다음 날까지 물건을 직접 준비하세요."),
		tr("‘완료하기’를 누르거나 의뢰인에게 건네세요."),
	]
	for i in titles.size():
		var y := 14 + 47 * i
		_icon(paper, icons[i], Rect2(14, y + 3, 32, 32))
		_text(paper, titles[i], Rect2(56, y, 295, 18), INK, 1)
		_text(paper, tips[i], Rect2(56, y + 18, 295, 20), INK)
	var next := _button(f, tr("공고 보기"), Rect2(127, 209, 134, 24), &"TradeButton", _show_notices)
	next.grab_focus()

func _list() -> void:
	var f := _frame(568,300)
	_text(f,tr("게시판"),Rect2(19,13,90,22),LIGHT,2)
	var festival_notice := preload("res://features/festivals/spring_festivals.gd").board_text(model.calendar)
	if not festival_notice.is_empty():
		_text(f,festival_notice,Rect2(115,14,265,20),LIGHT,0)
	_text(f,tr("진행 중")+"  %d / %d" % [model.active_count(),Board.LIMIT],Rect2(300,14,209,20),LIGHT,0,HORIZONTAL_ALIGNMENT_RIGHT)
	_button(f,"×",Rect2(528,14,20,20),&"ShopClose",close)
	for i in model.cards.size():
		var c := model.cards[i]
		var pos := Vector2(16+(i%3)*182,43+floori(i/3.0)*126)
		var paper := _panel(f,&"SeasonCalendar",Rect2(pos,Vector2(172,116)))
		_heading(paper,c,172)
		var rect := Rect2(42,41,122,37)
		var title: String
		if c.has("until"):
			_icon(paper,model.inventory.catalog[c.id].icon,Rect2(9,48,24,24))
			title = _progress(paper, c, Rect2(36,41,130,37))
		else:
			_icon(paper,model.inventory.catalog[c.id].icon,Rect2(13,48,24,24))
			var amount := _amount(c)
			var notice := tr("%s 매입") if c.who == "shop" else tr("%s 구함")
			title = amount if c.has("paid") else notice % amount
			var label := _text(paper,title,rect,INK,2)
			if label.get_line_count() > 2:
				label.text = amount
			# 긴 품목은 공고 표현을 둘째 줄에 온전히 표시한다.
			if label.text != amount and label.autowrap_mode != TextServer.AUTOWRAP_OFF and notice.begins_with("%s "):
				var body_width := label.get_theme_font("font").get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
				if body_width <= label.size.x:
					label.text = notice.replace("%s ", "%s\n") % amount
		var line := ColorRect.new()
		line.color = Color("c5a174")
		_put(paper,line,Rect2(14,79,140,1))
		_icon(paper,Coin,Rect2(14,87,16,16))
		_text(paper,tr("%d원")%model.price(c),Rect2(33,85,66,19),INK,1)
		_text(paper,_time(c),Rect2(96,85,63,19),MUTED,0,HORIZONTAL_ALIGNMENT_RIGHT)
		var hit := _button(f,"",Rect2(pos,paper.size),&"SocketButton",_select.bind(i))
		hit.accessibility_name = tr(Board.NAMES[c.who])+" "+title
		if i==_focus:
			hit.grab_focus()

func _submit() -> void:
	if _index < 0 or _index >= model.cards.size():
		return
	if not _hosts.is_empty():
		if not model.deliver(_index, _hosts):
			return
	elif model.cards[_index].has("until"):
		if not model.complete(_index):
			return
	elif model.accept(_index):
		_index = -1
	else:
		return
	committed.emit()
	_redraw()

func _detail() -> void:
	var c := model.cards[_index]
	var special := model.is_special(c)
	var note := ""
	var extra := 0
	if c.has("paid"):
		if not receipt_line.is_empty():
			note = tr(receipt_line)
			extra = 23
	elif special:
		note = tr(REQUEST_LINES[c.who])
		extra = 34
	var f := _frame(328,169 + extra)
	var paper := _panel(f,&"SeasonCalendar",Rect2(11,10,306,113 + extra))
	_heading(paper,c,306)
	var source: String = {"farming":tr("직접 기른"),"foraging":tr("직접 채집한"),"craft":tr("직접 만든"),
		"logging":tr("직접 벤") if c.id=="wood" else tr("직접 쪼갠")}[model.skill_of(c)]
	if special:
		source = "%s Lv.%d" % [tr(model.inventory.progression.skills[model.skill_of(c)].title), model.minimum_level(c)]
	_icon(paper,model.inventory.catalog[c.id].icon,Rect2(15,49,26,26))
	var rect := Rect2(49,42,247,39)
	if c.has("until"):
		_progress(paper, c, rect, source + " · ")
	else:
		_text(paper,source+" · "+_amount(c),rect,INK,2)
	if not note.is_empty():
		_text(paper,note,Rect2(16,80,277,extra),INK,1 if c.has("paid") else 0)
	_icon(paper,Coin,Rect2(16,83 + extra,16,16))
	_text(paper,tr("%d원")%model.price(c),Rect2(37,81 + extra,110,19),INK,1)
	_text(paper,_time(c),Rect2(155,81 + extra,132,19),MUTED,0,HORIZONTAL_ALIGNMENT_RIGHT)
	var offer := not c.has("until") and not c.has("paid")
	var delivery := not _hosts.is_empty() and model.ready(c, _hosts)
	var accepted := _hosts.is_empty() and c.has("until")
	var has_action := offer or accepted or delivery
	var left := _button(f,tr("대화하기") if delivery else (tr("닫기") if not _hosts.is_empty() else tr("목록으로")),
		Rect2(24 if has_action else 97,129 + extra,134,24),&"DialogueChoice",_continue_talk if delivery else _back)
	left.grab_focus()
	if has_action:
		var limit := offer and model.active_count() >= Board.LIMIT
		var caption := tr("완료하기") if accepted else tr("납품하기")
		if offer:
			caption = tr("수락 한도 2건") if limit else tr("수락하기")
		var submit := _button(f,caption,Rect2(170,129 + extra,134,24),&"TradeButton",_submit)
		submit.disabled = limit or (accepted and not model.can_complete(c))

func _redraw() -> void:
	if not visible:
		return
	for child in $Backdrop.get_children():
		$Backdrop.remove_child(child)
		child.queue_free()
	if _tutorial:
		_guide()
	elif _hosts.is_empty():
		_list()
	if _index>=0:
		if _hosts.is_empty():
			var dim := ColorRect.new()
			dim.color = Color("170e09a5")
			_put($Backdrop,dim,Rect2(Vector2.ZERO,$Backdrop.size))
			dim.mouse_filter = Control.MOUSE_FILTER_STOP
			for node in $Backdrop.get_child(0).get_children():
				if node is Button:
					node.disabled = true
		_detail()
	_layout()
