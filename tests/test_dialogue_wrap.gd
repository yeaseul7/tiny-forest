extends SceneTree
# 주민 대사가 지원하는 네 언어에서 알맞게 줄바꿈되는지 검사한다.

const LocaleFonts := preload("res://features/ui/locale_fonts.gd")
const DialogueWrap := preload("res://features/ui/dialogue_wrap.gd")
const SOURCES := [
	"res://features/greeting/first_greeting.gd",
	"res://features/shop/seed_shop.gd",
	"res://features/greeting/small_home.gd",
	"res://features/greeting/woody_visits.gd",
	"res://features/greeting/new_regular.gd",
	"res://features/greeting/couple_dialogue.gd",
	"res://features/greeting/sundeok.gd",
	"res://features/greeting/poppy_visit.gd",
]
const LOCALES := ["ko", "en", "ja", "zh_CN"]
# 기본 704×448 화면의 대화창 본문 폭·높이. 상점은 닫기와 납품 버튼 공간을 제외한다.
const SPEECH_WIDTH := 354.0
const SPEECH_HEIGHT := 72.0
const BUBBLE_WIDTH := 325.0
const BUBBLE_HEIGHT := 66.0

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func dialogue_keys() -> Dictionary:
	var keys := {}
	var quoted := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*[가-힣](?:[^\"\\\\]|\\\\.)*)\"")
	var catalog: Translation = load("res://localization/en.po")
	for path: String in SOURCES:
		for match in quoted.search_all(FileAccess.get_file_as_string(path)):
			var key := match.get_string(1).c_unescape()
			# 버튼·이름 같은 짧은 문구를 제외한 번역 대사만 검사한다.
			if (key.length() > 12 and catalog.get_message(key) != StringName()) or key.ends_with(".") or key.ends_with("!") or key.ends_with("?"):
				check(catalog.get_message(key) != StringName(), "번역 대사 있음 · " + key)
				keys[key] = path.ends_with("seed_shop.gd")
	var resident_lines := preload("res://features/greeting/resident_lines.gd").TEXT
	for id: String in resident_lines:
		var line: String = resident_lines[id]
		check(catalog.get_message(line) != StringName(), "주민 호감도 대사 번역 · " + id)
		keys[line] = id.begins_with("shopkeeper.") or id.begins_with("win.") or id.begins_with("lose.")
	return keys

func wrapped(text: String, font: Font, size: int, width: float) -> Array[String]:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = DialogueWrap.FLAGS
	paragraph.width = width
	paragraph.add_string(text, font, size, DialogueWrap.language())
	var lines: Array[String] = []
	for index in paragraph.get_line_count():
		var span := paragraph.get_line_range(index)
		lines.append(text.substr(span.x, span.y - span.x))
	return lines

func run() -> void:
	check(DialogueWrap.language("ko") == "ko-u-lw-phrase" and DialogueWrap.language("ko_KR") == "ko-u-lw-phrase", "한국어는 어절 단위 줄바꿈")
	for locale in ["en", "ja", "zh_CN"]:
		check(DialogueWrap.language(locale) == "", "%s는 해당 언어 기본 줄바꿈" % locale)
	var keys := dialogue_keys()
	check(keys.size() >= 15, "의뢰 대사를 찾음 · %d" % keys.size())
	for locale: String in LOCALES:
		TranslationServer.set_locale(locale)
		LocaleFonts.apply(locale)
		var theme: Theme = LocaleFonts.THEME
		for key: String in keys:
			var shop: bool = keys[key]
			var samples := ["나리"]
			if "%s" in key:
				samples = ["나리", "WWWWWWWW", "가나다라마바사아"]
			for sample: String in samples:
				var text := TranslationServer.translate(key).replace("%s", TranslationServer.translate(sample)).replace("%d", "5")
				check_page(locale, text, shop, theme)
	print("네 언어 주민 대사 줄바꿈 · 대사 %d개 · 실패 %d" % [keys.size(), failures])
	quit(int(failures > 0))

func check_page(locale: String, text: String, shop: bool, theme: Theme) -> void:
	var font: Font = theme.get_font(&"font", &"PageTitle")
	var size := theme.get_font_size(&"font_size", &"PageTitle")
	var room := BUBBLE_WIDTH if shop else SPEECH_WIDTH
	var width := DialogueWrap.balanced_width(text, font, size, room)
	var lines := wrapped(text, font, size, width)
	var label := "%s · %s" % [locale, " ⏎ ".join(lines)]
	check(not text.contains("\n"), "대사에 강제 줄바꿈을 넣지 않음 · " + label)
	check(lines.size() <= 2, "한 페이지 두 줄 이내 · " + label)
	check(width <= room and lines.size() == wrapped(text, font, size, room).size(), "줄 수를 늘리지 않고 폭을 고르게 맞춤 · " + label)
	check(lines.size() * font.get_height(size) <= (BUBBLE_HEIGHT if shop else SPEECH_HEIGHT), "대사가 상자 높이 안에 들어감 · " + label)
	var start := 0
	for index in lines.size():
		var line := lines[index]
		if index > 0 and locale == "ko":
			var before := text[start - 1]
			check(before == " " or before == "\n", "한국어 단어 중간에서 줄을 나누지 않음 · " + label)
		var forced := line.ends_with("\n") or index == lines.size() - 1
		# 강제 줄바꿈 없이 넘어간 줄 다음에 두세 글자만 홀로 남기지 않는다.
		if index > 0 and not lines[index - 1].ends_with("\n") and forced:
			check(line.strip_edges().length() >= 4, "마지막 줄에 짧은 글자만 남지 않음 · " + label)
		start += line.length()
