extends RefCounted
# NPC 대사 줄바꿈. 문구는 바꾸지 않고 언어별 줄 나눔 규칙과 줄 폭만 정한다.

const FLAGS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

# 한국어는 어절 단위로 나누고, 나머지 언어는 각 언어의 기본 규칙(일·중 금칙 포함)을 따른다.
static func language(locale := TranslationServer.get_locale()) -> String:
	return "ko-u-lw-phrase" if TranslationServer.standardize_locale(locale).begins_with("ko") else ""

static func line_count(text: String, font: Font, size: int, width: float, lang := language()) -> int:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = FLAGS
	paragraph.width = width
	paragraph.add_string(text, font, size, lang)
	return paragraph.get_line_count()

# max_width 안에서 줄 수를 늘리지 않는 가장 좁은 폭. 마지막 줄에 몇 글자만 남지 않도록 줄 길이를 고르게 한다.
static func balanced_width(text: String, font: Font, size: int, max_width: float, lang := language()) -> float:
	var natural := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if natural <= max_width:
		return ceilf(natural)
	var lines := line_count(text, font, size, max_width, lang)
	var low := 1.0
	var high := floorf(max_width)
	while high - low > 1.0:
		var middle := floorf((low + high) / 2.0)
		if line_count(text, font, size, middle, lang) <= lines:
			high = middle
		else:
			low = middle
	# 따옴표 뒤의 조사가 다음 줄로 밀리면 그 어절 끝까지 본문 폭을 늘린다.
	if lang.begins_with("ko") and "’" in text:
		var paragraph := TextParagraph.new()
		paragraph.break_flags = FLAGS
		paragraph.add_string(text, font, size, lang)
		while high < max_width:
			paragraph.width = high
			var end := paragraph.get_line_range(0).y
			if end <= 0 or end >= text.length() or text[end - 1] != "’" or text[end] == " ":
				break
			high = minf(max_width, high + size)
	return high
